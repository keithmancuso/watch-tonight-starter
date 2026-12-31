import Foundation
import Testing
@testable import WatchTonightKit

@Suite("ShowStore refresh")
@MainActor
struct StoreRefreshTests {
    @Test func launchLoadsShowsAndMeta() async throws {
        let shows = try Fixtures.liveShows()
        let h = StoreHarness(api: MockAPI(shows: shows, meta: try Fixtures.liveMeta()))
        await h.store.start()
        #expect(h.store.phase == .loaded)
        #expect(h.store.shows.count == shows.count)
        #expect(h.store.serviceMeta.count == 8)
        #expect(h.store.lastRefreshedAt == h.clock.now)
        #expect(h.store.refreshing == nil)
        #expect(h.store.lastEvent?.kind == .refreshed)
        #expect(!h.store.isShowingCachedSnapshot)
        #expect(h.store.lists.watching.first?.title == "Schitt's Creek")
    }

    @Test func serviceMeta404StillSucceedsAndStopsPollingMeta() async throws {
        let api = MockAPI(shows: try Fixtures.liveShows())
        await api.set(metaError: .notFound)
        let h = StoreHarness(api: api)
        await h.store.start()
        #expect(h.store.phase == .loaded)
        #expect(h.store.serviceMeta.isEmpty)
        #expect(!h.store.serviceMetaIsUsable)
        await h.store.refresh(.manual)
        #expect(await api.metaFetchCount == 1)     // 404 → no further meta requests this session
        #expect(await api.fetchCount == 2)
    }

    @Test func serviceMetaUsableOnlyWhenNearNewestActivity() async throws {
        let recent = Show.make("r", created: 1_000, lastProgressAt: 1_790_000_000_000)   // 2026-09-21 UTC
        let staleMeta = try Fixtures.liveMeta()                                        // newest 2026-03-30
        let h = StoreHarness(api: MockAPI(shows: [recent], meta: staleMeta))
        await h.store.start()
        #expect(!h.store.serviceMetaIsUsable)
        let fresh = ServiceMetaRecord(id: "m", creationTime: 0, service: "netflix", lastScraped: "2026-09-20T00:00:00.000Z", status: "success")
        await h.api.set(meta: [fresh])
        await h.store.refresh(.manual)
        #expect(h.store.serviceMetaIsUsable)
    }

    @Test func staleDataFlag() async throws {
        let activity = Date(timeIntervalSince1970: 1_790_000_000)
        let clock = ManualClock(now: activity.addingTimeInterval(3_600))
        let h = StoreHarness(api: MockAPI(shows: [Show.make("r", lastProgressAt: activity.timeIntervalSince1970 * 1000)]), clock: clock)
        await h.store.start()
        #expect(h.store.newestActivity == activity)
        #expect(!h.store.isDataStale)
        clock.advance(by: 6 * 3_600)
        #expect(h.store.isDataStale)
    }

    @Test func snapshotRendersBeforeNetwork() async throws {
        let shows = try Fixtures.liveShows()
        let dir = TestEnv.tempDirectory()
        let seed = SnapshotCache(directory: dir)
        let settings = AppSettings(defaults: TestEnv.defaults())
        await seed.save(.init(shows: shows, serviceMeta: [], savedAt: .now, baseURL: settings.apiBaseURL.absoluteString))

        let api = MockAPI(shows: Array(shows.prefix(3)))
        await api.hold(fetches: true)
        let h = StoreHarness(api: api, cacheDirectory: dir)
        let startTask = Task { await h.store.start() }
        #expect(await waitUntil { h.store.isShowingCachedSnapshot })
        #expect(h.store.shows.count == shows.count)
        #expect(h.store.phase == .loaded)
        await api.hold(fetches: false)
        await startTask.value
        #expect(!h.store.isShowingCachedSnapshot)
        #expect(h.store.shows.count == 3)
        let baseURL = h.settings.apiBaseURL.absoluteString
        #expect(await waitUntilAsync { await h.cache.load(baseURL: baseURL)?.shows.count == 3 })   // snapshot rewritten with server rows
    }

    @Test func refreshFailureWithoutCacheIsFailedInitial() async throws {
        let api = MockAPI(shows: [])
        await api.set(showsError: .httpStatus(500, message: nil))
        let h = StoreHarness(api: api)
        await h.store.start()
        #expect(h.store.phase == .failedInitial(.httpStatus(500, message: nil)))
        #expect(h.store.lastError?.kind == .refresh)
        #expect(h.store.lastError?.retry == .refresh)
        guard case .refreshFailed? = h.store.lastEvent?.kind else { Issue.record("expected refreshFailed"); return }
        await api.set(showsError: nil)
        await api.set(shows: [Show.make("a")])
        await h.store.retry(.refresh)
        #expect(h.store.phase == .loaded && h.store.lastError == nil && h.store.shows.count == 1)
    }

    @Test func twoScenesOneResignsPollContinues() async throws {
        let h = StoreHarness(api: MockAPI(shows: [Show.make("a")]))
        await h.store.start()
        h.store.sceneDidBecomeActive(id: "window-1")
        h.store.sceneDidBecomeActive(id: "window-2")
        #expect(h.store.isPolling && h.store.activeSceneCount == 2)
        h.store.sceneDidResignActive(id: "window-1")
        #expect(h.store.isPolling)
        h.store.sceneDidResignActive(id: "window-2")
        #expect(!h.store.isPolling && h.store.activeSceneCount == 0)
    }

