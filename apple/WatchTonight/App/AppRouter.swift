import Foundation
import Observation
import WatchTonightKit

/// Handles incoming URLs (`onOpenURL`, universal links) and carries the pending navigation for the scene that
/// receives it. Tab selection itself is per-window `@SceneStorage` (UI-SPEC §2); `RootTabView` consumes
/// `pendingTab` / `pendingShow` via `onChange`.
@Observable
final class AppRouter {
    private(set) var pendingTab: AppTab?
    private(set) var pendingShow: ShowRef?
    /// Bumped on every handled URL so observers fire even for repeated routes.
    private(set) var generation = 0

    /// Parses the custom scheme and web forms via Kit `AppRoute` (§3.9); unknown URLs are ignored.
    func handle(_ url: URL) {
        guard let route = AppRoute(url: url) else { return }
        switch route {
        case .tab(let name):
            guard let tab = AppTab(rawValue: name) else { return }
            open(tab)
        case .show(let ref):
            open(ref)
        }
    }

    func open(_ tab: AppTab) {
        pendingTab = tab
        generation += 1
    }

    func open(_ show: ShowRef) {
        pendingShow = show
        generation += 1
    }

    func consumePendingTab() -> AppTab? {
        defer { pendingTab = nil }
        return pendingTab
    }

    func consumePendingShow() -> ShowRef? {
        defer { pendingShow = nil }
        return pendingShow
    }
}
