import Foundation
import Observation

/// Which News tab channels are live on YouTube right now. Each `/live` page is ~1.3 MB, so lookups run one after
/// another and are cached for ten minutes; a failed lookup keeps the last answer.
@MainActor @Observable
public final class LiveNewsStore {
    public private(set) var states: [String: LiveStreamState] = [:]

    public static let ttl: TimeInterval = 10 * 60

    @ObservationIgnored private let clock: any Clock
    @ObservationIgnored private let fetch: @Sendable (URL) async throws -> String
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    public init(
        clock: any Clock = SystemClock(),
        fetch: @escaping @Sendable (URL) async throws -> String = LiveNewsStore.download
    ) {
        self.clock = clock
        self.fetch = fetch
    }

    public func state(for channel: LiveNewsChannel) -> LiveStreamState? { states[channel.id] }

    /// Looks up every YouTube channel whose answer is older than the TTL.
    public func refreshAll() async {
        if let refreshTask {
            await refreshTask.value
            return
        }
        let task = Task {
            for channel in LiveNewsChannel.all where channel.youtubeHandle != nil {
                _ = await resolve(channel, force: false)
            }
        }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    /// The channel's current stream (nil = lookup failed and nothing is known).
    @discardableResult
    public func resolve(_ channel: LiveNewsChannel, force: Bool) async -> LiveStreamState? {
        guard let url = channel.liveLookupURL else { return nil }
        let old = states[channel.id]
        if !force, let old, clock.now.timeIntervalSince(old.checkedAt) < Self.ttl { return old }
        do {
            let html = try await fetch(url)
            let parsed = LiveStreamPage.parse(html)
            let state = LiveStreamState(videoID: parsed?.videoID, title: parsed?.title ?? "", checkedAt: clock.now)
            states[channel.id] = state
            return state
        } catch {
            Log.network.error("Live lookup \(channel.id, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            return old
        }
    }

    nonisolated static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    public nonisolated static func download(_ url: URL) async throws -> String {
        var request = URLRequest(url: url)
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        // A phone or CFNetwork user agent gets redirected to m.youtube.com, whose page has a different shape; the
        // desktop page is the one the parser reads (checked 2026-12-29).
        request.setValue(desktopUserAgent, forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        return String(decoding: data, as: UTF8.self)
    }
}
