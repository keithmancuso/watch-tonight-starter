import Foundation
import Observation

/// The News tab: loads `GET {apiBase}/news` (one new video each morning) and keeps the last good copy while
/// refreshing. `selectedDate` picks which day plays; it falls back to the newest.
@MainActor @Observable
public final class NewsStore {
    public enum Phase: Equatable, Sendable {
        case idle, loading, loaded
        case failed(String)
    }

    public private(set) var feed: NewsFeed?
    public private(set) var phase: Phase = .idle
    public private(set) var lastLoadedAt: Date?
    public var selectedDate: String?

    public static let staleAfter: TimeInterval = 30 * 60

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let clock: any Clock
    @ObservationIgnored private let apiFactory: @Sendable (URL) -> any NewsAPIClient
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    public init(
        settings: AppSettings,
        clock: any Clock = SystemClock(),
        apiFactory: @escaping @Sendable (URL) -> any NewsAPIClient = { NewsAPI(baseURL: $0) }
    ) {
        self.settings = settings
        self.clock = clock
        self.apiFactory = apiFactory
    }

    public var videos: [NewsVideo] { feed?.videos ?? [] }

    /// The day being shown: the selected one if it still exists, else the newest.
    public var current: NewsVideo? {
        videos.first { $0.date == selectedDate } ?? videos.first
    }

    public var isStale: Bool {
        guard let lastLoadedAt else { return true }
        return clock.now.timeIntervalSince(lastLoadedAt) > Self.staleAfter
    }

    public func loadIfNeeded() async {
        guard isStale else { return }
        await load()
    }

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
        if feed == nil { phase = .loading }
        do throws(APIError) {
            feed = try await apiFactory(settings.apiBaseURL).fetchNews()
            lastLoadedAt = clock.now
            phase = .loaded
        } catch {
            Log.network.error("News failed: \(String(describing: error), privacy: .public)")
            phase = feed == nil ? .failed(error.errorDescription ?? "Couldn't load the news.") : .loaded
        }
    }
}
