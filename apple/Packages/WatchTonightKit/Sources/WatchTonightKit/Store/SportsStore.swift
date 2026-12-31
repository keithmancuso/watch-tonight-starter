import Foundation
import Observation

/// The Sports tab's schedule: loads `GET {webAppURL}/api/sports`, keeps the last good copy while refreshing,
/// and remembers the filter and league choices. Separate from `ShowStore` because it reads the web app
/// (Vercel), not Convex, and has nothing to cache or mutate.
@MainActor @Observable
public final class SportsStore {
    public enum Phase: Equatable, Sendable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    public private(set) var schedule: SportsSchedule?
    public private(set) var phase: Phase = .idle
    public private(set) var lastLoadedAt: Date?

    public var filter: SportsFilter {
        didSet { defaults.set(filter.rawValue, forKey: Key.filter) }
    }
    /// nil = every league.
    public var league: String? {
        didSet { defaults.set(league ?? "", forKey: Key.league) }
    }

    /// Schedules are cached server-side for 15 minutes, so reloading sooner than this is pointless.
    public static let staleAfter: TimeInterval = 10 * 60

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let clock: any Clock
    @ObservationIgnored private let apiFactory: @Sendable (URL) -> any SportsAPIClient
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    public init(
        settings: AppSettings,
        defaults: UserDefaults = .standard,
        clock: any Clock = SystemClock(),
        apiFactory: @escaping @Sendable (URL) -> any SportsAPIClient = { SportsAPI(webAppURL: $0) }
    ) {
        self.settings = settings
        self.defaults = defaults
        self.clock = clock
        self.apiFactory = apiFactory
        filter = defaults.string(forKey: Key.filter).flatMap(SportsFilter.init(rawValue:)) ?? .streamable
        let storedLeague = defaults.string(forKey: Key.league) ?? ""
        league = storedLeague.isEmpty ? nil : storedLeague
    }

    /// Days to show for the current filter and league. A remembered league with no games this week falls
    /// back to every league rather than an empty screen.
    public func days(now: Date) -> [SportsDay] {
        schedule?.days(filter: filter, league: effectiveLeague, now: now) ?? []
    }

    public var effectiveLeague: String? {
        guard let league, schedule?.activeLeagues.contains(where: { $0.id == league }) == true else { return nil }
        return league
    }

    public var streamableCount: Int {
        schedule?.games(filter: .streamable, league: effectiveLeague, now: clock.now).count ?? 0
    }

    /// Today's games hidden by "On My Services" (0 when showing all games).
    public var otherChannelsToday: Int {
        guard filter == .streamable else { return 0 }
        return schedule?.otherChannelsToday(league: effectiveLeague, now: clock.now) ?? 0
    }

    public var isStale: Bool {
        guard let lastLoadedAt else { return true }
        return clock.now.timeIntervalSince(lastLoadedAt) > Self.staleAfter
    }

    /// Loads when nothing is loaded yet or the copy is older than `staleAfter`.
    public func loadIfNeeded() async {
        guard isStale else { return }
        await load()
    }

    /// Refreshes whenever the copy goes stale for as long as the calling view is on screen (its `.task`).
    /// A one-off `loadIfNeeded` on appear wasn't enough: tvOS keeps a tab's view alive for days, so the Apple TV
    /// kept showing a schedule from three days earlier (2026-11-22).
    public func keepFresh(every interval: Duration = .seconds(60)) async {
        while !Task.isCancelled {
            await loadIfNeeded()
            try? await Task.sleep(for: interval)
        }
    }

    /// Always fetches (pull-to-refresh). Concurrent calls share one request.
    public func load() async {
        if let loadTask {
            await loadTask.value
            return
        }
        let task = Task { await performLoad() }
        loadTask = task
        await task.value
        loadTask = nil
    }

    private func performLoad() async {
        let base = settings.webAppURL ?? AppSettings.defaultWebAppURL
        if schedule == nil { phase = .loading }
        do throws(APIError) {
            let fetched = try await apiFactory(base).fetchSchedule()
            schedule = fetched
            lastLoadedAt = clock.now
            phase = .loaded
        } catch {
            Log.network.error("Sports schedule failed: \(String(describing: error), privacy: .public)")
            // Keep showing the last schedule; only an empty screen turns into an error.
            phase = schedule == nil ? .failed(error.errorDescription ?? "Couldn't load the schedule.") : .loaded
        }
    }

    enum Key {
        static let filter = "sportsFilter.v2"   // v2: On My Services became the default on 2026-11-14
        static let league = "sportsLeague"
    }
}
