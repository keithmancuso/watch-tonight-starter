import Observation
import WatchTonightKit

/// Where the tvOS app is: the selected tab plus a one-shot detail request a library screen consumes
/// (deep links, the `-WTScreenshotDetail` launch argument).
@Observable
final class TVNavigation {
    var selectedTab: TVTab = .watching
    /// Set once a launch argument or the first loaded phase has settled the initial tab.
    var didPickLaunchTab = false
    /// Profile → Settings push requested at launch (`-WTScreenshotTab settings`).
    var wantsSettings = false
    /// A show route from `onOpenURL` (Top Shelf, `watchtonight://show?…`) waiting for the store to resolve it;
    /// `play` opens the show in its service instead of the detail.
    var routedShow: RoutedShow?

    struct RoutedShow: Equatable {
        var ref: ShowRef
        var play: Bool
    }

    private(set) var pendingDetail: TVDetailRoute?
    private(set) var detailGeneration = 0

    /// Launch arguments are applied here so every screen sees the final state on its first body evaluation.
    init() {
        if let tab = TVLaunchArguments.screenshotTab {
            selectedTab = tab
            didPickLaunchTab = true
        }
        if TVLaunchArguments.wantsSettings {
            selectedTab = .profile
            didPickLaunchTab = true
            wantsSettings = true
        }
        if TVLaunchArguments.screenshotDetailID != nil { didPickLaunchTab = true }
    }

    func openDetail(_ route: TVDetailRoute, on tab: TVTab) {
        selectedTab = tab
        pendingDetail = route
        detailGeneration += 1
    }

    func consumePendingDetail(for tab: TVTab) -> TVDetailRoute? {
        guard selectedTab == tab, let route = pendingDetail else { return nil }
        pendingDetail = nil
        return route
    }
}

/// A detail screen over an ordered list (UI-SPEC §2: `lists.detailSequence(for:)` or result order).
nonisolated struct TVDetailRoute: Hashable, Sendable, Identifiable {
    var list: [Show.ID]
    var current: Show.ID

    var id: Show.ID { current }

    init(shows: [Show], current: Show) {
        list = shows.map(\.id)
        self.current = current.id
    }

    init(list: [Show.ID], current: Show.ID) {
        self.list = list
        self.current = current
    }
}
