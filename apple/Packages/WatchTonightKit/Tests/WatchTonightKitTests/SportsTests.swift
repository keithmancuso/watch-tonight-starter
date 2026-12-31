import Foundation
import Testing
@testable import WatchTonightKit

@Suite("Sports")
struct SportsTests {
    private func schedule() throws -> SportsSchedule {
        try JSONCoding.decoder().decode(SportsSchedule.self, from: Fixtures.data("sports.json"))
    }

    private func game(_ id: String, start: String, league: String = "nfl", sport: String = "football",
                      watch: [SportsWatchOption] = [], live: Bool = false) -> SportsGame {
        SportsGame(id: id, league: league, leagueName: league.uppercased(), sport: sport, startTime: start,
                   title: id, watch: watch, isLive: live)
    }

    private var eastern: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    // MARK: Decoding

    @Test func decodesLiveFixtureAndDropsBrokenRows() throws {
        let schedule = try schedule()
        #expect(schedule.games.count == 4)                   // the fifth row has no startTime/title
        #expect(schedule.leagues.first?.name == "NFL")
        let knicks = try #require(schedule.games.first { $0.id == "nba-401909296" })
        #expect(knicks.title == "Knicks at Pacers")
        #expect(knicks.watch.first?.streamingService == .prime)
        #expect(knicks.watch.first?.query == "Knicks Pacers")
        #expect(knicks.detailLine == "NBA · NBA Cup - Group Play · Prime Video")
        #expect(knicks.isStreamable)
        let uconn = try #require(schedule.games.first { $0.id == "cbb-401916316" })
        #expect(uconn.displayTitle == "Ohio State at #4 UConn")
        #expect(schedule.games.first?.isLive == true)
        #expect(schedule.games.contains { !$0.isStreamable })
    }

    @Test func parsesDatesWithAndWithoutFractionalSeconds() {
        #expect(SportsGame.parseDate("2026-11-14T00:00:00.000Z") == Date(timeIntervalSince1970: 1_794_614_400))
        #expect(SportsGame.parseDate("2026-11-14T00:00:00Z") == Date(timeIntervalSince1970: 1_794_614_400))
        #expect(SportsGame.parseDate("tomorrow") == nil)
    }

    @Test func soccerListsHomeSideFirst() {
        var match = game("m", start: "2026-11-14T15:00:00Z", league: "epl", sport: "soccer")
        match.home = SportsTeam(name: "Arsenal", shortName: "Arsenal", abbreviation: "ARS")
        match.away = SportsTeam(name: "Chelsea", shortName: "Chelsea", abbreviation: "CHE")
        #expect(match.displayTitle == "Arsenal vs Chelsea")
    }

    @Test func tennisListsFirstPlayerFirst() {
        var match = game("t", start: "2026-11-16T13:00:00Z", league: "tennis", sport: "tennis")
        match.home = SportsTeam(name: "Carlos Alcaraz", shortName: "C. Alcaraz", abbreviation: "")
        match.away = SportsTeam(name: "Frances Tiafoe", shortName: "F. Tiafoe", abbreviation: "")
        #expect(match.displayTitle == "C. Alcaraz vs F. Tiafoe")
    }

    // MARK: Grouping

    @Test func groupsByLocalDayWithLiveGamesUnderToday() {
        let peacock = [SportsWatchOption(service: "peacock", url: "https://www.peacocktv.com/sports")]
        let schedule = SportsSchedule(generatedAt: "", leagues: [], games: [
            game("late", start: "2026-11-14T01:20:00Z", watch: peacock),       // Fri 8:20 PM ET
            game("running", start: "2026-11-13T23:00:00Z", live: true),        // started 6 PM ET
            game("sunday", start: "2026-11-15T18:00:00Z"),
            game("saturday", start: "2026-11-14T17:00:00Z", watch: peacock),
        ])
        let now = SportsGame.parseDate("2026-11-14T00:00:00Z")!               // Fri 7 PM ET
        let days = schedule.days(filter: .all, league: nil, now: now, calendar: eastern, locale: Locale(identifier: "en_US"))
        #expect(days.map(\.title) == ["Today", "Tomorrow", "Sunday, Nov 15"])
        #expect(days[0].games.map(\.id) == ["running", "late"])
        #expect(days[1].games.map(\.id) == ["saturday"])

        let streamable = schedule.days(filter: .streamable, league: nil, now: now, calendar: eastern)
        #expect(streamable.flatMap(\.games).map(\.id) == ["late", "saturday"])
        #expect(schedule.games(filter: .all, league: "nba").isEmpty)
    }

