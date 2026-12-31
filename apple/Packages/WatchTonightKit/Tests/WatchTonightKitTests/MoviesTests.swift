import Foundation
import Testing
@testable import WatchTonightKit

@Suite("Movies")
struct MoviesTests {
    private let json = """
    {"checkedAt":1763100000000,"syncStatus":"success","syncError":null,"fairRentMax":5.99,
     "worthRenting":[{"_id":"m1","jwId":"tm1","title":"Project Hail Mary","year":2026,"runtime":157,
       "posterUrl":"https://images.justwatch.com/poster/1/s718/x.jpg","rottenTomatoesScore":95,
       "appleUrl":"https://tv.apple.com/us/movie/project-hail-mary/umc.cmc.x","rentPrice":5.99,"buyPrice":19.99,
       "priceState":"fair","droppedFrom":19.99,"fairSince":1763000000000},
       {"jwId":"broken"}],
     "streaming":[{"jwId":"tm2","title":"The Invite","year":2026,"rentPrice":7.99,"priceState":"dropping",
       "streamingService":"max","streamingUrl":"https://play.hbomax.com/movie/x","streamingSince":"2026-10-23"}],
     "premium":[{"jwId":"tm3","title":"Spider-Man: Brand New Day","buyPrice":19.99,"priceState":"buy_only"},
                {"jwId":"tm4","title":"Future","rentPrice":19.99,"priceState":"something_new"}]}
    """

    private func list() throws -> MovieList {
        try JSONCoding.decoder().decode(MovieList.self, from: Data(json.utf8))
    }

    @Test func decodesSectionsAndSkipsBrokenRows() throws {
        let list = try list()
        #expect(list.worthRenting.count == 1)
        #expect(list.streaming.first?.service == .max)
        #expect(list.premium.count == 2)
        #expect(list.premium[1].priceState == .none)
        #expect(list.checkedDate != nil)
    }

    @Test func formatsPrices() throws {
        let list = try list()
        let hailMary = list.worthRenting[0]
        #expect(hailMary.priceLabel == "Rent $5.99")
        #expect(hailMary.wasLabel == "was $19.99")
        #expect(hailMary.metaLine == "2026 · 2h 37m · 🍅 95%")
        #expect(list.premium[0].priceLabel == "Buy only · $19.99")
    }

    @Test func standInsOpenAppleTVOrTheService() throws {
        let list = try list()
        let apple = DeepLinkResolver.plan(for: list.worthRenting[0].appleTVStandIn, platform: .iOS)
        #expect(apple?.candidates.first?.host() == "tv.apple.com")
        #expect(list.streaming[0].streamingStandIn?.streamingService == .max)
        #expect(list.premium[0].streamingStandIn == nil)
    }

    @MainActor @Test func dismissHidesAndRollsBackOnFailure() async throws {
        let list = try list()
        let ok = MockMoviesAPI(list: list)
        let store = MoviesStore(settings: AppSettings(defaults: TestEnv.defaults()), apiFactory: { _ in ok })
        await store.load()
        #expect(await store.dismiss(list.worthRenting[0]))
        #expect(store.list?.worthRenting.isEmpty == true)
        #expect(await ok.dismissed() == ["tm1"])

        let failing = MockMoviesAPI(list: list, fail: true)
        let other = MoviesStore(settings: AppSettings(defaults: TestEnv.defaults()), apiFactory: { _ in failing })
        await other.load()
        #expect(await other.dismiss(list.worthRenting[0]) == false)
        #expect(other.list?.worthRenting.count == 1)
        #expect(other.errorMessage != nil)
    }
}

private actor MockMoviesAPI: MoviesAPIClient {
    let list: MovieList
    let fail: Bool
    private var recorded: [String] = []

    init(list: MovieList, fail: Bool = false) {
        self.list = list
        self.fail = fail
    }

    func fetchMovies() async throws(APIError) -> MovieList { list }

    func dismiss(jwId: String) async throws(APIError) {
        if fail { throw APIError.offline }
        recorded.append(jwId)
    }

    func dismissed() -> [String] { recorded }
}
