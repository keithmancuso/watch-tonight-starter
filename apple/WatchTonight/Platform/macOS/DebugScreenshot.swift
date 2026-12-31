import AppKit
import SwiftUI
import WatchTonightKit

#if DEBUG
/// Debug-only launch-argument hook (UI-SPEC §8, ARCHITECTURE §9):
/// `--wt-screenshot <path> [--wt-tab watching|next|done|chat|search|settings|about] [--wt-size WxH] [--wt-show <title>] [--wt-sidebar hidden] [--wt-dump]`.
/// Selects the tab through `AppRouter`, waits for the store's first load (or 4 s), resizes the window, renders
/// the window's frame view (titlebar + toolbar + content, materials included) to a PNG, then quits the app.
struct DebugScreenshotHook: ViewModifier {
    @Environment(ShowStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.task {
            guard let request = DebugScreenshot.request, DebugScreenshot.claim() else { return }
            await DebugScreenshot.run(request, store: store, router: router, openSettings: openSettings, openWindow: openWindow)
        }
    }
}

@MainActor
enum DebugScreenshot {
    struct Request: Equatable {
        var output: URL
        var tab: String?
        var size: CGSize
        /// Expand a collapsed sidebar before rendering (`--wt-sidebar hidden` keeps it collapsed).
        var sidebar = true
        /// `--wt-dump`: also write `<name>.txt` with the AppKit view hierarchy.
        var dump = false
        /// `--wt-show <title prefix>`: open that show's detail (routed through `AppRouter`) after the tab.
        var show: String?
        static let defaultSize = CGSize(width: 1280, height: 820)
    }

    private static var claimed = false

    static var request: Request? { parse(CommandLine.arguments) }

    /// Only the first window root runs the hook.
    static func claim() -> Bool {
        if claimed { return false }
        claimed = true
        return true
    }

