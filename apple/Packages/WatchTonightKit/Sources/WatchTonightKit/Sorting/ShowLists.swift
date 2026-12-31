import Foundation

/// All per-tab lists for one watcher, already filtered and sorted. Recomputed by `ShowStore`.
public struct ShowLists: Hashable, Sendable {
    public var recommended: [Show]
    public var watching: [Show]
    public var waitingForNextEpisode: [Show]
    public var upNext: [Show]
    public var waitingForNextSeason: [Show]
    public var completed: [Show]
    public var abandoned: [Show]
    public var notInterested: [Show]
    /// `recommended` rows are kept for Search and the service screens; the New tab that surfaced them is retired.
    /// Shows dropped because their status or watcher is unknown to this build (footer hint material).
    public var excludedUnknownCount: Int
    /// max(lastProgressAt, statusChangedAt, creationTime) over ALL shows passed to `init` (not watcher-filtered).
    public var newestActivity: Date?
    public let watcher: Watcher

    public init(shows: [Show], watcher: Watcher) {
        self.watcher = watcher
        let visible = shows.filter { $0.effectiveWatcher == watcher && !$0.hasUnknownStatus && !$0.hasUnknownWatcher }
        excludedUnknownCount = shows.count { $0.hasUnknownStatus || $0.hasUnknownWatcher }
        newestActivity = Self.newestActivity(in: shows)
        func bucket(_ status: ShowStatus) -> [Show] { visible.filter { $0.effectiveStatus == status } }
        recommended = ShowSorting.recommended(bucket(.recommended))
        watching = ShowSorting.watching(bucket(.watching))
        waitingForNextEpisode = ShowSorting.waitingForNextEpisode(bucket(.waitingForNextEpisode))
        upNext = ShowSorting.upNext(bucket(.upNext))
        waitingForNextSeason = ShowSorting.waitingForNextSeason(bucket(.waitingForNextSeason))
        completed = ShowSorting.done(bucket(.completed))
        abandoned = ShowSorting.done(bucket(.abandoned))
        notInterested = ShowSorting.done(bucket(.notInterested))
    }

    public static let empty = ShowLists(shows: [], watcher: .together)

    /// Home "Continue Watching" tray: in-progress shows followed by those waiting for their next episode.
    public var continueWatching: [Show] { watching + waitingForNextEpisode }

    /// Home "Up Next" tray: queued shows followed by those waiting for a new season.
    public var queued: [Show] { upNext + waitingForNextSeason }

    /// Home hero pages: every starred show across Continue Watching and Up Next, in tray order (starred rows already
    /// lead each bucket, newest star first). Empty when nothing is starred.
    public var heroShows: [Show] {
        (continueWatching + queued).filter(\.effectiveIsStarred)
    }

    public var isEmpty: Bool { allSections.allSatisfy(\.isEmpty) }

    private var allSections: [[Show]] {
        [recommended, watching, waitingForNextEpisode, upNext, waitingForNextSeason, completed, abandoned, notInterested]
    }

    /// Paging order for the detail pager on each tab.
    public func detailSequence(for tab: ListTab) -> [Show] {
        switch tab {
        case .watching: continueWatching
        case .next: queued
        case .done: completed + abandoned + notInterested
        }
    }

    /// Number of non-empty sections on the tab.
    public func sectionCount(for tab: ListTab) -> Int {
        sections(for: tab).count { !$0.isEmpty }
    }

    public func sections(for tab: ListTab) -> [[Show]] {
        switch tab {
        case .watching: [watching, waitingForNextEpisode]
        case .next: [upNext, waitingForNextSeason]
        case .done: [completed, abandoned, notInterested]
        }
    }

    /// Total rows on the tab.
    public func count(for tab: ListTab) -> Int { sections(for: tab).reduce(0) { $0 + $1.count } }

    /// Keeps each section's order; `services` are raw ids (empty = all).
    public func filtered(query: String, services: Set<String> = []) -> ShowLists {
        func keep(_ show: Show) -> Bool {
            (services.isEmpty || services.contains(show.service)) && ShowSearch.matches(show, query: query)
        }
        var copy = self
        copy.recommended = recommended.filter(keep)
        copy.watching = watching.filter(keep)
        copy.waitingForNextEpisode = waitingForNextEpisode.filter(keep)
        copy.upNext = upNext.filter(keep)
        copy.waitingForNextSeason = waitingForNextSeason.filter(keep)
        copy.completed = completed.filter(keep)
        copy.abandoned = abandoned.filter(keep)
        copy.notInterested = notInterested.filter(keep)
        return copy
    }

    static func newestActivity(in shows: [Show]) -> Date? {
        let newest = shows.reduce(nil as Double?) { acc, show in
            let candidate = Swift.max(show.lastProgressAt ?? 0, show.statusChangedAt ?? 0, show.creationTime)
            return Swift.max(acc ?? 0, candidate)
        }
        return newest.map { Date(timeIntervalSince1970: $0 / 1000) }
    }
}
