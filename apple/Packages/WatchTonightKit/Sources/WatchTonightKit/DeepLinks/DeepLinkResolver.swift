import Foundation

/// Table-driven resolver for §3.9. Pure: no platform checks beyond the `platform` argument.
public enum DeepLinkResolver {
    /// `nil` when the service is unknown/recommendations and the row has no stored https URL
    /// (the Open button is hidden; the trailer becomes the primary action).
    public static func plan(for show: Show, platform: DeepLinkPlatform = .current) -> DeepLinkPlan? {
        let input = Input(show: show, platform: platform)
        switch show.streamingService {
        case .netflix: return netflix(input)
        case .disney: return universalLink(input, search: Search.disney(input.query), searchInAppToo: true)
        case .max: return universalLink(input, search: Search.max(input.query), searchInAppToo: true)
        case .peacock: return peacock(input)
        case .paramount: return paramount(input)
        case .prime: return prime(input)
        case .appletv: return appleTV(input)
        case .starz: return universalLink(input, search: Search.starz(input.query), searchInAppToo: true)
        case .recommendations, .unknown: return unknownService(input)
        }
    }

    /// YouTube trailers go to the YouTube app where one exists; other hosts open as-is.
    public static func trailerPlan(for show: Show, platform: DeepLinkPlatform = .current) -> DeepLinkPlan? {
        guard let raw = show.trailerUrl?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        let service = show.streamingService
        if let id = TrailerLink.videoID(from: raw) {
            let watch = TrailerLink.watchURL(id: id)
            switch platform {
            case .iOS, .visionOS:
                return DeepLinkPlan(candidates: [TrailerLink.appURL(id: id)], fallback: .web(watch),
                                    label: "Watch Trailer", opensShowDirectly: true, service: service)
            case .tvOS:
                return DeepLinkPlan(candidates: [TrailerLink.tvAppURL(id: id)], fallback: .appStore(TrailerLink.youTubeAppStoreURL),
                                    label: "Watch Trailer", opensShowDirectly: true, service: service)
            case .macOS:
                return DeepLinkPlan(candidates: [watch], fallback: .web(watch),
                                    label: "Watch Trailer", opensShowDirectly: true, service: service)
            }
        }
        guard let url = URLParsing.httpURL(from: raw) else { return nil }
        return DeepLinkPlan(candidates: [url], fallback: platform.hasBrowser ? .web(url) : .none,
                            label: "Watch Trailer", opensShowDirectly: true, service: service)
    }

    // MARK: - Shared pieces

    struct Input {
        let show: Show
        let platform: DeepLinkPlatform
        let service: StreamingService
        /// Trimmed, parseable `appUrl` (any scheme) or nil.
        let stored: URL?
        /// Percent-encoded title for search URLs.
        let query: String

        init(show: Show, platform: DeepLinkPlatform) {
            self.show = show
            self.platform = platform
            service = show.streamingService
            let trimmed = show.appUrl?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            stored = trimmed.isEmpty ? nil : URL(string: trimmed)
            query = Formatting.queryEncoded(show.title)
        }

        var storedWeb: URL? { stored.flatMap { Self.isWeb($0) ? $0 : nil } }
        var storedCustom: URL? { stored.flatMap { Self.isWeb($0) ? nil : $0 } }
        var appStore: DeepLinkPlan.Fallback { service.appStoreURL.map { .appStore($0) } ?? .none }

        static func isWeb(_ url: URL) -> Bool {
            let scheme = url.scheme?.lowercased()
            return scheme == "https" || scheme == "http"
        }

        func plan(_ candidates: [URL], fallback: DeepLinkPlan.Fallback, direct: Bool) -> DeepLinkPlan {
            DeepLinkPlan(candidates: candidates, fallback: fallback,
                         label: DeepLinkPlan.label(for: service, opensShowDirectly: direct),
                         opensShowDirectly: direct, service: service)
        }
    }

    enum Search {
        static func netflix(_ q: String) -> URL { URL(string: "https://www.netflix.com/search?q=\(q)")! }
        static func netflixApp(_ q: String) -> URL { URL(string: "nflx://www.netflix.com/search?q=\(q)")! }
        static func disney(_ q: String) -> URL { URL(string: "https://www.disneyplus.com/search/\(q)")! }
        static func max(_ q: String) -> URL { URL(string: "https://play.hbomax.com/search?q=\(q)")! }
        static func starz(_ q: String) -> URL { URL(string: "https://www.starz.com/us/en/search?q=\(q)")! }
        static let peacock = URL(string: "https://www.peacocktv.com/search")!
        static func peacockApp(_ q: String) -> URL { URL(string: "peacocktv://search?query=\(q)")! }
        static let peacockTV = URL(string: "peacock://")!
        static let paramount = URL(string: "https://www.paramountplus.com/search/")!
        static let paramountTV = URL(string: "https://link.us.paramountplus.com/")!
        static func prime(_ q: String) -> URL { URL(string: "https://www.primevideo.com/search/ref=atv_nb_sr?phrase=\(q)")! }
        static let primeHome = URL(string: "aiv://aiv/home")!
        static func appleTV(_ q: String) -> URL { URL(string: "https://tv.apple.com/us/search?term=\(q)")! }
        static func appleTVApp(_ q: String) -> URL { URL(string: "https://tv.apple.com/us/search/\(q)")! }
    }

    /// Disney+/Hulu, Max: the stored https URL is a universal link on every platform.
    static func universalLink(_ input: Input, search: URL, searchInAppToo: Bool) -> DeepLinkPlan {
        if let stored = input.storedWeb {
            let fallback: DeepLinkPlan.Fallback = input.platform.hasBrowser ? .web(search) : .searchInApp(search)
            return input.plan([stored], fallback: fallback, direct: true)
        }
        let fallback: DeepLinkPlan.Fallback = input.platform.hasBrowser ? .web(search) : input.appStore
        return input.plan([search], fallback: fallback, direct: false)
    }

    /// Recommendations / unknown: only a stored https URL can be opened; nothing else is offered.
    static func unknownService(_ input: Input) -> DeepLinkPlan? {
        guard let stored = input.storedWeb else { return nil }
        return input.plan([stored], fallback: .none, direct: true)
    }
}
