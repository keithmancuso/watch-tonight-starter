import Foundation

/// Pure derived values — no I/O, no clocks except where a `now` is passed explicitly.
public extension Show {
    var status: ShowStatus? { statusRaw.flatMap(ShowStatus.init(rawValue:)) }
    /// `true` when the server sent a status string this build does not know.
    var hasUnknownStatus: Bool { statusRaw != nil && status == nil }

    var watcher: Watcher? { watcherRaw.flatMap(Watcher.init(rawValue:)) }
    var hasUnknownWatcher: Bool { watcherRaw != nil && watcher == nil }

    var effectiveStatus: ShowStatus { status ?? .watching }
    var effectiveWatcher: Watcher { watcher ?? .together }
    var effectiveIsStarred: Bool { isStarred == true }
    var isStarEligible: Bool { effectiveStatus.isStarEligible }

    var streamingService: StreamingService { StreamingService(rawID: service) }

    var createdAt: Date { Date(timeIntervalSince1970: creationTime / 1000) }
    var statusChangedDate: Date? { statusChangedAt.map { Date(timeIntervalSince1970: $0 / 1000) } }
    var lastProgressDate: Date? { lastProgressAt.map { Date(timeIntervalSince1970: $0 / 1000) } }
    var starredDate: Date? { starredAt.map { Date(timeIntervalSince1970: $0 / 1000) } }

    /// `nextEpisodeAirDate` (yyyy-MM-dd) parsed as a UTC calendar date.
    var nextEpisodeDate: Date? { NextEpisodeFormatter.parseDate(nextEpisodeAirDate) }

    /// "Next: S2 E6 · May 20" (year appended only when it differs from the current year);
    /// "Returns Thu, Nov 5" for Waiting for Next Season.
    var nextEpisodeSummary: String? {
        NextEpisodeFormatter.summary(
            code: nextEpisodeCode, airDate: nextEpisodeAirDate,
            returning: effectiveStatus == .waitingForNextSeason
        )
    }

    /// "Today" / "Tomorrow" / "Thu" / "Sep 4" for the tvOS under-card subtitle.
    var nextEpisodeRelative: String? {
        NextEpisodeFormatter.relative(airDate: nextEpisodeAirDate)
    }

    /// `nil` for "" and "Not started".
    var displayProgress: String? {
        let trimmed = progress.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.caseInsensitiveCompare("Not started") == .orderedSame { return nil }
        return trimmed
    }

    /// Rotten Tomatoes score: the dedicated field, else parsed from a legacy `RT: NN%` progress ("RT: 89% · MC: 67" → 89).
    var ratingPercent: Int? {
        if let score = rottenTomatoesScore { return Int(score.rounded()) }
        return legacyRatingPercent
    }

    /// `RT: NN%` parsed out of a recommended row's progress (pre-dedicated-field data).
    var legacyRatingPercent: Int? {
        guard let match = progress.wholeMatch(of: /^RT: (\d+)%.*$/) else { return nil }
        return Int(match.1)
    }

    var metacritic: Int? { metacriticScore.map { Int($0.rounded()) } }

    /// "🍅 92% · MC 78" (web `formatRatings`); nil when neither critic score is known.
    var ratingsSummary: String? {
        var parts: [String] = []
        if let rt = ratingPercent { parts.append("🍅 \(rt)%") }
        if let mc = metacritic { parts.append("MC \(mc)") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// VoiceOver form of `ratingsSummary`: "92 percent on Rotten Tomatoes, Metacritic 78".
    var ratingsSpoken: String? {
        var parts: [String] = []
        if let rt = ratingPercent { parts.append("\(rt) percent on Rotten Tomatoes") }
        if let mc = metacritic { parts.append("Metacritic \(mc)") }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// Card caption (web `captionFor`): next episode, else critic scores for queued statuses, else progress.
    var cardCaption: String? {
        if let next = nextEpisodeSummary { return next }
        if effectiveStatus.isQueued, let ratings = ratingsSummary { return ratings }
        return displayProgress
    }

    /// Spoken form of `cardCaption`.
    var cardCaptionSpoken: String? {
        if let next = nextEpisodeSummary { return next }
        if effectiveStatus.isQueued, let ratings = ratingsSpoken { return ratings }
        return displayProgress == nil ? nil : progressSpoken
    }

    /// VoiceOver-friendly progress: "Season 2, Episode 5" / "95 percent on Rotten Tomatoes".
    var progressSpoken: String {
        if let percent = legacyRatingPercent { return "\(percent) percent on Rotten Tomatoes" }
        guard let display = displayProgress else { return "Not started" }
        if let match = display.wholeMatch(of: /^S(\d+)\s*[:E ]\s*E?(\d+)(.*)$/) {
            let rest = match.3.trimmingCharacters(in: .whitespaces)
            let base = "Season \(match.1), Episode \(match.2)"
            return rest.isEmpty ? base : "\(base) \(rest)"
        }
        if let match = display.wholeMatch(of: /^S(\d+) completed$/) {
            return "Season \(match.1) completed"
        }
        return display.replacingOccurrences(of: "%", with: " percent")
    }

    /// Artwork URL. Flixster double-`https://` URLs pass through unmodified (D15).
    var thumbnailURL: URL? { URLParsing.httpURL(from: thumbnailUrl) }

    var statusChangedSortKey: Double { statusChangedAt ?? creationTime }
    var lastProgressSortKey: Double { lastProgressAt ?? creationTime }

    var ref: ShowRef { ShowRef(id: id, service: service, title: title) }
}
