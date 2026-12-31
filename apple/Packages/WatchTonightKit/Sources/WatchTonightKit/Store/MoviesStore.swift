import Foundation
import Observation

/// The Movies tab: loads `GET {apiBase}/movies` (prices are re-checked server-side every 6 hours), keeps the
/// last good copy while refreshing, and hides a movie right away on "Not for me".
@MainActor @Observable
public final class MoviesStore {
    public enum Phase: Equatable, Sendable {
        case idle, loading, loaded
        case failed(String)
    }

    public private(set) var list: MovieList?
    public private(set) var phase: Phase = .idle
    public private(set) var lastLoadedAt: Date?
    public private(set) var errorMessage: String?

    public static let staleAfter: TimeInterval = 30 * 60

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let clock: any Clock
    @ObservationIgnored private let apiFactory: @Sendable (URL) -> any MoviesAPIClient
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    public init(
        settings: AppSettings,
        clock: any Clock = SystemClock(),
        apiFactory: @escaping @Sendable (URL) -> any MoviesAPIClient = { MoviesAPI(baseURL: $0) }
    ) {
        self.settings = settings
        self.clock = clock
        self.apiFactory = apiFactory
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
        if list == nil { phase = .loading }
        do throws(APIError) {
            list = try await apiFactory(settings.apiBaseURL).fetchMovies()
            lastLoadedAt = clock.now
            phase = .loaded
        } catch {
            Log.network.error("Movies failed: \(String(describing: error), privacy: .public)")
            phase = list == nil ? .failed(error.errorDescription ?? "Couldn't load movies.") : .loaded
        }
    }

    public func clearError() { errorMessage = nil }

    /// "Not for me": hides the movie now and tells the server. Restores it and sets `errorMessage` on failure.
    @discardableResult
    public func dismiss(_ movie: Movie) async -> Bool {
        let before = list
        list = list?.removing(movie.jwId)
        errorMessage = nil
        do throws(APIError) {
            try await apiFactory(settings.apiBaseURL).dismiss(jwId: movie.jwId)
            return true
        } catch {
            list = before
            errorMessage = "Couldn't hide \(movie.title): \(error.errorDescription ?? "unknown error")"
            return false
        }
    }
}