    @Test func oldCopiesDropFinishedGamesAndNeverShowThemLive() {
        let schedule = SportsSchedule(generatedAt: "", leagues: [], games: [
            game("three-days-ago", start: "2026-11-19T02:30:00Z", live: true),   // cached as live
            game("tonight", start: "2026-11-22T00:30:00Z", live: true),
            game("later", start: "2026-11-22T03:00:00Z"),
        ])
        let now = SportsGame.parseDate("2026-11-22T02:51:00Z")!
        let stale = schedule.games[0]
        #expect(stale.hasEnded(at: now))
        #expect(!stale.isOnNow(at: now))
        #expect(schedule.games[1].isOnNow(at: now))
        #expect(!schedule.games[2].isOnNow(at: now))
        let days = schedule.days(filter: .all, league: nil, now: now, calendar: eastern, locale: Locale(identifier: "en_US"))
        #expect(days.flatMap(\.games).map(\.id) == ["tonight", "later"])
    }

    @Test func finishedGamesShowAsFinalAndHiddenOnesAreCounted() {
        let prime = [SportsWatchOption(service: "prime", url: "https://www.primevideo.com")]
        var over = game("over", start: "2026-12-04T00:30:00Z")
        over.isFinal = true
        let schedule = SportsSchedule(generatedAt: "", leagues: [], games: [
            over,
            game("live-elsewhere", start: "2026-12-04T03:00:00Z", live: true),
            game("tomorrow-prime", start: "2026-12-05T00:00:00Z", watch: prime),
        ])
        let now = SportsGame.parseDate("2026-12-04T05:13:00Z")!                 // Thu 9:13 PM PT
        var pacific = Calendar(identifier: .gregorian)
        pacific.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        #expect(!over.isOnNow(at: now))
        let days = schedule.days(filter: .all, league: nil, now: now, calendar: pacific, locale: Locale(identifier: "en_US"))
        #expect(days.first?.games.map(\.id) == ["over", "live-elsewhere"])
        #expect(schedule.otherChannelsToday(league: nil, now: now, calendar: pacific) == 2)
    }

    // MARK: Deep links

    @Test func peacockOpensItsSportsPage() throws {
        let option = SportsWatchOption(service: "peacock", url: "https://www.peacocktv.com/sports", query: "NFL")
        let plan = try #require(DeepLinkResolver.plan(for: option, in: game("g", start: "2026-11-16T01:20:00Z"), platform: .iOS))
        #expect(plan.candidates.first?.absoluteString == "https://www.peacocktv.com/sports")
        #expect(plan.label == "Watch on Peacock")
        #expect(plan.service == .peacock)
    }

    @Test func peacockOnAppleTVTriesItsTVScheme() throws {
        let option = SportsWatchOption(service: "peacock", url: "https://www.peacocktv.com/sports", query: "NBA")
        let plan = try #require(DeepLinkResolver.plan(for: option, in: game("g", start: "2026-11-16T01:20:00Z"), platform: .tvOS))
        #expect(plan.candidates.map(\.absoluteString).contains("peacock://"))
    }

    @Test func otherServicesSearchForTheQuery() throws {
        let option = SportsWatchOption(service: "prime", url: "https://www.primevideo.com/search/ref=atv_nb_sr?phrase=Knicks%20Pacers",
                                       query: "Knicks Pacers")
        let plan = try #require(DeepLinkResolver.plan(for: option, in: game("g", start: "2026-11-14T00:00:00Z"), platform: .macOS))
        #expect(plan.candidates.first?.absoluteString == "https://www.primevideo.com/search/ref=atv_nb_sr?phrase=Knicks%20Pacers")
        #expect(plan.label == "Watch on Prime Video")
    }

    // MARK: Store

