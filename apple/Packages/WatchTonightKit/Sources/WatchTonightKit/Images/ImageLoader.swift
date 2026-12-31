import Foundation

public enum ImageLoadError: Error, Equatable, Sendable {
    /// A load for this key failed less than `ImageLoader.retryInterval` ago; no request was made.
    case recentlyFailed
    case httpStatus(Int)
    case transport(String)
}

/// Artwork pipeline: memory cache → in-flight dedupe → `URLCache`-backed network → ImageIO downsample.
public actor ImageLoader {
    public static let shared = ImageLoader()

    /// Failed keys are not retried before this interval elapses (UI-SPEC §11 "retry after 60 s").
    public static let retryInterval: TimeInterval = 60

    /// One shared producer per key plus the waiters currently awaiting it. The producer is cancelled when
    /// the last waiter cancels, so SwiftUI `.task(id:)` cancellation reaches the download/decode.
    private struct InFlight {
        let task: Task<LoadedImage, any Error>
        var waiters: Set<UUID>
    }

    public nonisolated let memory: ImageMemoryCache
    private let session: URLSession
    private var inFlight: [String: InFlight] = [:]
    private var failedAt: [String: Date] = [:]
    private(set) var networkRequestCount = 0

    public init(session: URLSession = .watchTonightImages, memoryLimitBytes: Int = 96 << 20) {
        self.session = session
        memory = ImageMemoryCache(limitBytes: memoryLimitBytes)
    }

    public static func key(for url: URL, maxPixelSize: Int?) -> String {
        "\(url.absoluteString)#\(maxPixelSize ?? 0)"
    }

    /// Returns the cached image or loads it. Concurrent callers for the same key share one request; the
    /// request is cancelled only when every caller has cancelled.
    public func image(for url: URL, maxPixelSize: Int?) async throws -> LoadedImage {
        let key = Self.key(for: url, maxPixelSize: maxPixelSize)
        if let hit = memory.cached(for: key) { return hit }
        try Task.checkCancellation()
        if let failure = failedAt[key] {
            if Date().timeIntervalSince(failure) < Self.retryInterval { throw ImageLoadError.recentlyFailed }
            failedAt[key] = nil
        }

        let token = UUID()
        let task = join(key: key, token: token) { try await self.load(url: url, maxPixelSize: maxPixelSize) }
        do {
            let image = try await withTaskCancellationHandler {
                try await task.value
            } onCancel: {
                Task { await self.release(key: key, token: token, cancelling: true) }
            }
            release(key: key, token: token, cancelling: false)
            memory.store(image, for: key)
            return image
        } catch is CancellationError {
            release(key: key, token: token, cancelling: false)
            throw CancellationError()
        } catch {
            release(key: key, token: token, cancelling: false)
            failedAt[key] = Date()
            Log.images.error("Artwork failed \(url.absoluteString, privacy: .public): \(String(describing: error), privacy: .public)")
            throw error
        }
    }

    /// Warms memory + disk caches; errors are swallowed.
    public func prefetch(_ urls: [URL], maxPixelSize: Int?) {
        for url in urls {
            let key = Self.key(for: url, maxPixelSize: maxPixelSize)
            guard memory.cached(for: key) == nil, inFlight[key] == nil, failedAt[key] == nil else { continue }
            Task { _ = try? await self.image(for: url, maxPixelSize: maxPixelSize) }
        }
    }

    public func clearMemoryCache() {
        memory.removeAll()
        failedAt = [:]
    }

    public func diskCacheSizeBytes() async -> Int {
        session.configuration.urlCache?.currentDiskUsage ?? 0
    }

    public func clearDiskCache() async {
        session.configuration.urlCache?.removeAllCachedResponses()
    }

    /// Keys with a live producer — diagnostics and tests only.
    var inFlightCount: Int { inFlight.count }

    /// Callers currently awaiting the producer for this key — diagnostics and tests only.
    func waiterCount(for url: URL, maxPixelSize: Int?) -> Int {
        inFlight[Self.key(for: url, maxPixelSize: maxPixelSize)]?.waiters.count ?? 0
    }

    // MARK: - Internals

    /// Registers `token` as a waiter on `key`, starting the producer if none is running.
    private func join(key: String, token: UUID, producer: @Sendable @escaping () async throws -> LoadedImage) -> Task<LoadedImage, any Error> {
        if var existing = inFlight[key] {
            existing.waiters.insert(token)
            inFlight[key] = existing
            return existing.task
        }
        let task = Task<LoadedImage, any Error> { try await producer() }
        inFlight[key] = InFlight(task: task, waiters: [token])
        return task
    }

    /// Removes a waiter. The last waiter drops the entry; if it left by cancelling, the producer is cancelled too.
    /// No-op when the token is already gone (a cancelled waiter also releases on resume).
    private func release(key: String, token: UUID, cancelling: Bool) {
        guard var entry = inFlight[key], entry.waiters.remove(token) != nil else { return }
        if entry.waiters.isEmpty {
            inFlight[key] = nil
            if cancelling { entry.task.cancel() }
        } else {
            inFlight[key] = entry
        }
    }

    private func load(url: URL, maxPixelSize: Int?) async throws -> LoadedImage {
        var request = URLRequest(url: url)
        ImageRequestHeaders.apply(to: &request)
        networkRequestCount += 1
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw ImageLoadError.transport(error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw ImageLoadError.httpStatus(http.statusCode)
        }
        try Task.checkCancellation()
        return try await ImageDecoder.decode(data, maxPixelSize: maxPixelSize)
    }
}
