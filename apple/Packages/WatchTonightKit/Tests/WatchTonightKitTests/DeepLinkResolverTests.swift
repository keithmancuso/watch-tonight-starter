import Foundation
import Testing
@testable import WatchTonightKit

@Suite("DeepLinkResolver")
struct DeepLinkResolverTests {
    private func show(_ service: String, title: String = "My Show", appUrl: String? = nil, trailer: String? = nil) -> Show {
        var show = Show.make("x", title: title, service: service)
        show.appUrl = appUrl
        show.trailerUrl = trailer
        return show
    }

    private func plan(_ service: String, _ appUrl: String?, _ platform: DeepLinkPlatform, title: String = "My Show") throws -> DeepLinkPlan {
        try #require(DeepLinkResolver.plan(for: show(service, title: title, appUrl: appUrl), platform: platform))
    }

    private func strings(_ plan: DeepLinkPlan) -> [String] { plan.candidates.map(\.absoluteString) }

    // MARK: Netflix

    @Test func netflixStoredTitle() throws {
        let stored = "https://www.netflix.com/title/81627130"
        for platform in [DeepLinkPlatform.iOS, .visionOS] {
            let p = try plan("netflix", stored, platform)
            #expect(strings(p) == ["nflx://www.netflix.com/title/81627130"])
            #expect(p.fallback == .web(URL(string: "https://www.netflix.com/search?q=My%20Show")!))
            #expect(p.opensShowDirectly && p.label == "Open in Netflix")
        }
        let tv = try plan("netflix", stored, .tvOS)
        #expect(strings(tv) == ["nflx://www.netflix.com/title/81627130"])
        #expect(tv.fallback == .searchInApp(URL(string: "nflx://www.netflix.com/search?q=My%20Show")!))
        let mac = try plan("netflix", stored, .macOS)
        #expect(strings(mac) == [stored])
        #expect(mac.fallback == .web(URL(string: "https://www.netflix.com/search?q=My%20Show")!))
    }

    @Test func netflixNoStored() throws {
        let ios = try plan("netflix", nil, .iOS)
        #expect(strings(ios) == ["nflx://www.netflix.com/search?q=My%20Show"])
        #expect(ios.fallback == .web(URL(string: "https://www.netflix.com/search?q=My%20Show")!))
        #expect(!ios.opensShowDirectly && ios.label == "Open Netflix")
        let tv = try plan("netflix", nil, .tvOS)
        #expect(strings(tv) == ["nflx://www.netflix.com/search?q=My%20Show"])
        #expect(tv.fallback == .appStore(StreamingService.netflix.appStoreURL!))
        let mac = try plan("netflix", nil, .macOS)
        #expect(strings(mac) == ["https://www.netflix.com/search?q=My%20Show"])
        #expect(mac.fallback == .web(URL(string: "https://www.netflix.com/search?q=My%20Show")!))
    }

    @Test func netflixStoredCustomSchemePassesThrough() throws {
        let p = try plan("netflix", "nflx://www.netflix.com/watch/1", .iOS)
        #expect(strings(p) == ["nflx://www.netflix.com/watch/1"])
        let mac = try plan("netflix", "nflx://www.netflix.com/watch/1", .macOS)
        #expect(strings(mac) == ["https://www.netflix.com/watch/1"])
    }

    // MARK: Disney+/Hulu and Max (universal links)

    @Test func disneyAndHuluUniversalLinks() throws {
        for stored in ["https://www.disneyplus.com/play/7555ee6f", "https://www.hulu.com/series/the-testaments-9e859f3c"] {
            for platform in DeepLinkPlatform.allCases {
                let p = try plan("disney", stored, platform)
                #expect(strings(p) == [stored])
                let search = URL(string: "https://www.disneyplus.com/search/My%20Show")!
                #expect(p.fallback == (platform == .tvOS ? .searchInApp(search) : .web(search)))
                #expect(p.opensShowDirectly && p.label == "Open in Disney+")
            }
        }
        let none = try plan("disney", nil, .tvOS)
        #expect(strings(none) == ["https://www.disneyplus.com/search/My%20Show"])
        #expect(none.fallback == .appStore(StreamingService.disney.appStoreURL!))
        #expect(!none.opensShowDirectly)
    }

