import Foundation

/// A live news channel on the News tab. Same list as the Frame TV app (`tizen/js/live.js`). Channels with a YouTube handle are
/// looked up on `youtube.com/@handle/live` and open that stream in the YouTube app; the rest open their own live page
/// (the TV uses Samsung TV Plus for those, which has no iPhone app).
public struct LiveNewsChannel: Hashable, Sendable, Identifiable {
    public enum Group: String, Hashable, Sendable, CaseIterable {
        case local, national, international

        public var title: String {
            switch self {
            case .local: "Live · San Francisco"
            case .national: "Live · National"
            case .international: "Live · International"
            }
        }
    }

    public var id: String
    public var group: Group
    public var name: String
    /// Shown when nothing is live, or for web channels.
    public var note: String
    /// Tile color (hex, "#rrggbb").
    public var colorHex: String
    /// YouTube handle without the "@".
    public var youtubeHandle: String?
    /// Live page for channels that don't stream on YouTube.
    public var webURL: URL?

    public init(id: String, group: Group, name: String, note: String, colorHex: String, youtubeHandle: String? = nil, webURL: URL? = nil) {
        self.id = id
        self.group = group
        self.name = name
        self.note = note
        self.colorHex = colorHex
        self.youtubeHandle = youtubeHandle
        self.webURL = webURL
    }

    public var liveLookupURL: URL? {
        youtubeHandle.flatMap { URL(string: "https://www.youtube.com/@\($0)/live") }
    }

    public static let all: [LiveNewsChannel] = [
        // Local, San Francisco
        .init(id: "ktvu", group: .local, name: "KTVU FOX 2", note: "FOX Local 24/7", colorHex: "#003f87", youtubeHandle: "KTVUFOX2"),
        .init(id: "abc7", group: .local, name: "ABC7 Bay Area", note: "Live on abc7news.com", colorHex: "#1a1a1a",
              webURL: URL(string: "https://abc7news.com/watch/live/")),
        .init(id: "nbcba", group: .local, name: "NBC Bay Area News", note: "Live on nbcbayarea.com", colorHex: "#5b2c86",
              webURL: URL(string: "https://www.nbcbayarea.com/watch/")),
        .init(id: "kpix", group: .local, name: "CBS News Bay Area", note: "Live on cbsnews.com", colorHex: "#0a5bd8",
              webURL: URL(string: "https://www.cbsnews.com/sanfrancisco/live/")),
        .init(id: "kron", group: .local, name: "KRON 4", note: "Live during newscasts", colorHex: "#b3001b", youtubeHandle: "kron4tv"),
        // National
        .init(id: "nbcnow", group: .national, name: "NBC News NOW", note: "24/7", colorHex: "#2a2a2a", youtubeHandle: "NBCNews"),
        .init(id: "abclive", group: .national, name: "ABC News Live", note: "24/7", colorHex: "#111111", youtubeHandle: "ABCNews"),
        .init(id: "cbs247", group: .national, name: "CBS News 24/7", note: "Live on cbsnews.com", colorHex: "#0a5bd8",
              webURL: URL(string: "https://www.cbsnews.com/live/")),
        .init(id: "livenow", group: .national, name: "LiveNOW from FOX", note: "Live events", colorHex: "#003f87", youtubeHandle: "LiveNOWFOX"),
        .init(id: "pbs", group: .national, name: "PBS NewsHour", note: "Live at 3 PM, and big events", colorHex: "#2638c4", youtubeHandle: "PBSNewsHour"),
        // International, all in English
        .init(id: "aljazeera", group: .international, name: "Al Jazeera English", note: "Doha, 24/7", colorHex: "#b8741a", youtubeHandle: "aljazeeraenglish"),
        .init(id: "bbc", group: .international, name: "BBC News", note: "London, live for big stories", colorHex: "#a80000", youtubeHandle: "BBCNews"),
        .init(id: "sky", group: .international, name: "Sky News", note: "London, 24/7", colorHex: "#8a0f1c", youtubeHandle: "SkyNews"),
        .init(id: "france24", group: .international, name: "France 24", note: "Paris, 24/7", colorHex: "#0077a8", youtubeHandle: "France24_en"),
        .init(id: "dw", group: .international, name: "DW News", note: "Berlin, 24/7", colorHex: "#05295e", youtubeHandle: "dwnews"),
        .init(id: "euronews", group: .international, name: "Euronews", note: "Lyon, 24/7", colorHex: "#1b2a6b", youtubeHandle: "euronews"),
        .init(id: "nhk", group: .international, name: "NHK World-Japan", note: "Tokyo, 24/7", colorHex: "#23508f", youtubeHandle: "NHKWORLDJAPAN"),
        .init(id: "abcau", group: .international, name: "ABC News Australia", note: "Sydney, 24/7", colorHex: "#1c1c1c", youtubeHandle: "abcnewsaustralia"),
        .init(id: "cbc", group: .international, name: "CBC News", note: "Toronto", colorHex: "#b3150f", youtubeHandle: "cbcnews"),
    ]

    public static func channels(in group: Group) -> [LiveNewsChannel] { all.filter { $0.group == group } }
}

/// What a channel's `/live` page said.
public struct LiveStreamState: Hashable, Sendable {
    /// nil when the channel isn't live right now.
    public var videoID: String?
    public var title: String
    public var checkedAt: Date

    public init(videoID: String?, title: String, checkedAt: Date) {
        self.videoID = videoID
        self.title = title
        self.checkedAt = checkedAt
    }

    public var isLive: Bool { videoID != nil }
    public var thumbnailURL: URL? { videoID.flatMap { URL(string: "https://i.ytimg.com/vi/\($0)/hqdefault_live.jpg") } }
}

public enum LiveStreamPage {
    /// The live video on a channel's `/live` page, or nil when YouTube served the channel page (nothing live).
    /// Same rules as the TV app's parser.
    public static func parse(_ html: String) -> (videoID: String, title: String)? {
        guard html.contains("is_viewed_live\",\"value\":\"True\""),
              let id = firstMatch(#""currentVideoEndpoint".{0,600}?"watchEndpoint":\{"videoId":"([\w-]{11})""#, in: html)
        else { return nil }
        var title = firstMatch(#""videoPrimaryInfoRenderer":\{"title":\{"runs":\[\{"text":"((?:[^"\\]|\\.)*)""#, in: html)
            ?? firstMatch(#"<meta name="title" content="([^"]+)""#, in: html) ?? ""
        if let data = "\"\(title)\"".data(using: .utf8), let decoded = try? JSONDecoder().decode(String.self, from: data) {
            title = decoded
        }
        title = title.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "\u{2019}")
        return (id, title)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
              let r = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }
}
