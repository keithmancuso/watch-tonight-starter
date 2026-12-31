import AppKit
import SwiftUI
import WatchTonightKit

/// macOS deep-link opening (UI-SPEC §8): https via `openURL`; `tv.apple.com` links go to the TV app when
/// `AppSettings.useTVAppForAppleTV` is on. Custom schemes are never attempted on macOS (Kit `DeepLinkOpener`).
@MainActor
enum WorkspaceOpener {
    static let tvAppBundleID = "com.apple.TV"

    /// Opens the plan's web candidate (TV app first when configured), then the plan's fallback. `false` when
    /// nothing was accepted.
    @discardableResult
    static func open(_ plan: DeepLinkPlan, settings: AppSettings, openURL: OpenURLAction) async -> Bool {
        if settings.useTVAppForAppleTV, let url = plan.firstWebCandidate, isAppleTV(url), await openInTVApp(url) {
            return true
        }
        let opener = DeepLinkOpener(openURL: openURL)
        if await opener.open(plan) { return true }
        return await opener.openFallback(plan)
    }

    /// Opens the show's streaming page (web parity: "Open in Browser" always uses the browser).
    @discardableResult
    static func openInBrowser(_ plan: DeepLinkPlan, openURL: OpenURLAction) async -> Bool {
        guard let url = plan.firstWebCandidate ?? plan.fallback.url else { return false }
        return await accept(url, openURL: openURL)
    }

    static func isAppleTV(_ url: URL) -> Bool {
        url.host()?.lowercased() == "tv.apple.com"
    }

    static func openInTVApp(_ url: URL) async -> Bool {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: tvAppBundleID) else { return false }
        do {
            _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
            return true
        } catch {
            Log.store.error("TV app refused \(url.absoluteString, privacy: .public): \(String(describing: error), privacy: .public)")
            return false
        }
    }

    /// Copies a URL as both a URL and plain text.
    static func copy(_ url: URL) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([url as NSURL])
        pasteboard.setString(url.absoluteString, forType: .string)
    }

    private static func accept(_ url: URL, openURL: OpenURLAction) async -> Bool {
        await withCheckedContinuation { continuation in
            openURL(url) { accepted in continuation.resume(returning: accepted) }
        }
    }
}
