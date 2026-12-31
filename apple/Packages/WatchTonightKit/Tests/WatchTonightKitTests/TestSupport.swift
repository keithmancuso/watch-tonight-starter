import Foundation
import Testing
@testable import WatchTonightKit

enum Fixtures {
    static func data(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    static func liveShows() throws -> [Show] {
        try LenientArray.decode(Show.self, from: data("shows-live-sample.json"))
    }

    static func liveMeta() throws -> [ServiceMetaRecord] {
        try LenientArray.decode(ServiceMetaRecord.self, from: data("service-meta-live.json"))
    }
}

extension Show {
    /// Compact factory for sorting/store tests. `created` is ms since epoch.
    static func make(
        _ id: String,
        title: String? = nil,
        service: String = "netflix",
        status: ShowStatus? = nil,
        watcher: Watcher? = nil,
        created: Double = 1_000,
        lastProgressAt: Double? = nil,
        statusChangedAt: Double? = nil,
        starred: Bool = false,
        starredAt: Double? = nil,
        airDate: String? = nil,
        code: String? = nil,
        progress: String = "S1 E1"
    ) -> Show {
        Show(
            id: id, creationTime: created, title: title ?? id.capitalized, service: service,
            thumbnailUrl: "", progress: progress, hasNewEpisodes: false,
            statusRaw: status.flatMap { $0 == .watching ? nil : $0.rawValue },
            watcherRaw: watcher.flatMap { $0 == .together ? nil : $0.rawValue },
            statusChangedAt: statusChangedAt, lastProgressAt: lastProgressAt,
            nextEpisodeAirDate: airDate, nextEpisodeCode: code,
            isStarred: starred ? true : nil, starredAt: starred ? (starredAt ?? created) : nil
        )
    }
}

/// Fake backend. Holds fetches/patches on demand so tests can interleave work deterministically.
actor MockAPI: WatchTonightAPIClient {
    var shows: [Show]
    var meta: [ServiceMetaRecord]
    var showsError: APIError?
    var metaError: APIError?
    var patchError: APIError?
    var applyPatches = true
    private(set) var fetchCount = 0
    private(set) var metaFetchCount = 0
    private(set) var patchCalls: [[ShowPatch]] = []

    private var holdFetches = false
    /// When true a held fetch returns the rows as they were when the request ARRIVED (a real server
    /// serialises its response before the network delay), not as they are when it is released.
    private var snapshotFetchesAtCall = false
    private var fetchWaiters: [CheckedContinuation<Void, Never>] = []
    private var holdPatches = false
    private var patchWaiters: [CheckedContinuation<Void, Never>] = []

    init(shows: [Show], meta: [ServiceMetaRecord] = []) {
        self.shows = shows
        self.meta = meta
    }

    func set(shows: [Show]) { self.shows = shows }
    func set(meta: [ServiceMetaRecord]) { self.meta = meta }
    func set(deleteError: APIError?) { self.deleteError = deleteError }
    func set(showsError: APIError?) { self.showsError = showsError }
    func set(metaError: APIError?) { self.metaError = metaError }
    func set(patchError: APIError?) { self.patchError = patchError }
    func set(applyPatches: Bool) { self.applyPatches = applyPatches }

    func hold(fetches: Bool, snapshotAtCall: Bool = false) {
        holdFetches = fetches
        snapshotFetchesAtCall = fetches && snapshotAtCall
        if !fetches { releaseFetches() }
    }
    func hold(patches: Bool) { holdPatches = patches; if !patches { releasePatches() } }
    var heldFetchCount: Int { fetchWaiters.count }
    var heldPatchCount: Int { patchWaiters.count }

    func releaseFetches() {
        let waiters = fetchWaiters
        fetchWaiters = []
        waiters.forEach { $0.resume() }
    }

    func releasePatches() {
        let waiters = patchWaiters
        patchWaiters = []
        waiters.forEach { $0.resume() }
    }

    func fetchShows() async throws(APIError) -> [Show] {
        fetchCount += 1
        let atCall = shows
        let useSnapshot = holdFetches && snapshotFetchesAtCall
        if holdFetches { await withCheckedContinuation { fetchWaiters.append($0) } }
        if let showsError { throw showsError }
        return useSnapshot ? atCall : shows
    }

    func fetchServiceMeta() async throws(APIError) -> [ServiceMetaRecord] {
        metaFetchCount += 1
        if let metaError { throw metaError }
        return meta
    }

    private(set) var deleteCalls: [Show] = []
    var deleteError: APIError?

    func deleteShow(_ show: Show) async throws(APIError) {
        deleteCalls.append(show)
        if let deleteError { throw deleteError }
        shows.removeAll { $0.title == show.title && $0.service == show.service }
    }

    func patchShows(_ patches: [ShowPatch]) async throws(APIError) {
        patchCalls.append(patches)
        if holdPatches { await withCheckedContinuation { patchWaiters.append($0) } }
        if let patchError { throw patchError }
        guard applyPatches else { return }
        let now = Date().timeIntervalSince1970 * 1000
        for patch in patches {
            shows = shows.map { row in
                guard row.title == patch.title, row.service == patch.service else { return row }
                var updated = row
                if let status = patch.status { updated = updated.withStatus(status, now: Date(timeIntervalSince1970: now / 1000)) }
                if let watcher = patch.watcher { updated = updated.withWatcher(watcher) }
                if let starred = patch.isStarred { updated = updated.withStarred(starred, now: Date(timeIntervalSince1970: now / 1000)) }
                return updated
            }
        }
    }
}

enum TestEnv {
    static func tempDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "wt-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func defaults() -> UserDefaults {
        let name = "wt-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }
}

/// Polls `condition` (yielding between checks) for up to `timeout`.
@MainActor
func waitUntil(timeout: Duration = .seconds(3), _ condition: @MainActor () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while clock.now < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return condition()
}

/// Async variant for conditions that read actor state.
@MainActor
func waitUntilAsync(timeout: Duration = .seconds(3), _ condition: @MainActor () async -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + timeout
    while clock.now < deadline {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return await condition()
}

@MainActor
struct StoreHarness {
    let api: MockAPI
    let settings: AppSettings
    let network: NetworkMonitor
    let cache: SnapshotCache
    let clock: ManualClock
    let store: ShowStore

    init(api: MockAPI, online: Bool = true, clock: ManualClock = ManualClock(), cacheDirectory: URL = TestEnv.tempDirectory()) {
        self.api = api
        settings = AppSettings(defaults: TestEnv.defaults())
        network = NetworkMonitor(simulatedOnline: online)
        cache = SnapshotCache(directory: cacheDirectory)
        self.clock = clock
        store = ShowStore(api: api, cache: cache, settings: settings, network: network, clock: clock)
    }
}
