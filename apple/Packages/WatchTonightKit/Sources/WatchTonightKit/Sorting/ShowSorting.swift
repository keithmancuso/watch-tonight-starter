import Foundation

/// Every list order in the app, mirroring `app/components/Dashboard.tsx`. Views never sort themselves.
public enum ShowSorting {
    /// `_creationTime` desc, tie → title `localizedCompare` asc (D29).
    public static func compareCreatedNewest(_ a: Show, _ b: Show) -> Bool {
        if a.creationTime != b.creationTime { return a.creationTime > b.creationTime }
        return titleAscending(a, b)
    }

    public static func compareCreatedOldest(_ a: Show, _ b: Show) -> Bool {
        if a.creationTime != b.creationTime { return a.creationTime < b.creationTime }
        return titleAscending(a, b)
    }

    /// Web `byRecentField`: `(b ?? 0) - (a ?? 0)` desc, tie → createdNewest.
    public static func byRecent(_ key: KeyPath<Show, Double?> & Sendable) -> @Sendable (Show, Show) -> Bool {
        { a, b in
            let delta = (b[keyPath: key] ?? 0) - (a[keyPath: key] ?? 0)
            if delta != 0 { return delta < 0 }
            return compareCreatedNewest(a, b)
        }
    }

    /// Starred rows first (starredAt desc among them), then `fallback`.
    public static func starredFirst(_ fallback: @escaping @Sendable (Show, Show) -> Bool) -> @Sendable (Show, Show) -> Bool {
        { a, b in
            if a.effectiveIsStarred != b.effectiveIsStarred { return a.effectiveIsStarred }
            if a.effectiveIsStarred && b.effectiveIsStarred {
                let delta = (b.starredAt ?? 0) - (a.starredAt ?? 0)
                if delta != 0 { return delta < 0 }
            }
            return fallback(a, b)
        }
    }

    /// Dated asc (string compare; equal dates keep the web's creation order, oldest first), dated before
    /// undated, undated by `byRecent(\.statusChangedAt)` (D30).
    public static func byUpcomingAirDate(_ a: Show, _ b: Show) -> Bool {
        let aDate = a.nextEpisodeAirDate ?? ""
        let bDate = b.nextEpisodeAirDate ?? ""
        switch (aDate.isEmpty, bDate.isEmpty) {
        case (false, false):
            if aDate != bDate { return aDate < bDate }
            return compareCreatedOldest(a, b)
        case (false, true): return true
        case (true, false): return false
        case (true, true): return byRecent(\.statusChangedAt)(a, b)
        }
    }

    public static func watching(_ shows: [Show]) -> [Show] {
        shows.sorted(by: starredFirst(byRecent(\.lastProgressAt)))
    }

    public static func waitingForNextEpisode(_ shows: [Show]) -> [Show] {
        shows.sorted(by: byUpcomingAirDate)
    }

    public static func upNext(_ shows: [Show]) -> [Show] {
        shows.sorted(by: starredFirst(compareCreatedNewest))
    }

    /// Soonest next-season premiere first (same `byUpcomingAirDate` order as
    /// waiting-for-next-episode); undated shows sink to the bottom (D31).
    public static func waitingForNextSeason(_ shows: [Show]) -> [Show] {
        shows.sorted(by: byUpcomingAirDate)
    }

    public static func done(_ shows: [Show]) -> [Show] {
        shows.sorted(by: compareCreatedOldest)
    }

    public static func recommended(_ shows: [Show]) -> [Show] {
        shows.sorted(by: compareCreatedOldest)
    }

    private static func titleAscending(_ a: Show, _ b: Show) -> Bool {
        switch a.title.localizedCompare(b.title) {
        case .orderedAscending: return true
        case .orderedDescending: return false
        case .orderedSame: return a.id < b.id
        }
    }
}