    @Test func pollTimerRefreshesViaClock() async throws {
        let h = StoreHarness(api: MockAPI(shows: [Show.make("a")]))
        await h.store.start()
        h.store.sceneDidBecomeActive(id: "w")
        #expect(await waitUntil { h.clock.sleeperCount == 1 })
        h.clock.advance(by: 60)
        #expect(await waitUntil { h.store.lastRefreshedAt == h.clock.now })
        #expect(await h.api.fetchCount == 2)
        h.store.sceneDidResignActive(id: "w")
        #expect(await waitUntil { h.clock.sleeperCount == 0 })
    }

    @Test func sceneActiveRefreshesOnlyWhenStale() async throws {
        let h = StoreHarness(api: MockAPI(shows: [Show.make("a")]))
        await h.store.start()
        h.store.sceneDidBecomeActive(id: "w")          // just refreshed → no extra fetch
        try await Task.sleep(for: .milliseconds(30))
        #expect(await h.api.fetchCount == 1)
        h.store.sceneDidResignActive(id: "w")
        h.clock.advance(by: 20)
        h.store.sceneDidBecomeActive(id: "w")
        #expect(await waitUntil { h.store.lastRefreshedAt == h.clock.now })
        #expect(await h.api.fetchCount == 2)
        h.store.sceneDidResignActive(id: "w")
    }

    @Test func watcherChangeRecomputesLists() async throws {
        let h = StoreHarness(api: MockAPI(shows: try Fixtures.liveShows()))
        await h.store.start()
        let togetherUpNext = h.store.lists.upNext.map(\.id)
        h.store.selectedWatcher = .alex
        #expect(h.store.lists.watcher == .alex)
        #expect(h.store.lists.upNext.map(\.id) != togetherUpNext)
        #expect(h.store.lists.upNext.allSatisfy { $0.effectiveWatcher == .alex })
        #expect(h.settings.selectedWatcher == .alex)
        h.settings.selectedWatcher = .riley              // changed from Settings screen → store follows
        #expect(await waitUntil { h.store.lists.watcher == .riley })
    }

    @Test func settingsChangedWithNewBaseURLClearsAndRefetches() async throws {
        let h = StoreHarness(api: MockAPI(shows: [Show.make("a")]))
        await h.store.start()
        await h.api.set(shows: [Show.make("b"), Show.make("c")])
        h.settings.setAPIBaseURL(from: "https://other.convex.site")
        h.store.settingsDidChange()
        #expect(h.store.phase == .loadingInitial)
        #expect(await waitUntil { h.store.shows.count == 2 })
        #expect(await h.cache.load(baseURL: "https://other.convex.site")?.shows.count == 2)
        #expect(await h.cache.load(baseURL: AppSettings.defaultAPIBaseURL.absoluteString) == nil)
    }

    /// F1: a new base URL reaches the network layer (client rebuilt via `apiFactory`) and is picked up by observation.
    @Test func baseURLChangeRebuildsAPIClientViaObservation() async throws {
        let first = MockAPI(shows: [Show.make("a")])
        let second = MockAPI(shows: [Show.make("b"), Show.make("c")])
        let settings = AppSettings(defaults: TestEnv.defaults())
        let store = ShowStore(
            cache: SnapshotCache(directory: TestEnv.tempDirectory()), settings: settings,
            network: NetworkMonitor(simulatedOnline: true), clock: ManualClock(),
            apiFactory: { url in url.host() == "other.convex.site" ? second : first }
        )
        await store.start()
        #expect(store.shows.map(\.id) == ["a"])
        settings.setAPIBaseURL(from: "https://other.convex.site")      // no explicit settingsDidChange()
        #expect(await waitUntil { store.shows.map(\.id) == ["b", "c"] })
        #expect(await first.fetchCount == 1)
        #expect(await second.fetchCount == 1)
    }

    /// F13: a second window's `.task { await store.start() }` is a no-op.
    @Test func startIsIdempotent() async throws {
        let h = StoreHarness(api: MockAPI(shows: [Show.make("a")]))
        await h.store.start()
        h.clock.advance(by: 60)
        await h.store.start()
        #expect(await h.api.fetchCount == 1)
        #expect(h.store.phase == .loaded && h.store.refreshing == nil)
    }

    @Test func coalescedRefreshRunsOnce() async throws {
        let api = MockAPI(shows: [Show.make("a")])
        let h = StoreHarness(api: api)
        await h.store.start()
        await api.hold(fetches: true)
        let first = Task { await h.store.refresh(.timer) }
        let second = Task { await h.store.refresh(.manual) }
        #expect(await waitUntil { h.store.refreshing == .manual })
        await api.hold(fetches: false)
        await first.value
        await second.value
        #expect(await api.fetchCount == 2)      // launch + ONE coalesced run (second call arrived before the fetch started)
        #expect(h.store.refreshing == nil)
    }
}
