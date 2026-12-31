import Foundation

/// `GET {apiBase}/news` — the daily narrated Top Story videos, newest first (added 2026-11-22).
/// Each day's MP4 (1920x1080, H.264/AAC, English subtitle track embedded) lives in Convex storage.
public struct NewsFeed: Codable, Hashable, Sendable {
    public var videos: [NewsVideo]

    public init(videos: [NewsVideo]) { self.videos = videos }

    enum CodingKeys: String, CodingKey { case videos }

    /// A malformed day (or one whose file is gone) is dropped instead of failing the feed.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        videos = try container.decodeIfPresent([LenientElement<NewsVideo>].self, forKey: .videos)?
            .compactMap(\.value)
            .filter { $0.videoURL != nil } ?? []
    }

    public var latest: NewsVideo? { videos.first }
}

public struct NewsVideo: Codable, Hashable, Sendable, Identifiable {
    public struct Source: Codable, Hashable, Sendable {
        public var name: String
        public var url: String?
        public init(name: String, url: String? = nil) { self.name = name; self.url = url }
    }

    public var date: String            // YYYY-MM-DD (America/Los_Angeles)
    public var title: String
    public var kicker: String?
    public var summary: String
    public var durationSec: Double
    public var sources: [Source]
    public var videoUrl: String?
    public var posterUrl: String?
    public var captionsUrl: String?

    public var id: String { date }

    public init(date: String, title: String, kicker: String? = nil, summary: String, durationSec: Double,
                sources: [Source] = [], videoUrl: String?, posterUrl: String? = nil, captionsUrl: String? = nil) {
        self.date = date
        self.title = title
        self.kicker = kicker
        self.summary = summary
        self.durationSec = durationSec
        self.sources = sources
        self.videoUrl = videoUrl
        self.posterUrl = posterUrl
        self.captionsUrl = captionsUrl
    }

    public var videoURL: URL? { videoUrl.flatMap(URL.init(string:)) }
    public var posterURL: URL? { posterUrl.flatMap(URL.init(string:)) }

    public var day: Date? {
        let parts = date.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar(identifier: .gregorian).date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    /// "Sat, Nov 21"
    public var shortDateLabel: String {
        day?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? date
    }

    /// "Saturday, November 21"
    public var longDateLabel: String {
        day?.formatted(.dateTime.weekday(.wide).month(.wide).day()) ?? date
    }

    /// "1:34"
    public var durationLabel: String {
        let total = Int(durationSec.rounded())
        return "\(total / 60):\(String(format: "%02d", total % 60))"
    }

    public var sourcesLine: String { sources.map(\.name).joined(separator: " · ") }
}
