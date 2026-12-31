import AppKit
import WatchTonightKit

/// Dock badge = number of Continue Watching / Up Next shows with new episodes for the selected watcher, or for
/// every watcher when the Settings toggle "Count new episodes for all watchers" is on (D33; the New tab this
/// badge used to count is retired). Applied on the main actor from `PlatformLifecycle`.
@MainActor
enum DockBadgeController {
    struct State: Equatable {
        var enabled: Bool
        var count: Int

        var label: String? { enabled && count > 0 ? Formatting.count(count) : nil }
    }

    static func state(store: ShowStore, settings: AppSettings) -> State {
        let count = settings.dockBadgeAllWatchers
            ? Watcher.allCases.reduce(0) { $0 + Self.newEpisodeCount(ShowLists(shows: store.shows, watcher: $1)) }
            : Self.newEpisodeCount(store.lists)
        return State(enabled: settings.dockBadgeEnabled, count: count)
    }

    static func newEpisodeCount(_ lists: ShowLists) -> Int {
        (lists.continueWatching + lists.queued).count(where: \.hasNewEpisodes)
    }

    static func apply(_ state: State) {
        let label = state.label
        guard NSApp.dockTile.badgeLabel != label else { return }
        NSApp.dockTile.badgeLabel = label
    }
}
