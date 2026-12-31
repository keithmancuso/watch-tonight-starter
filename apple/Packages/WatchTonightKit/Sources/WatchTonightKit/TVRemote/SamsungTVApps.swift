import Foundation

/// The streaming apps on Alex's Frame and how to open a show in each one from outside the TV.
///
/// Ids are Samsung Smart Hub app ids (read off the Frame on 2026-12-28, same table as `tizen/js/launch.js`). A deep
/// link rides in `metaTag`, the same string a Tizen app gets as its `PAYLOAD`. Which form each partner app reads is
/// undocumented, so only Netflix and YouTube get a show-level link; the rest open the app (and the URL is sent along
/// in case the app reads it).
public enum SamsungTVApps {
    public struct Launch: Hashable, Sendable {
        public var appID: String
        /// nil = open the app's home screen.
        public var metaTag: String?
        public var appName: String
    }

    static let appIDs: [String: [String]] = [
        "netflix": ["3201907018807", "11101200001"],
        "prime": ["3201910019365", "3201512006785"],
        "disney": ["3201901017640"],
        "hulu": ["3201601007625"],
        "peacock": ["3202006020991"],
        "max": ["3202301029760", "3201601007230"],
        "paramount": ["3201710014981"],
        "appletv": ["3201807016597"],
        "starz": ["3201707014448"],
        "youtube": ["111299001912"],
    ]

    static let appNames: [String: String] = [
        "netflix": "Netflix", "prime": "Prime Video", "disney": "Disney+", "hulu": "Hulu", "peacock": "Peacock",
        "max": "HBO Max", "paramount": "Paramount+", "appletv": "Apple TV", "starz": "STARZ", "youtube": "YouTube",
    ]

    /// Launch attempts for a show, best first: a deep link when one is known, then the bare app.
    public static func launches(for show: Show) -> [Launch] {
        let url = show.appUrl.flatMap { $0.isEmpty ? nil : $0 }
        let key = appKey(service: show.service, url: url)
        return launches(appKey: key, url: url)
    }

    /// Launch attempts for a link (a YouTube video, a sports game) or a service id.
    public static func launches(appKey: String, url: String?) -> [Launch] {
        guard let ids = appIDs[appKey], let name = appNames[appKey] else { return [] }
        var tags: [String?] = []
        switch appKey {
        case "netflix":
            if let id = url.flatMap(netflixID) {
                tags.append("m=\(id)&source_type_payload=groupIndex%3D2%26tileIndex%3D6%26action%3Dmdp%26movieId%3D\(id)")
            }
        case "youtube":
            if let id = url.flatMap(youtubeID) { tags.append("v=\(id)") }
        default:
            if let url { tags.append(url) }
        }
        tags.append(nil)
        // The first id is the one installed on the Frame; the others are older listings of the same app.
        return tags.map { Launch(appID: ids[0], metaTag: $0, appName: name) }
            + ids.dropFirst().map { Launch(appID: $0, metaTag: nil, appName: name) }
    }

    /// Which TV app a link belongs to; Hulu links ride on the "disney" service in Watch Tonight's data.
    static func appKey(service: String, url: String?) -> String {
        let host = url.flatMap { URL(string: $0)?.host?.lowercased() } ?? ""
        let hosts: [(String, String)] = [
            ("hulu.com", "hulu"), ("netflix.com", "netflix"), ("primevideo.com", "prime"), ("amazon.com", "prime"),
            ("disneyplus.com", "disney"), ("peacocktv.com", "peacock"), ("hbomax.com", "max"), ("max.com", "max"),
            ("paramountplus.com", "paramount"), ("tv.apple.com", "appletv"), ("youtube.com", "youtube"),
            ("youtu.be", "youtube"),
        ]
        if let match = hosts.first(where: { host == $0.0 || host.hasSuffix("." + $0.0) }) { return match.1 }
        return service
    }

    static func netflixID(_ url: String) -> String? {
        firstMatch(#"netflix\.com/(?:[a-z-]+/)?(?:title|watch)/(\d+)"#, in: url)
    }

    static func youtubeID(_ url: String) -> String? {
        firstMatch(#"(?:v=|youtu\.be/|/embed/|/shorts/)([A-Za-z0-9_-]{11})"#, in: url)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }
}
