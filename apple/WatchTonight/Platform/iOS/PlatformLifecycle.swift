import SwiftUI
import WatchTonightKit

/// iOS lifecycle hooks on the window root. DEBUG: `--wt-tab <home|watching|next|done|chat|search>` launch argument
/// preselects a tab through `AppRouter`; `--wt-show <id or title prefix>` opens that show's detail once the store has
/// loaded (same lookup as the macOS `DebugScreenshot`).
struct PlatformLifecycle: ViewModifier {
    @Environment(AppRouter.self) private var router
    @Environment(ShowStore.self) private var store

    func body(content: Content) -> some View {
        content.task {
            #if DEBUG
            if let tab = Self.launchValue("--wt-tab").flatMap({ AppTab(rawValue: $0.lowercased()) }) { router.open(tab) }
            // `--wt-switch-tab <tab> [--wt-switch-after <seconds>]` switches tabs after launch, reproducing a user tap.
            if let tab = Self.launchValue("--wt-switch-tab").flatMap({ AppTab(rawValue: $0.lowercased()) }) {
                let seconds = Self.launchValue("--wt-switch-after").flatMap(Double.init) ?? 3
                try? await Task.sleep(for: .seconds(seconds))
                if !Task.isCancelled { router.open(tab) }
            }
            if let key = Self.launchValue("--wt-show") {
                while !store.phase.isLoaded, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)) }
                let prefix = key.lowercased()
                if let show = store.show(withID: key) ?? store.shows.first(where: { $0.title.lowercased().hasPrefix(prefix) }) {
                    router.open(show.ref)
                }
            }
            #endif
        }
    }

    static func launchValue(_ flag: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}