    @MainActor @Test func storeKeepsLastScheduleWhenARefreshFails() async throws {
        let fixture = try schedule()
        let api = StubSportsAPI(results: [.success(fixture), .failure(.offline)])
        let defaults = TestEnv.defaults()
        let clock = ManualClock(now: Date(timeIntervalSince1970: 1_794_600_000))
        let store = SportsStore(settings: AppSettings(defaults: defaults), defaults: defaults, clock: clock,
                                apiFactory: { _ in api })
        #expect(store.isStale)
        await store.loadIfNeeded()
        #expect(store.phase == .loaded)
        #expect(store.schedule?.games.count == 4)
        #expect(!store.isStale)

        await store.loadIfNeeded()                                            // fresh: no request
        #expect(api.callCount == 1)

        clock.advance(by: SportsStore.staleAfter + 1)
        await store.loadIfNeeded()                                            // fails, keeps the old copy
        #expect(api.callCount == 2)
        #expect(store.phase == .loaded)
        #expect(store.schedule?.games.count == 4)
    }

    @MainActor @Test func storeRemembersFilterAndIgnoresLeaguesWithoutGames() async throws {
        let defaults = TestEnv.defaults()
        let api = StubSportsAPI(results: [.success(try schedule())])
        let clock = ManualClock(now: Date(timeIntervalSince1970: 1_794_600_000))   // the fixture's evening
        let store = SportsStore(settings: AppSettings(defaults: defaults), defaults: defaults, clock: clock,
                                apiFactory: { _ in api })
        #expect(store.filter == .streamable)                                  // On My Services is the default
        store.filter = .all
        store.league = "mlb"
        await store.load()
        #expect(store.effectiveLeague == nil)                                 // no MLB games in the fixture
        store.league = "nba"
        #expect(store.effectiveLeague == "nba")
        #expect(store.streamableCount == 1)

        let reopened = SportsStore(settings: AppSettings(defaults: defaults), defaults: defaults, apiFactory: { _ in api })
        #expect(reopened.filter == .all)
        #expect(reopened.league == "nba")
    }
}

/// Returns the queued results in order, repeating the last one.
final class StubSportsAPI: SportsAPIClient, @unchecked Sendable {
    private let lock = NSLock()
    private var results: [Result<SportsSchedule, APIError>]
    private var calls = 0

    init(results: [Result<SportsSchedule, APIError>]) {
        self.results = results
    }

    var callCount: Int { lock.withLock { calls } }

    func fetchSchedule() async throws(APIError) -> SportsSchedule {
        let result: Result<SportsSchedule, APIError> = lock.withLock {
            calls += 1
            return results.count > 1 ? results.removeFirst() : results[0]
        }
        return try result.get()
    }
}

extension SportsTests {
    // MARK: Home hero game

    @Test func heroGamePicksLiveThenSoonestOnMyServices() throws {
        let now = try #require(SportsGame.parseDate("2026-12-31T03:00:00Z"))
        let peacock = [SportsWatchOption(service: "peacock", url: "https://www.peacocktv.com")]
        func at(_ minutes: Double) -> String {
            now.addingTimeInterval(minutes * 60).formatted(Date.ISO8601FormatStyle())
        }
        let soon = game("soon", start: at(30), league: "nba", sport: "basketball", watch: peacock)
        let later = game("later", start: at(100), league: "nba", sport: "basketball", watch: peacock)
        let notMine = game("notMine", start: at(10), league: "nba", sport: "basketball")
        let started = game("started", start: at(-60), league: "nba", sport: "basketball", watch: peacock)
        var ended = game("ended", start: at(-20), league: "nba", sport: "basketball", watch: peacock)
        ended.isFinal = true
        let old = game("old", start: at(-200), league: "nba", sport: "basketball", watch: peacock)

        func pick(_ games: [SportsGame]) -> String? {
            SportsSchedule(generatedAt: "", leagues: [], games: games).heroGame(now: now)?.id
        }
        #expect(pick([later, notMine]) == nil)                  // too far off, or not on a service
        #expect(pick([later, soon, notMine]) == "soon")
        #expect(pick([soon, started]) == "started")            // on now beats starting soon
        #expect(pick([ended, old]) == nil)                     // over
    }
}
