import Foundation
import Observation

/// Single source of truth for shows. Owns refresh policy (§5), optimistic mutations (§3.6), and the
/// snapshot cache. Views read `lists` and call the mutation methods; they never sort or filter.
@MainActor @Observable
public final class ShowStore {
    public private(set) var shows: [Show] = [] {
        didSet { rebuildIndex() }
    }
    /// `id → index` into `shows`, rebuilt on every write so `show(withID:)` is O(1) (views call it per render).
    @ObservationIgnored private var indexByID: [Show.ID: Int] = [:]
    public internal(set) var lists: ShowLists = .empty
    public internal(set) var serviceMeta: [ServiceMetaRecord] = []
    public internal(set) var phase: LoadPhase = .idle
    /// Only `.manual` drives visible spinners.
    public internal(set) var refreshing: RefreshReason?
    public internal(set) var isShowingCachedSnapshot = false
    /// Last successful `GET /shows`.
    public internal(set) var lastRefreshedAt: Date?
    /// No auto-clear timer (D10); cleared on the next success or `dismissError()`.
    public internal(set) var lastError: StoreError?
    public internal(set) var lastEvent: StoreEvent?
    public internal(set) var pendingMutations: [Show.ID: Int] = [:]
    /// Patches waiting for connectivity (coalesced per `{id, field}`).
    public internal(set) var pendingPatches: [ShowPatch] = []

    public var newestActivity: Date? { lists.newestActivity }
    /// Scrape data older than 6 h.
    public var isDataStale: Bool { RelativeDate.isOlder(newestActivity, than: 6 * 3600, now: clock.now) }
    /// Newest `lastScraped` within 7 days of `newestActivity` (D5).
    public var serviceMetaIsUsable: Bool {
        guard let newestActivity, let newestMeta = serviceMeta.compactMap(\.lastScrapedDate).max() else { return false }
        return newestMeta >= newestActivity.addingTimeInterval(-7 * 86_400)
    }
    public var isOnline: Bool { network.isOnline }
    public var isPolling: Bool { pollTask.map { !$0.isCancelled } ?? false }
    public var activeSceneCount: Int { activeScenes.count }

    public var selectedWatcher: Watcher {
        get { settings.selectedWatcher }
        set {
            guard settings.selectedWatcher != newValue else { return }
            settings.selectedWatcher = newValue
            recomputeLists()
        }
    }

    // MARK: - Dependencies & internal state

    /// Rebuilt from `apiFactory` whenever `settings.apiBaseURL` changes (F1).
    @ObservationIgnored var api: any WatchTonightAPIClient
    @ObservationIgnored let apiFactory: @Sendable (URL) -> any WatchTonightAPIClient
    @ObservationIgnored let cache: SnapshotCache
    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored let network: NetworkMonitor
    @ObservationIgnored let clock: any Clock

    @ObservationIgnored var activeScenes: Set<String> = []
    @ObservationIgnored var pollTask: Task<Void, Never>?
    @ObservationIgnored var refreshTask: Task<Void, Never>?
    @ObservationIgnored var refreshRunID = 0
    @ObservationIgnored var refreshAgain = false
    @ObservationIgnored var refreshInFlight = false
    @ObservationIgnored var mutationGeneration = 0
    @ObservationIgnored var metaDisabledThisSession = false
    /// One expectation per `{id, field}` (a later same-field patch supersedes the earlier one).
    @ObservationIgnored var expectedAfterReconcile: [Show.ID: [ShowPatch.Field: ShowPatch]] = [:]
    @ObservationIgnored var offlineQueue: [QueuedPatch] = []
    @ObservationIgnored var lastKnownOnline = true
    @ObservationIgnored var isStarted = false
    @ObservationIgnored var currentBaseURL = ""
    @ObservationIgnored var observedWatcher: Watcher
    @ObservationIgnored var observedInterval: Duration?

    struct QueuedPatch: Sendable {
        let showID: Show.ID
        var patch: ShowPatch
        let previous: Show
        var optimistic: Show
        var summary: String
    }

    /// `apiFactory` builds the client for a base URL; the store calls it at init and again whenever the
    /// base URL changes so a new endpoint actually reaches the network layer.
    public init(
        cache: SnapshotCache,
        settings: AppSettings,
        network: NetworkMonitor,
        clock: any Clock = SystemClock(),
        apiFactory: @escaping @Sendable (URL) -> any WatchTonightAPIClient = { WatchTonightAPI(baseURL: $0) }
    ) {
        self.apiFactory = apiFactory
        api = apiFactory(settings.apiBaseURL)
        self.cache = cache
        self.settings = settings
        self.network = network
        self.clock = clock
        observedWatcher = settings.selectedWatcher
        observedInterval = settings.refreshInterval
        lastKnownOnline = network.isOnline
        currentBaseURL = settings.apiBaseURL.absoluteString
        lists = ShowLists(shows: [], watcher: settings.selectedWatcher)
    }