    @Test func maxUniversalLinks() throws {
        let stored = "https://play.hbomax.com/video/watch/2ec1eab2"
        let search = URL(string: "https://play.hbomax.com/search?q=My%20Show")!
        #expect(try plan("max", stored, .iOS).fallback == .web(search))
        #expect(try plan("max", stored, .tvOS).fallback == .searchInApp(search))
        #expect(try plan("max", stored, .macOS).fallback == .web(search))
        #expect(strings(try plan("max", stored, .visionOS)) == [stored])
        #expect(try plan("max", stored, .iOS).label == "Open in HBO Max")
        let none = try plan("max", nil, .iOS)
        #expect(strings(none) == [search.absoluteString] && none.fallback == .web(search) && !none.opensShowDirectly)
    }

    // MARK: Peacock

    @Test func peacockDeeplinkDataIsByteForByte() throws {
        let stored = "https://www.peacocktv.com/deeplink?deeplinkData=%7B%22providerSeriesId%22%3A%225450070667041624112%22%2C%22type%22%3A%22SERIES%22%2C%22action%22%3A%22PDP%22%7D"
        let ios = try plan("peacock", stored, .iOS)
        #expect(strings(ios) == [stored, "peacocktv://search?query=My%20Show"])
        #expect(ios.fallback == .web(URL(string: "https://www.peacocktv.com/search")!))
        #expect(ios.opensShowDirectly)
        let tv = try plan("peacock", stored, .tvOS)
        #expect(strings(tv) == [stored, "peacocktv://search?query=My%20Show", "peacock://"])
        #expect(tv.fallback == .appStore(StreamingService.peacock.appStoreURL!))
        let mac = try plan("peacock", stored, .macOS)
        #expect(strings(mac) == [stored] && mac.fallback == .web(URL(string: "https://www.peacocktv.com/search")!))
        let none = try plan("peacock", nil, .iOS)
        #expect(strings(none) == ["peacocktv://search?query=My%20Show"] && !none.opensShowDirectly)
        #expect(strings(try plan("peacock", nil, .macOS)) == ["https://www.peacocktv.com/search"])
    }

    // MARK: Paramount+

    @Test func paramountTVOSOnlyOpensTheApp() throws {
        let stored = "https://www.paramountplus.com/shows/mobland/"
        for appUrl in [stored, nil] {
            let tv = try plan("paramount", appUrl, .tvOS)
            #expect(strings(tv) == ["https://link.us.paramountplus.com/"])
            #expect(!tv.opensShowDirectly && tv.label == "Open Paramount+")
            #expect(tv.fallback == .appStore(StreamingService.paramount.appStoreURL!))
        }
        let search = URL(string: "https://www.paramountplus.com/search/")!
        for platform in [DeepLinkPlatform.iOS, .visionOS, .macOS] {
            let p = try plan("paramount", stored, platform)
            #expect(strings(p) == [stored] && p.fallback == .web(search) && p.opensShowDirectly)
            let none = try plan("paramount", nil, platform)
            #expect(strings(none) == [search.absoluteString] && none.fallback == .web(search) && !none.opensShowDirectly)
        }
    }

    // MARK: Prime Video

    @Test func primeGTIPassThrough() throws {
        let gti = "aiv://aiv/detail?gti=amzn1.dv.gti.9c29d73e-bb86-4eb8-b0ea-8bc027523ea7"
        let ios = try plan("prime", gti, .iOS)
        #expect(strings(ios) == [gti])
        #expect(ios.fallback == .web(URL(string: "https://www.primevideo.com/search/ref=atv_nb_sr?phrase=My%20Show")!))
        let tv = try plan("prime", gti, .tvOS)
        #expect(strings(tv) == [gti, "aiv://aiv/home"])
        #expect(tv.fallback == .appStore(StreamingService.prime.appStoreURL!))
        #expect(tv.opensShowDirectly)
        let mac = try plan("prime", gti, .macOS)
        #expect(strings(mac) == ["https://www.primevideo.com/detail/amzn1.dv.gti.9c29d73e-bb86-4eb8-b0ea-8bc027523ea7"])
        #expect(mac.fallback == .web(URL(string: "https://www.primevideo.com/search/ref=atv_nb_sr?phrase=My%20Show")!))
    }

