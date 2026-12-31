import Foundation

/// Streams `UIMessageChunk`s from a chat endpoint (§6). Sendable value; holds only the `URLSession`.
public struct ChatClient: Sendable {
    public let session: URLSession

    public init(session: URLSession = .watchTonightChat) {
        self.session = session
    }

    /// POSTs the request and yields chunks until `[DONE]` or EOF. Non-2xx → `ChatError.http`, wrong
    /// content-type → `.notEventStream`. Cancelling the consuming task cancels the producer (`onTermination`).
    public func stream(_ request: ChatRequest) -> AsyncThrowingStream<UIMessageChunk, any Error> {
        AsyncThrowingStream { continuation in
            let session = self.session
            let producer = Task {
                do {
                    try await Self.run(request, session: session, yield: { continuation.yield($0) })
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: ChatError(transportError: error))
                }
            }
            continuation.onTermination = { _ in producer.cancel() }
        }
    }

    private static func run(_ request: ChatRequest, session: URLSession, yield: (UIMessageChunk) -> Void) async throws {
        let urlRequest = try request.urlRequest()
        Log.chat.info("POST \(urlRequest.url?.path() ?? "", privacy: .public) (\(request.messages.count) messages)")
        let (bytes, response) = try await session.bytes(for: urlRequest)
        guard let http = response as? HTTPURLResponse else { throw ChatError.transport("Not an HTTP response") }
        let contentType = http.value(forHTTPHeaderField: "Content-Type")
        guard (200..<300).contains(http.statusCode) else {
            throw ChatError.http(http.statusCode, body: try await errorMessage(from: bytes, contentType: contentType))
        }
        guard contentType?.lowercased().contains("text/event-stream") == true else {
            throw ChatError.notEventStream(contentType: contentType)
        }

        var parser = SSEParser()
        var lines = LineSplitter()
        for try await byte in bytes {
            try Task.checkCancellation()
            guard let line = lines.append(byte) else { continue }
            if try handle(line: line, parser: &parser, yield: yield) { return }
        }
        try Task.checkCancellation()
        if let line = lines.flush(), try handle(line: line, parser: &parser, yield: yield) { return }
        if let event = parser.finish() { _ = try dispatch(event, yield: yield) }
    }

    /// Returns true when the `[DONE]` terminator was seen.
    private static func handle(line: String, parser: inout SSEParser, yield: (UIMessageChunk) -> Void) throws -> Bool {
        guard let event = parser.feed(line: line) else { return false }
        return try dispatch(event, yield: yield)
    }

    private static func dispatch(_ event: SSEEvent, yield: (UIMessageChunk) -> Void) throws(ChatError) -> Bool {
        if event.isDone { return true }
        if let chunk = try chunk(from: event) { yield(chunk) }
        return false
    }

    /// Empty `data:` events are skipped, and non-JSON data (keep-alives, proxy artifacts) is logged and skipped so one
    /// stray event cannot abort the reply. A JSON chunk missing required fields still throws `.malformedChunk`.
    private static func chunk(from event: SSEEvent) throws(ChatError) -> UIMessageChunk? {
        let data = event.data.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !data.isEmpty else { return nil }
        guard let raw = JSONValue.parse(data) else {
            Log.chat.warning("Skipping non-JSON SSE event: \(String(data.prefix(120)), privacy: .public)")
            return nil
        }
        return try UIMessageChunkDecoder.decode(raw)
    }

    /// A short, user-presentable message from an error body: the JSON `error` field when the body is JSON, the first
    /// line (≤120 chars) of a `text/plain` body, nil otherwise (HTML gateway pages are never surfaced).
    static func errorMessage(from bytes: URLSession.AsyncBytes, contentType: String?, limit: Int = 1024) async throws -> String? {
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count >= limit { break }
        }
        return errorMessage(from: data, contentType: contentType)
    }

    static func errorMessage(from data: Data, contentType: String?) -> String? {
        guard !data.isEmpty else { return nil }
        if let message = JSONCoding.errorMessage(from: data) { return message }
        guard contentType?.lowercased().hasPrefix("text/plain") == true else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        guard let line = text.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }).first(where: { !$0.isEmpty }),
              !line.hasPrefix("<") else { return nil }
        return String(line.prefix(120))
    }
}

/// Byte → line splitter ("\n"-terminated; a trailing "\r" is left for `SSEParser` to trim). `URLSession.AsyncBytes.lines`
/// is not used because it drops the blank lines that delimit SSE events.
struct LineSplitter {
    private var buffer: [UInt8] = []

    mutating func append(_ byte: UInt8) -> String? {
        if byte == UInt8(ascii: "\n") {
            defer { buffer.removeAll(keepingCapacity: true) }
            return String(decoding: buffer, as: UTF8.self)
        }
        buffer.append(byte)
        return nil
    }

    mutating func flush() -> String? {
        guard !buffer.isEmpty else { return nil }
        defer { buffer.removeAll() }
        return String(decoding: buffer, as: UTF8.self)
    }
}