    /// Fixed client regardless of base URL (tests, previews).
    public convenience init(
        api: any WatchTonightAPIClient,
        cache: SnapshotCache,
        settings: AppSettings,
        network: NetworkMonitor,
        clock: any Clock = SystemClock()
    ) {
        self.init(cache: cache, settings: settings, network: network, clock: clock, apiFactory: { _ in api })
    }

    // MARK: - Lifecycle

    /// Loads the snapshot (instant render), then `refresh(.launch)`. Idempotent: the first caller does the
    /// work; later callers (a second window's `.task`) return immediately — per-window activity goes through
    /// `sceneDidBecomeActive`.
    public func start() async {
        guard !isStarted else { return }
        isStarted = true
        network.start()
        lastKnownOnline = network.isOnline
        observeNetwork()
        observeSettings()
        currentBaseURL = settings.apiBaseURL.absoluteString
        phase = .loadingInitial
        if let snapshot = await cache.load(baseURL: currentBaseURL) {
            setShows(snapshot.shows)
            serviceMeta = snapshot.serviceMeta
            isShowingCachedSnapshot = true
            phase = .loaded
            Log.store.info("Rendered snapshot with \(snapshot.shows.count) shows from \(snapshot.savedAt, privacy: .public)")
        }
        await refresh(.launch)
    }

    /// D13: reference-counted scene activity. First active scene refreshes (if ≥ 15 s stale) and starts polling.
    public func sceneDidBecomeActive(id: String) {
        let wasEmpty = activeScenes.isEmpty
        activeScenes.insert(id)
        guard wasEmpty else { return }
        let stale = lastRefreshedAt.map { clock.now.timeIntervalSince($0) > 15 } ?? true
        if phase != .idle, stale, refreshTask == nil {
            Task { await refresh(.sceneActive) }
        }
        startPollingIfNeeded()
    }

    public func sceneDidResignActive(id: String) {
        activeScenes.remove(id)
        if activeScenes.isEmpty { stopPolling() }
    }

    /// Base URL changed → rebuild the API client, clear everything, drop the snapshot, refetch. Also restarts polling.
    public func settingsDidChange() {
        let newBase = settings.apiBaseURL.absoluteString
        if newBase != currentBaseURL {
            currentBaseURL = newBase
            api = apiFactory(settings.apiBaseURL)
            refreshTask?.cancel()
            refreshTask = nil
            refreshing = nil
            setShows([])
            serviceMeta = []
            pendingMutations = [:]
            offlineQueue = []
            pendingPatches = []
            expectedAfterReconcile = [:]
            metaDisabledThisSession = false
            isShowingCachedSnapshot = false
            lastRefreshedAt = nil
            lastError = nil
            phase = .loadingInitial
            Task {
                await cache.clear()
                await refresh(.settingsChanged)
            }
        }
        restartPollingIfNeeded()
    }

    public func dismissError() { lastError = nil }

    public func show(withID id: Show.ID) -> Show? {
        guard let index = indexByID[id], index < shows.count, shows[index].id == id else {
            return shows.first { $0.id == id }
        }
        return shows[index]
    }

    private func rebuildIndex() {
        var index: [Show.ID: Int] = [:]
        index.reserveCapacity(shows.count)
        for (offset, show) in shows.enumerated() where index[show.id] == nil { index[show.id] = offset }
        indexByID = index
    }

    // MARK: - Internal helpers

    func setShows(_ newShows: [Show]) {
        shows = newShows
        recomputeLists()
    }

    func recomputeLists() {
        lists = ShowLists(shows: shows, watcher: settings.selectedWatcher)
    }

    func emit(_ kind: StoreEvent.Kind) {
        lastEvent = StoreEvent(kind: kind, date: clock.now)
    }

    /// Re-armed observation of `AppSettings` so lists/polling follow changes made anywhere (Settings screen, pickers).
    func observeSettings() {
        withObservationTracking {
            _ = settings.selectedWatcher
            _ = settings.refreshInterval
            _ = settings.apiBaseURL
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                observeSettings()                       // re-arm first so no edge is lost while we react
                if settings.selectedWatcher != observedWatcher {
                    observedWatcher = settings.selectedWatcher
                    recomputeLists()
                }
                if settings.refreshInterval != observedInterval {
                    observedInterval = settings.refreshInterval
                    restartPollingIfNeeded()
                }
                if settings.apiBaseURL.absoluteString != currentBaseURL {
                    settingsDidChange()
                }
            }
        }
    }
}