    @Test func primeASINConversions() throws {
        let dp = "https://www.amazon.com/dp/B0BZWZVGML"
        let ios = try plan("prime", dp, .iOS)
        #expect(strings(ios) == ["aiv://aiv/detail/B0BZWZVGML", dp])
        let tv = try plan("prime", dp, .tvOS)
        #expect(strings(tv) == ["aiv://aiv/detail/B0BZWZVGML", "aiv://aiv/home"])
        #expect(strings(try plan("prime", dp, .macOS)) == [dp])

        let gp = "https://www.amazon.com/gp/video/detail/B0CASIN123/ref=atv_dp"
        #expect(strings(try plan("prime", gp, .visionOS)) == ["aiv://aiv/detail/B0CASIN123", gp])

        let pv = "https://www.primevideo.com/detail/0ABCDEF/ref=atv_sr_fle_c_Tn74RA_1_1_1"
        #expect(strings(try plan("prime", pv, .iOS)) == ["aiv://aiv/detail/0ABCDEF", pv])

        #expect(strings(try plan("prime", "aiv://aiv/detail/B0BZWZVGML", .macOS)) == ["https://www.primevideo.com/detail/B0BZWZVGML"])
        #expect(strings(try plan("prime", "https://www.amazon.com/Prime-Video/b?node=2676882011", .iOS)) == ["https://www.amazon.com/Prime-Video/b?node=2676882011"])
    }

    @Test func primeNoStored() throws {
        let search = "https://www.primevideo.com/search/ref=atv_nb_sr?phrase=My%20Show"
        let ios = try plan("prime", nil, .iOS)
        #expect(strings(ios) == [search] && ios.fallback == .web(URL(string: search)!) && !ios.opensShowDirectly)
        let tv = try plan("prime", nil, .tvOS)
        #expect(strings(tv) == ["aiv://aiv/home"] && !tv.opensShowDirectly && tv.label == "Open Prime Video")
        #expect(strings(try plan("prime", nil, .macOS)) == [search])
    }

    // MARK: Apple TV+

    @Test func appleTV() throws {
        let stored = "https://tv.apple.com/us/show/dark-matter/umc.cmc.4luj45vtqpmjsvb6sc2675oeg"
        let search = URL(string: "https://tv.apple.com/us/search?term=My%20Show")!
        for platform in [DeepLinkPlatform.iOS, .visionOS, .macOS] {
            let p = try plan("appletv", stored, platform)
            #expect(strings(p) == [stored] && p.fallback == .web(search) && p.label == "Open in Apple TV")
        }
        let tv = try plan("appletv", stored, .tvOS)
        #expect(strings(tv) == [stored])
        #expect(tv.fallback == .searchInApp(URL(string: "https://tv.apple.com/us/search/My%20Show")!))
        let tvNone = try plan("appletv", nil, .tvOS)
        #expect(strings(tvNone) == ["https://tv.apple.com/us/search/My%20Show"] && !tvNone.opensShowDirectly)
        #expect(strings(try plan("appletv", nil, .iOS)) == [search.absoluteString])
    }

    // MARK: Recommendations / unknown / empty

