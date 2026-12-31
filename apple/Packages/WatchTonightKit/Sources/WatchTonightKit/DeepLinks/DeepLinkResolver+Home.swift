import Foundation

/// The app-link row on Watching (2026-12-29, after the Frame TV app): one tap opens a streaming app's home screen.
extension DeepLinkResolver {
    /// The apps in the row, in a fixed order. No Hulu: Alex watches it inside Disney+ (2026-12-28).
    public enum QuickApp: String, CaseIterable, Hashable, Sendable, Identifiable {
        case netflix, prime, disney, max, peacock, paramount, appletv, starz, youtube, spotify

        public var id: String { rawValue }

        /// The tracked service (nil for YouTube and Spotify, which aren't ones).
        public var service: StreamingService? {
            switch self {
            case .youtube, .spotify: nil
            default: StreamingService(rawID: rawValue)
            }
        }

        public var appName: String {
            switch self {
            case .youtube: "YouTube"
            case .spotify: "Spotify"
            default: service?.appName ?? rawValue
            }
        }
    }

    /// Opens the app (custom scheme first where the app has one, then its website, which the app takes over when it
    /// claims the domain). macOS opens the website.
    public static func homePlan(for app: QuickApp, platform: DeepLinkPlatform = .current) -> DeepLinkPlan {
        let web: URL
        var custom: URL?
        switch app {
        case .netflix: web = URL(string: "https://www.netflix.com/browse")!; custom = URL(string: "nflx://www.netflix.com/browse")
        case .prime: web = URL(string: "https://www.primevideo.com")!; custom = Search.primeHome
        case .disney: web = URL(string: "https://www.disneyplus.com/home")!; custom = URL(string: "disneyplus://")
        case .max: web = URL(string: "https://play.hbomax.com")!; custom = URL(string: "hbomax://")
        case .peacock: web = URL(string: "https://www.peacocktv.com/watch/home")!; custom = URL(string: "peacocktv://")
        case .paramount: web = URL(string: "https://www.paramountplus.com/home/")!
        case .appletv: web = URL(string: "https://tv.apple.com")!
        case .starz: web = URL(string: "https://www.starz.com/us/en/")!
        case .youtube: web = URL(string: "https://www.youtube.com")!; custom = URL(string: "youtube://")
        case .spotify: web = URL(string: "https://open.spotify.com")!; custom = URL(string: "spotify://")
        }
        let service = app.service ?? .unknown(app.appName)
        let candidates: [URL]
        switch platform {
        case .macOS: candidates = [web]
        case .iOS, .visionOS, .tvOS: candidates = (custom.map { [$0] } ?? []) + [web]
        }
        return DeepLinkPlan(candidates: candidates, fallback: .web(web), label: "Open \(app.appName)",
                            opensShowDirectly: false, service: service)
    }

    /// A YouTube video: the YouTube app where there is one, else the watch page.
    public static func youTubePlan(videoID: String, platform: DeepLinkPlatform = .current) -> DeepLinkPlan {
        let watch = TrailerLink.watchURL(id: videoID)
        let candidates: [URL]
        switch platform {
        case .macOS: candidates = [watch]
        case .tvOS: candidates = [TrailerLink.tvAppURL(id: videoID), watch]
        case .iOS, .visionOS: candidates = [TrailerLink.appURL(id: videoID), watch]
        }
        return DeepLinkPlan(candidates: candidates, fallback: .web(watch), label: "Open in YouTube",
                            opensShowDirectly: true, service: .unknown("YouTube"))
    }
}
