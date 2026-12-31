import CoreGraphics
import Foundation
import ImageIO
import Synchronization
import Testing
import UniformTypeIdentifiers
@testable import WatchTonightKit

/// In-process HTTP stub for the artwork session.
final class StubImageProtocol: URLProtocol, @unchecked Sendable {
    struct Response: Sendable {
        var status: Int
        var body: Data
        var delay: Duration = .zero
    }

    static let responses = Mutex<[String: Response]>([:])
    static let requests = Mutex<[URLRequest]>([])
    /// URLs whose load was stopped by URLSession before the stub delivered anything, i.e. the data task was
    /// cancelled mid-flight. (URLSession also calls `stopLoading` after a normal finish; those are not recorded.)
    static let stopped = Mutex<[URL]>([])

    private enum Lifecycle { case loading, delivered, stopped }
    private let lifecycle = Mutex(Lifecycle.loading)

    static func reset() {
        responses.withLock { $0 = [:] }
        requests.withLock { $0 = [] }
        stopped.withLock { $0 = [] }
    }

    static func requestCount(for url: URL) -> Int {
        requests.withLock { $0.count { $0.url == url } }
    }

    static func stoppedCount(for url: URL) -> Int {
        stopped.withLock { $0.count { $0 == url } }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let request = self.request
        Self.requests.withLock { $0.append(request) }
        guard let url = request.url, let response = Self.responses.withLock({ $0[url.absoluteString] }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.fileDoesNotExist))
            return
        }
        let client = self.client
        Task {
            if response.delay > .zero { try? await Task.sleep(for: response.delay) }
            let mayDeliver = lifecycle.withLock { state in
                guard state == .loading else { return false }
                state = .delivered
                return true
            }
            guard mayDeliver else { return }                                            // cancelled: never deliver
            let http = HTTPURLResponse(url: url, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: response.body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {
        let cancelledMidFlight = lifecycle.withLock { state in
            guard state == .loading else { return false }
            state = .stopped
            return true
        }
        if cancelledMidFlight, let url = request.url { Self.stopped.withLock { $0.append(url) } }
    }
}

enum TestImages {
    /// Solid PNG of the given pixel size.
    static func png(width: Int, height: Int) throws -> Data {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(red: 0.4, green: 0.2, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }
}

@Suite("ImageLoader", .serialized)
struct ImageLoaderTests {
    private func makeLoader() -> ImageLoader {
        StubImageProtocol.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubImageProtocol.self]
        config.urlCache = nil
        return ImageLoader(session: URLSession(configuration: config), memoryLimitBytes: 8 << 20)
    }

    @Test func keyIncludesURLAndPixelSize() {
        let url = URL(string: "https://img.example.com/a.jpg")!
        #expect(ImageLoader.key(for: url, maxPixelSize: 400) == "https://img.example.com/a.jpg#400")
        #expect(ImageLoader.key(for: url, maxPixelSize: nil) == "https://img.example.com/a.jpg#0")
        #expect(ImageLoader.key(for: url, maxPixelSize: 400) != ImageLoader.key(for: url, maxPixelSize: 800))
        let flixster = "https://resizing.flixster.com/ELK3W3pmlrSuEf4pz6eui11eLx8=/206x305/v2/https://resizing.flixster.com/x=/ems.abc=="
        #expect(ImageLoader.key(for: URL(string: flixster)!, maxPixelSize: 300) == flixster + "#300")
    }

    @Test func downsamplesAndCachesInMemory() async throws {
        let loader = makeLoader()
        let url = URL(string: "https://img.example.com/poster.png")!
        StubImageProtocol.responses.withLock { $0[url.absoluteString] = .init(status: 200, body: try! TestImages.png(width: 400, height: 600)) }

        let image = try await loader.image(for: url, maxPixelSize: 300)
        #expect(image.pixelSize == CGSize(width: 200, height: 300))
        #expect(image.isPortrait)
        #expect(loader.memory.cached(for: ImageLoader.key(for: url, maxPixelSize: 300))?.pixelSize == image.pixelSize)
        #expect(loader.memory.cached(for: ImageLoader.key(for: url, maxPixelSize: 600)) == nil)

        _ = try await loader.image(for: url, maxPixelSize: 300)
        #expect(StubImageProtocol.requestCount(for: url) == 1)                         // memory hit, no network

        let full = try await loader.image(for: url, maxPixelSize: nil)
        #expect(full.pixelSize == CGSize(width: 400, height: 600))
        #expect(StubImageProtocol.requestCount(for: url) == 2)
    }

    @Test func concurrentRequestsShareOneNetworkCall() async throws {
        let loader = makeLoader()
        let url = URL(string: "https://img.example.com/shared.png")!
        StubImageProtocol.responses.withLock {
            $0[url.absoluteString] = .init(status: 200, body: try! TestImages.png(width: 320, height: 180), delay: .milliseconds(120))
        }
        let results = try await withThrowingTaskGroup(of: CGSize.self) { group in
            for _ in 0..<6 { group.addTask { try await loader.image(for: url, maxPixelSize: 160).pixelSize } }
            return try await group.reduce(into: [CGSize]()) { $0.append($1) }
        }
        #expect(results.count == 6 && results.allSatisfy { $0 == CGSize(width: 160, height: 90) })
        #expect(StubImageProtocol.requestCount(for: url) == 1)
        #expect(await loader.networkRequestCount == 1)
    }

    @Test func sendsBrowserLikeHeaders() async throws {
        let loader = makeLoader()
        let url = URL(string: "https://img.example.com/h.png")!
        StubImageProtocol.responses.withLock { $0[url.absoluteString] = .init(status: 200, body: try! TestImages.png(width: 16, height: 16)) }
        _ = try await loader.image(for: url, maxPixelSize: nil)
        let request = try #require(StubImageProtocol.requests.withLock { $0.first })
        #expect(request.value(forHTTPHeaderField: "Accept") == ImageRequestHeaders.accept)
        #expect(request.value(forHTTPHeaderField: "User-Agent")?.contains("Safari") == true)
    }

    @Test func failuresAreThrottledForSixtySeconds() async throws {
        let loader = makeLoader()
        let url = URL(string: "https://img.example.com/missing.png")!
        StubImageProtocol.responses.withLock { $0[url.absoluteString] = .init(status: 404, body: Data()) }
        await #expect(throws: ImageLoadError.httpStatus(404)) { try await loader.image(for: url, maxPixelSize: 100) }
        await #expect(throws: ImageLoadError.recentlyFailed) { try await loader.image(for: url, maxPixelSize: 100) }
        #expect(StubImageProtocol.requestCount(for: url) == 1)
        await loader.clearMemoryCache()                                                 // also forgets failures
        await #expect(throws: ImageLoadError.httpStatus(404)) { try await loader.image(for: url, maxPixelSize: 100) }
        #expect(StubImageProtocol.requestCount(for: url) == 2)
    }

    @Test func undecodableBodyFails() async throws {
        let loader = makeLoader()
        let url = URL(string: "https://img.example.com/garbage.png")!
        StubImageProtocol.responses.withLock { $0[url.absoluteString] = .init(status: 200, body: Data("not an image".utf8)) }
        await #expect(throws: ImageDecodingError.unreadable) { try await loader.image(for: url, maxPixelSize: 100) }
    }

    /// Cancelling the only waiter cancels the download, drops the in-flight entry, and does not count as a failure.
    @Test func cancellingLastWaiterCancelsTheDownload() async throws {
        let loader = makeLoader()
        let url = URL(string: "https://img.example.com/slow.png")!
        StubImageProtocol.responses.withLock {
            $0[url.absoluteString] = .init(status: 200, body: try! TestImages.png(width: 32, height: 32), delay: .seconds(30))
        }
        let waiter = Task { try await loader.image(for: url, maxPixelSize: 16) }
        #expect(await waitUntilAsync { StubImageProtocol.requestCount(for: url) == 1 })
        #expect(await loader.inFlightCount == 1)

        waiter.cancel()
        await #expect(throws: CancellationError.self) { try await waiter.value }
        #expect(await waitUntilAsync { StubImageProtocol.stoppedCount(for: url) == 1 })
        #expect(await waitUntilAsync { await loader.inFlightCount == 0 })

        // Not recorded as a failure: the next request goes straight back to the network.
        StubImageProtocol.responses.withLock { $0[url.absoluteString]?.delay = .zero }
        let image = try await loader.image(for: url, maxPixelSize: 16)
        #expect(image.pixelSize == CGSize(width: 16, height: 16))
        #expect(StubImageProtocol.requestCount(for: url) == 2)
    }

    /// A shared download survives while any waiter remains; only the cancelled waiter sees `CancellationError`.
    @Test func cancellingOneOfSeveralWaitersKeepsTheDownloadAlive() async throws {
        let loader = makeLoader()
        let url = URL(string: "https://img.example.com/shared-slow.png")!
        StubImageProtocol.responses.withLock {
            $0[url.absoluteString] = .init(status: 200, body: try! TestImages.png(width: 64, height: 32), delay: .milliseconds(250))
        }
        let first = Task { try await loader.image(for: url, maxPixelSize: 32) }
        #expect(await waitUntilAsync { StubImageProtocol.requestCount(for: url) == 1 })
        let second = Task { try await loader.image(for: url, maxPixelSize: 32) }
        #expect(await waitUntilAsync { await loader.waiterCount(for: url, maxPixelSize: 32) == 2 })

        first.cancel()
        // The cancelled waiter either observes the cancellation or, if the shared producer finishes first, the image.
        if case .failure(let error) = await first.result { #expect(error is CancellationError) }
        let image = try await second.value
        #expect(image.pixelSize == CGSize(width: 32, height: 16))
        #expect(StubImageProtocol.stoppedCount(for: url) == 0)
        #expect(StubImageProtocol.requestCount(for: url) == 1)
        #expect(await loader.inFlightCount == 0)
        #expect(loader.memory.cached(for: ImageLoader.key(for: url, maxPixelSize: 32)) != nil)
    }

    @Test func alreadyCancelledCallerMakesNoRequest() async throws {
        let loader = makeLoader()
        let url = URL(string: "https://img.example.com/never.png")!
        StubImageProtocol.responses.withLock { $0[url.absoluteString] = .init(status: 200, body: try! TestImages.png(width: 8, height: 8)) }
        let task = Task { try await loader.image(for: url, maxPixelSize: nil) }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(StubImageProtocol.requestCount(for: url) == 0)
        #expect(await loader.inFlightCount == 0)
    }

    @Test func memoryCacheStoresAndEvictsByKey() throws {
        let cache = ImageMemoryCache(limitBytes: 1 << 20)
        let image = try ImageDecoder.decodeSync(try TestImages.png(width: 20, height: 10), maxPixelSize: nil)
        #expect(cache.cached(for: "k") == nil)
        cache.store(image, for: "k")
        #expect(cache.cached(for: "k")?.pixelSize == CGSize(width: 20, height: 10))
        #expect(!image.isPortrait && image.byteCost > 0)
        cache.remove(for: "k")
        #expect(cache.cached(for: "k") == nil)
        #expect(cache.statistics.misses == 2 && cache.statistics.hits == 1)
    }
}