    @Test func unknownServicesNeedAStoredWebURL() throws {
        for service in ["recommendations", "next", "hulu-legacy"] {
            for platform in DeepLinkPlatform.allCases {
                #expect(DeepLinkResolver.plan(for: show(service), platform: platform) == nil)
                #expect(DeepLinkResolver.plan(for: show(service, appUrl: "   "), platform: platform) == nil)
                #expect(DeepLinkResolver.plan(for: show(service, appUrl: "custom://x"), platform: platform) == nil)
                let p = try #require(DeepLinkResolver.plan(for: show(service, appUrl: "https://example.com/show"), platform: platform))
                #expect(strings(p) == ["https://example.com/show"] && p.fallback == .none && p.opensShowDirectly)
            }
        }
    }

    @Test func whitespaceOnlyAppUrlCountsAsMissing() throws {
        let p = try plan("netflix", "  ", .iOS)
        #expect(strings(p) == ["nflx://www.netflix.com/search?q=My%20Show"])
    }

    @Test func titlesArePercentEncoded() throws {
        let p = try plan("netflix", nil, .iOS, title: "Schitt's Creek & Co.")
        #expect(strings(p) == ["nflx://www.netflix.com/search?q=Schitt%27s%20Creek%20%26%20Co%2E"])
    }

    @Test func tvOSNeverFallsBackToTheWeb() throws {
        for show in try Fixtures.liveShows() {
            guard let plan = DeepLinkResolver.plan(for: show, platform: .tvOS) else { continue }
            if case .web = plan.fallback { Issue.record("tvOS web fallback for \(show.title)") }
        }
    }

    @Test func macOSAlwaysHasAWebCandidateForKnownServices() throws {
        for show in try Fixtures.liveShows() where StreamingService.known.contains(show.streamingService) && show.streamingService != .recommendations {
            let plan = try #require(DeepLinkResolver.plan(for: show, platform: .macOS))
            #expect(plan.firstWebCandidate != nil, Comment(rawValue: show.title))
        }
    }

    // MARK: Trailer

    @Test func trailerPlans() throws {
        let yt = show("max", trailer: "https://www.youtube.com/watch?v=L00r5BGgP64")
        let ios = try #require(DeepLinkResolver.trailerPlan(for: yt, platform: .iOS))
        #expect(strings(ios) == ["youtube://www.youtube.com/watch?v=L00r5BGgP64"])
        #expect(ios.fallback == .web(URL(string: "https://www.youtube.com/watch?v=L00r5BGgP64")!))
        #expect(ios.label == "Watch Trailer")
        let tv = try #require(DeepLinkResolver.trailerPlan(for: yt, platform: .tvOS))
        #expect(strings(tv) == ["youtube://watch/L00r5BGgP64"])
        #expect(tv.fallback == .appStore(TrailerLink.youTubeAppStoreURL))
        let mac = try #require(DeepLinkResolver.trailerPlan(for: yt, platform: .macOS))
        #expect(strings(mac) == ["https://www.youtube.com/watch?v=L00r5BGgP64"])
        #expect(mac.fallback == .web(URL(string: "https://www.youtube.com/watch?v=L00r5BGgP64")!))

        let other = show("max", trailer: "https://vimeo.com/123")
        #expect(strings(try #require(DeepLinkResolver.trailerPlan(for: other, platform: .iOS))) == ["https://vimeo.com/123"])
        #expect(try #require(DeepLinkResolver.trailerPlan(for: other, platform: .tvOS)).fallback == .none)
        #expect(DeepLinkResolver.trailerPlan(for: show("max"), platform: .iOS) == nil)
        #expect(DeepLinkResolver.trailerPlan(for: show("max", trailer: "  "), platform: .iOS) == nil)
    }

    @Test func fallbackCopy() {
        #expect(DeepLinkPlan.Fallback.web(URL(string: "https://a")!).actionTitle == "Open website")
        #expect(DeepLinkPlan.Fallback.searchInApp(URL(string: "https://a")!).actionTitle == "Search in app")
        #expect(DeepLinkPlan.Fallback.appStore(URL(string: "https://a")!).actionTitle == "Get the app")
        #expect(DeepLinkPlan.Fallback.none.actionTitle == nil && DeepLinkPlan.Fallback.none.url == nil)
    }
}
