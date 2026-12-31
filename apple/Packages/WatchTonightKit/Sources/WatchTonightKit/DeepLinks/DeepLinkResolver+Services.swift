import Foundation

/// Per-service rows of the §3.9 table that need more than the universal-link pattern.
extension DeepLinkResolver {
    static func netflix(_ input: Input) -> DeepLinkPlan {
        let search = Search.netflix(input.query)
        let appSearch = Search.netflixApp(input.query)
        var appLink: URL?
        if let custom = input.storedCustom {
            appLink = custom                                             // nflx:// stored → pass through
        } else if let web = input.storedWeb, web.host()?.lowercased().contains("netflix.com") == true {
            appLink = URL(string: "nflx://www.netflix.com\(web.path())")   // old tvOS conversion
        }
        switch input.platform {
        case .iOS, .visionOS:
            if let appLink { return input.plan([appLink], fallback: .web(search), direct: true) }
            return input.plan([appSearch], fallback: .web(search), direct: false)
        case .tvOS:
            if let appLink { return input.plan([appLink], fallback: .searchInApp(appSearch), direct: true) }
            return input.plan([appSearch], fallback: input.appStore, direct: false)
        case .macOS:
            if let web = input.storedWeb { return input.plan([web], fallback: .web(search), direct: true) }
            if let appLink, let web = URL(string: "https://www.netflix.com\(appLink.path())") {
                return input.plan([web], fallback: .web(search), direct: true)
            }
            return input.plan([search], fallback: .web(search), direct: false)
        }
    }

    /// Stored `deeplink?deeplinkData=…` URLs are preserved byte-for-byte.
    static func peacock(_ input: Input) -> DeepLinkPlan {
        let appSearch = Search.peacockApp(input.query)
        let stored = input.stored.map { [$0] } ?? []
        switch input.platform {
        case .iOS, .visionOS:
            return input.plan(stored + [appSearch], fallback: .web(Search.peacock), direct: input.stored != nil)
        case .tvOS:
            // The tvOS Peacock app registers `peacock://`, not iOS's `peacocktv://`, so without it every link fell
            // through to the App Store (2026-11-19). It opens the app's home screen when nothing more specific works.
            return input.plan(stored + [appSearch, Search.peacockTV], fallback: input.appStore, direct: input.stored != nil)
        case .macOS:
            if let web = input.storedWeb { return input.plan([web], fallback: .web(Search.peacock), direct: true) }
            return input.plan([Search.peacock], fallback: .web(Search.peacock), direct: false)
        }
    }

    /// tvOS: show deep links are broken, so only the app-opening `link.us` URL is offered.
    static func paramount(_ input: Input) -> DeepLinkPlan {
        if input.platform == .tvOS {
            return input.plan([Search.paramountTV], fallback: input.appStore, direct: false)
        }
        if let web = input.storedWeb { return input.plan([web], fallback: .web(Search.paramount), direct: true) }
        return input.plan([Search.paramount], fallback: .web(Search.paramount), direct: false)
    }

    static func prime(_ input: Input) -> DeepLinkPlan {
        let search = Search.prime(input.query)
        switch input.platform {
        case .iOS, .visionOS:
            var candidates: [URL] = []
            if let custom = input.storedCustom { candidates.append(custom) }
            if let web = input.storedWeb {
                if let aiv = primeAppLink(from: web) { candidates.append(aiv) }
                candidates.append(web)
            }
            if candidates.isEmpty { return input.plan([search], fallback: .web(search), direct: false) }
            return input.plan(candidates, fallback: .web(search), direct: true)
        case .tvOS:
            var candidates: [URL] = []
            if let custom = input.storedCustom { candidates.append(custom) }
            if let web = input.storedWeb, let aiv = primeAppLink(from: web) { candidates.append(aiv) }
            let direct = !candidates.isEmpty
            candidates.append(Search.primeHome)
            return input.plan(candidates, fallback: input.appStore, direct: direct)
        case .macOS:
            if let custom = input.storedCustom, let web = primeWebLink(from: custom) {
                return input.plan([web], fallback: .web(search), direct: true)
            }
            if let web = input.storedWeb { return input.plan([web], fallback: .web(search), direct: true) }
            return input.plan([search], fallback: .web(search), direct: false)
        }
    }

    /// `amazon.com/dp/{ASIN}`, `/gp/video/detail/{ASIN}`, `primevideo.com/detail/{id}` → `aiv://aiv/detail/{id}`.
    static func primeAppLink(from web: URL) -> URL? {
        guard let host = web.host()?.lowercased(), host.contains("amazon.com") || host.contains("primevideo.com") else { return nil }
        let parts = web.pathComponents.filter { $0 != "/" }
        var id: String?
        if let index = parts.firstIndex(of: "dp"), parts.count > index + 1 {
            id = parts[index + 1]
        } else if let index = parts.firstIndex(of: "detail"), parts.count > index + 1 {
            id = parts[index + 1]
        }
        guard let id, !id.isEmpty, id.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil else { return nil }
        return URL(string: "aiv://aiv/detail/\(id)")
    }

    /// `aiv://aiv/detail?gti={gti}` / `aiv://aiv/detail/{id}` → `https://www.primevideo.com/detail/{id}`.
    static func primeWebLink(from custom: URL) -> URL? {
        guard custom.scheme?.lowercased() == "aiv" else { return nil }
        let components = URLComponents(url: custom, resolvingAgainstBaseURL: false)
        if let gti = components?.queryItems?.first(where: { $0.name == "gti" })?.value, !gti.isEmpty {
            return URL(string: "https://www.primevideo.com/detail/\(gti)")
        }
        let parts = custom.pathComponents.filter { $0 != "/" }
        if let index = parts.firstIndex(of: "detail"), parts.count > index + 1 {
            return URL(string: "https://www.primevideo.com/detail/\(parts[index + 1])")
        }
        return nil
    }

    static func appleTV(_ input: Input) -> DeepLinkPlan {
        let search = Search.appleTV(input.query)
        let appSearch = Search.appleTVApp(input.query)
        switch input.platform {
        case .iOS, .visionOS, .macOS:
            if let web = input.storedWeb { return input.plan([web], fallback: .web(search), direct: true) }
            return input.plan([search], fallback: .web(search), direct: false)
        case .tvOS:
            if let web = input.storedWeb { return input.plan([web], fallback: .searchInApp(appSearch), direct: true) }
            return input.plan([appSearch], fallback: input.appStore, direct: false)
        }
    }
}
