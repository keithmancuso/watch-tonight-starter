import Foundation

/// `GET {apiBase}/youtube`: whether the YouTube backend is set up and signed in, and the newest uploads from Alex's
/// subscriptions (newest first). The Frame TV app shows the same list as its "New on YouTube" row; sign-in happens there.
public struct YouTubeFeed: Codable, Hashable, Sendable {
    public var configured: Bool
    public var connected: Bool
    public var videos: [YouTubeVideo]

    public init(configured: Bool, connected: Bool, videos: [YouTubeVideo]) {
        self.configured = configured
        self.connected = connected
        self.videos = videos
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        configured = try c.decodeIfPresent(Bool.self, forKey: .configured) ?? false
        connected = try c.decodeIfPresent(Bool.self, forKey: .connected) ?? false
        videos = (try c.decodeIfPresent([LenientElement<YouTubeVideo>].self, forKey: .videos) ?? []).compactMap(\.value)
    }

    /// Videos to show: only when signed in.
    public var visibleVideos: [YouTubeVideo] { configured && connected ? videos : [] }
}

public struct YouTubeVideo: Codable, Hashable, Sendable, Identifiable {
    public var videoId: String
    public var title: String
    public var channelTitle: String
    /// Milliseconds since 1970.
    public var publishedAt: Double
    public var thumbnailUrl: String?
    public var url: String?

    public init(videoId: String, title: String, channelTitle: String, publishedAt: Double, thumbnailUrl: String? = nil, url: String? = nil) {
        self.videoId = videoId
        self.title = title
        self.channelTitle = channelTitle
        self.publishedAt = publishedAt
        self.thumbnailUrl = thumbnailUrl
        self.url = url
    }

    public var id: String { videoId }
    public var thumbnailURL: URL? { thumbnailUrl.flatMap(URL.init(string:)) }
    public var publishedDate: Date { Date(timeIntervalSince1970: publishedAt / 1000) }
    public var watchURL: URL { url.flatMap(URL.init(string:)) ?? TrailerLink.watchURL(id: videoId) }

    /// "Just now" · "12 min ago" · "3 hours ago" · "Yesterday" · "4 days ago" (the TV app's wording).
    public func agoLabel(now: Date = Date()) -> String {
        let mins = max(0, Int((now.timeIntervalSince(publishedDate) / 60).rounded()))
        if mins < 60 { return mins <= 1 ? "Just now" : "\(mins) min ago" }
        let hours = Int((Double(mins) / 60).rounded())
        if hours < 24 { return hours == 1 ? "1 hour ago" : "\(hours) hours ago" }
        let days = Int((Double(hours) / 24).rounded())
        return days == 1 ? "Yesterday" : "\(days) days ago"
    }
}
