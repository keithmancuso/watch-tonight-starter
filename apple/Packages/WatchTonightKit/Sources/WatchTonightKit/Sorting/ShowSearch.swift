import Foundation

/// Case- and diacritic-insensitive matching on title, service display name, progress, and status.
public enum ShowSearch {
    public static func matches(_ show: Show, query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if needle.isEmpty { return true }
        let haystacks = [
            show.title,
            show.streamingService.displayName,
            show.progress,
            show.effectiveStatus.displayName,
        ]
        return haystacks.contains { $0.localizedStandardContains(needle) }
    }

    /// Matches across all shows (not watcher-filtered), e.g. for the Search tab's "all watchers" scope.
    public static func filter(_ shows: [Show], query: String) -> [Show] {
        shows.filter { matches($0, query: query) }
    }
}