    static func parse(_ arguments: [String]) -> Request? {
        func value(after flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        guard let path = value(after: "--wt-screenshot"), !path.hasPrefix("--") else { return nil }
        var size = Request.defaultSize
        if let raw = value(after: "--wt-size") {
            let parts = raw.lowercased().split(separator: "x").compactMap { Double($0) }
            if parts.count == 2, parts[0] >= 200, parts[1] >= 200 { size = CGSize(width: parts[0], height: parts[1]) }
        }
        var output = URL(filePath: path)
        if output.pathExtension.isEmpty { output.appendPathExtension("png") }
        var request = Request(output: output, tab: value(after: "--wt-tab")?.lowercased(), size: size)
        request.sidebar = value(after: "--wt-sidebar")?.lowercased() != "hidden"
        request.dump = arguments.contains("--wt-dump")
        request.show = value(after: "--wt-show")
        return request
    }

    static func run(
        _ request: Request, store: ShowStore, router: AppRouter,
        openSettings: OpenSettingsAction, openWindow: OpenWindowAction
    ) async {
        await waitForFirstLoad(store, timeout: .seconds(4))
        var target = NSApp.keyWindow ?? NSApp.mainWindow ?? NSApp.windows.first { $0.isVisible }
        switch request.tab {
        case "settings":
            openSettings()
            target = await waitForNewWindow(other: target)
        case "about":
            openWindow(id: MacWindowID.about)
            target = await waitForNewWindow(other: target)
        case let name?:
            if let tab = AppTab(rawValue: name) { router.open(tab) }
        case nil:
            break
        }
        if let prefix = request.show?.lowercased(),
           let show = store.shows.first(where: { $0.title.lowercased().hasPrefix(prefix) }) {
            try? await Task.sleep(for: .milliseconds(300))
            router.open(show.ref)
        }
        if let target, request.tab != "about", request.tab != "settings" {
            target.setContentSize(NSSize(width: request.size.width, height: request.size.height))
            if request.sidebar, let split = splitView(in: target), let sidebar = split.arrangedSubviews.first,
               split.isSubviewCollapsed(sidebar) {
                NSApp.sendAction(#selector(NSSplitViewController.toggleSidebar(_:)), to: nil, from: nil)
            }
        }
        NSApp.activate()
        target?.makeKeyAndOrderFront(nil)
        try? await Task.sleep(for: .seconds(1.6))                 // layout, artwork decode, list animations
        if let target, let data = DebugWindowRenderer.render(target) {
            write(data, to: request.output)
            if request.dump, let view = target.contentView {
                let dump = Data(view.debugHierarchy().utf8)
                write(dump, to: request.output.deletingPathExtension().appendingPathExtension("txt"))
            }
        } else {
            Log.store.error("DebugScreenshot: no window to render")
        }
        NSApp.terminate(nil)
    }

    private static func splitView(in window: NSWindow) -> NSSplitView? {
        guard let root = window.contentView else { return nil }
        var queue: [NSView] = [root]
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if let split = view as? NSSplitView { return split }
            queue.append(contentsOf: view.subviews)
        }
        return nil
    }

    /// Writes the PNG to the requested path. The Debug build is sandboxed, so paths outside the container
    /// (e.g. `/tmp/x.png`) are denied; in that case the file is written to the container's temporary
    /// directory under the same name (`~/Library/Containers/com.example.WatchTonight/Data/tmp/x.png`,
    /// also reachable through the `/tmp/wt-shots` symlink created by the verification notes).
    private static func write(_ data: Data, to output: URL) {
        do {
            try FileManager.default.createDirectory(at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: output, options: .atomic)
            Log.store.info("DebugScreenshot wrote \(output.path, privacy: .public)")
        } catch {
            let fallback = FileManager.default.temporaryDirectory.appending(path: output.lastPathComponent)
            do {
                try data.write(to: fallback, options: .atomic)
                Log.store.error("DebugScreenshot: \(output.path, privacy: .public) not writable (sandbox); wrote \(fallback.path, privacy: .public)")
            } catch {
                Log.store.error("DebugScreenshot failed: \(String(describing: error), privacy: .public)")
            }
        }
    }

    private static func waitForFirstLoad(_ store: ShowStore, timeout: Duration) async {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            switch store.phase {
            case .loaded, .failedInitial: return
            case .idle, .loadingInitial: try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    /// The most recently shown visible window other than `other` (Settings/About may not become key in time).
    private static func waitForNewWindow(other: NSWindow?) async -> NSWindow? {
        let deadline = ContinuousClock.now + .seconds(3)
        while ContinuousClock.now < deadline {
            if let key = NSApp.keyWindow, key != other { return key }
            if let shown = NSApp.windows.last(where: { $0 != other && $0.isVisible && $0.frame.width > 100 && !($0 is NSPanel) }) {
                return shown
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return NSApp.keyWindow ?? other
    }

}

private extension NSView {
    /// Indented class/frame listing for `--wt-dump`.
    func debugHierarchy(depth: Int = 0) -> String {
        let layerInfo = layer.map { " layer=\(type(of: $0)) bg=\($0.backgroundColor.map { String(describing: $0) } ?? "nil")" } ?? ""
        var lines = [String(repeating: "  ", count: depth) + "\(type(of: self)) \(frame.integral) hidden=\(isHidden) alpha=\(alphaValue)\(layerInfo)"]
        if let layer { lines.append(layer.debugSublayers(depth: depth + 1)) }
        for subview in subviews { lines.append(subview.debugHierarchy(depth: depth + 1)) }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

private extension CALayer {
    /// Sublayers that are not themselves view-backed (`--wt-dump`), with the CF type of their contents.
    func debugSublayers(depth: Int) -> String {
        var lines: [String] = []
        for sublayer in sublayers ?? [] where !(sublayer.delegate is NSView) {
            let contents = sublayer.contents.map { CFCopyTypeIDDescription(CFGetTypeID($0 as CFTypeRef)) as String? ?? "?" } ?? "nil"
            let background = sublayer.backgroundColor.map { String(describing: $0) } ?? "nil"
            lines.append(String(repeating: "  ", count: depth) + "L \(type(of: sublayer)) \(sublayer.frame.integral) contents=\(contents) bg=\(background) op=\(sublayer.opacity) hidden=\(sublayer.isHidden)")
            lines.append(sublayer.debugSublayers(depth: depth + 1))
        }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}
#else
/// Release builds: the launch-argument hook compiles away to identity.
struct DebugScreenshotHook: ViewModifier {
    func body(content: Content) -> some View { content }
}
#endif
