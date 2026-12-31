import Foundation
import Synchronization
import Testing
@testable import WatchTonightKit

enum SSEReplay {
    /// Feeds a fixture line-by-line through `SSEParser` + `UIMessageChunkDecoder`.
    static func chunks(fixture name: String) throws -> [UIMessageChunk] {
        try chunks(text: String(decoding: Fixtures.data(name), as: UTF8.self))
    }

    static func chunks(text: String) throws -> [UIMessageChunk] {
        var parser = SSEParser()
        var chunks: [UIMessageChunk] = []
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let event = parser.feed(line: String(line)) else { continue }
            if event.isDone { break }
            if let chunk = try UIMessageChunkDecoder.decode(event) { chunks.append(chunk) }
        }
        if let event = parser.finish(), let chunk = try UIMessageChunkDecoder.decode(event) { chunks.append(chunk) }
        return chunks
    }

    /// Replays chunks into a reducer; returns the reducer and every outcome in order.
    static func reduce(_ chunks: [UIMessageChunk], messageID: String = "m1") -> (reducer: UIMessageReducer, outcomes: [UIMessageReducer.Outcome]) {
        var reducer = UIMessageReducer(messageID: messageID)
        var outcomes: [UIMessageReducer.Outcome] = []
        for chunk in chunks { outcomes.append(reducer.apply(chunk)) }
        return (reducer, outcomes)
    }

    static func reduce(fixture name: String) throws -> (reducer: UIMessageReducer, outcomes: [UIMessageReducer.Outcome]) {
        try reduce(chunks(fixture: name))
    }
}

/// In-process chat backend for `ChatClient`/`ChatSession` tests. Register a `MockChatResponse`, then use `session`.
final class MockChatProtocol: URLProtocol, @unchecked Sendable {
    struct Response: Sendable {
        var status = 200
        var contentType: String? = "text/event-stream; charset=utf-8"
        var body: Data
        /// Deliver only the first `holdAfterEvents` SSE events, then stall until cancelled or `failHeldLoads`.
        var holdAfterEvents: Int? = nil
        /// Deliver `body` byte-for-byte (no event re-framing), in `chunkSize`-byte pieces when set.
        var rawBytes = false
        var chunkSize: Int? = nil
    }

    struct Recorded: Sendable {
        var url: URL?
        var headers: [String: String]
        var body: Data
    }

    private struct State {
        var response: Response?
        var requests: [Recorded] = []
        var held: [MockChatProtocol] = []
    }

    private static let state = Mutex(State())

    static func register(_ response: Response) { state.withLock { $0.response = response; $0.requests = [] } }
    static func registerFixture(_ name: String, holdAfterEvents: Int? = nil, rawBytes: Bool = false, chunkSize: Int? = nil) throws {
        register(Response(body: try Fixtures.data(name), holdAfterEvents: holdAfterEvents, rawBytes: rawBytes, chunkSize: chunkSize))
    }

    /// Fails every load currently stalled by `holdAfterEvents` (simulates the connection dropping mid-stream, after
    /// the delivered bytes have been consumed).
    static func failHeldLoads(_ code: URLError.Code = .networkConnectionLost) {
        let held = state.withLock { state in
            defer { state.held = [] }
            return state.held
        }
        for protocolInstance in held {
            protocolInstance.client?.urlProtocol(protocolInstance, didFailWithError: URLError(code))
        }
    }
    static func registerSSE(_ text: String) { register(Response(body: Data(text.utf8))) }
    static var requests: [Recorded] { state.withLock { $0.requests } }

    static var session: URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockChatProtocol.self]
        return URLSession(configuration: config)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let response = Self.state.withLock { $0.response } ?? Response(status: 500, contentType: "application/json", body: Data("{\"error\":\"no mock\"}".utf8))
        Self.state.withLock {
            $0.requests.append(Recorded(url: request.url, headers: request.allHTTPHeaderFields ?? [:], body: Self.body(of: request)))
        }
        var headers: [String: String] = [:]
        if let contentType = response.contentType { headers["Content-Type"] = contentType }
        let http = HTTPURLResponse(url: request.url!, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        if response.rawBytes {
            deliverRawBytes(response.body, chunkSize: response.chunkSize)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let text = String(decoding: response.body, as: UTF8.self)
        var events = text.components(separatedBy: "\n\n")
        if let hold = response.holdAfterEvents {
            events = Array(events.prefix(hold))
        }
        for (index, event) in events.enumerated() {
            let suffix = index == events.count - 1 && response.holdAfterEvents == nil ? "" : "\n\n"
            client?.urlProtocol(self, didLoad: Data((event + suffix).utf8))
        }
        if response.holdAfterEvents == nil {
            client?.urlProtocolDidFinishLoading(self)
        } else {
            Self.state.withLock { $0.held.append(self) }
        }
    }

    private func deliverRawBytes(_ body: Data, chunkSize: Int?) {
        let size = max(1, chunkSize ?? max(1, body.count))
        var offset = 0
        while offset < body.count {
            client?.urlProtocol(self, didLoad: Data(body.dropFirst(offset).prefix(size)))
            offset += size
        }
    }

    override func stopLoading() {
        Self.state.withLock { $0.held.removeAll { $0 === self } }
    }

    private static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let read = stream.read(&buffer, maxLength: buffer.count)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }
}

@MainActor
struct ChatHarness {
    let settings: AppSettings
    let storage: ChatStorage
    let clock: ManualClock
    let store: ShowStore?
    let session: ChatSession

    init(target: ChatTarget = .agent, store: ShowStore? = nil, webAppURL: URL? = URL(string: "https://example.test")) {
        settings = AppSettings(defaults: TestEnv.defaults())
        settings.webAppURL = webAppURL
        storage = ChatStorage(directory: TestEnv.tempDirectory())
        clock = ManualClock()
        self.store = store
        session = ChatSession(target: target, client: ChatClient(session: MockChatProtocol.session), storage: storage,
                              settings: settings, store: store, clock: clock)
    }
}

extension UIMessage {
    var lastText: String? { textParts.last }
}
