import Foundation
import Observation

/// The "New on YouTube" tray on Watching: loads `GET {apiBase}/youtube`, keeping the last good copy while refreshing.
/// Failures are quiet (the tray just hides): it is an extra, not the point of the screen.
@MainActor @Observable
public final class YouTubeStore {
    public private(set) var feed: YouTubeFeed?
    public private(set) var lastLoadedAt: Date?

    public static let staleAfter: TimeInterval = 10 * 60

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let clock: any Clock
    @ObservationIgnored private let apiFactory: @Sendable (URL) -> any YouTubeAPIClient
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    public init(
        settings: AppSettings,
        clock: any Clock = SystemClock(),
        apiFactory: @escaping @Sendable (URL) -> any YouTubeAPIClient = { YouTubeAPI(baseURL: $0) }
    ) {
        self.settings = settings
        self.clock = clock
        self.apiFactory = apiFactory
    }

    public var videos: [YouTubeVideo] { feed?.visibleVideos ?? [] }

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
        do throws(APIError) {
            feed = try await apiFactory(settings.apiBaseURL).fetchYouTube()
            lastLoadedAt = clock.now
        } catch {
            Log.network.error("YouTube failed: \(String(describing: error), privacy: .public)")
        }
    }
}
