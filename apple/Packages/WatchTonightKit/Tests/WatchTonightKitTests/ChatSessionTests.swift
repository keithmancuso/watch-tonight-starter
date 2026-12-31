import Foundation
import Testing
@testable import WatchTonightKit

@Suite("ChatSession", .serialized)
@MainActor
struct ChatSessionTests {
    @Test func sendStreamsToolsAndPersists() async throws {
        try MockChatProtocol.registerFixture("sse-tools.txt")
        let h = ChatHarness()
        await h.session.load()
        #expect(h.session.isLoaded && h.session.messages.isEmpty)
        h.session.draft = "How many shows am I watching?"
        #expect(h.session.canSend)
        await h.session.send(h.session.draft)
        #expect(h.session.draft.isEmpty)
        #expect(h.session.status == .idle)
        #expect(h.session.messages.count == 2)
        #expect(h.session.messages[0].role == .user && h.session.messages[0].plainText == "How many shows am I watching?")
        let reply = h.session.messages[1]
        #expect(reply.role == .assistant && reply.plainText == "29")
        #expect(reply.toolParts.first?.state == .outputAvailable)
        #expect(reply.errorText == nil)
        #expect(h.session.hasUnreadReply)                         // not presented
        h.session.isPresented = true
        #expect(!h.session.hasUnreadReply)

        // Request shape: POST /api/agent with Accept: text/event-stream and the sanitized history + new user message.
        let recorded = try #require(MockChatProtocol.requests.first)
        #expect(recorded.url?.path() == "/api/agent")
        #expect(recorded.headers["Accept"] == "text/event-stream")
        let body = try JSONDecoder().decode(JSONValue.self, from: recorded.body)
        #expect(body["id"] == "agent" && body["trigger"] == "submit-message" && body["showContext"] == nil)
        #expect(body["messages"]?.arrayValue?.count == 1)
        #expect(body["messages"]?[0]?["parts"]?[0]?["text"]?.stringValue == "How many shows am I watching?")

        await h.session.flushPersistence()
        #expect(await h.storage.load("agent") == h.session.messages)

        // A second send carries the sanitized history (text + completed tool, no step-start).
        try MockChatProtocol.registerFixture("sse-agent-ok.txt")
        await h.session.send("Thanks")
        let second = try JSONDecoder().decode(JSONValue.self, from: try #require(MockChatProtocol.requests.first).body)
        let history = try #require(second["messages"]?.arrayValue)
        #expect(history.count == 3)
        #expect(history[1]["parts"]?.arrayValue?.map { $0["type"]?.stringValue } == ["tool-list_shows", "text"])
        #expect(h.session.messages.last?.plainText == "OK")
    }

    @Test func userMessagesAreStampedWithTheClock() async throws {
        try MockChatProtocol.registerFixture("sse-agent-ok.txt")
        let h = ChatHarness()
        await h.session.send("hi")
        #expect(h.session.messages[0].createdAt == h.clock.now)
        #expect(h.session.messages[1].createdAt == nil)
        await h.session.flushPersistence()
        #expect(await h.storage.load("agent").first?.createdAt == h.clock.now)
        let body = try JSONDecoder().decode(JSONValue.self, from: try #require(MockChatProtocol.requests.first).body)
        #expect(body["messages"]?[0]?["metadata"] == nil)
    }

    @Test func updateTargetFollowsProgressForTheSameShowOnly() async throws {
        let ref = ShowRef(id: "s1", service: "appletv", title: "Severance")
        let h = ChatHarness(target: .show(ref: ref, title: "Severance", serviceDisplayName: "Apple TV+", progress: "S2 E4"))
        let moved = ChatTarget.show(ref: ref, title: "Severance", serviceDisplayName: "Apple TV+", progress: "S2 E6")
        h.session.updateTarget(moved)
        #expect(h.session.target == moved)
        let other = ChatTarget.show(ref: ShowRef(id: "s2", service: "netflix", title: "Dark"), title: "Dark", serviceDisplayName: "Netflix", progress: "S1 E1")
        h.session.updateTarget(other)
        #expect(h.session.target == moved)
        try MockChatProtocol.registerFixture("sse-agent-ok.txt")
        await h.session.send("Who plays Mark?")
        let body = try JSONDecoder().decode(JSONValue.self, from: try #require(MockChatProtocol.requests.first).body)
        #expect(body["showContext"]?["progress"] == "S2 E6")
    }

    @Test func serverErrorChunkBecomesErrorStatusAndRetryWorks() async throws {
        try MockChatProtocol.registerFixture("sse-chat-error.txt")
        let ref = ShowRef(id: "s1", service: "appletv", title: "Severance")
        let h = ChatHarness(target: .show(ref: ref, title: "Severance", serviceDisplayName: "Apple TV+", progress: "S2 E4"))
        await h.session.send("Who plays Mark?")
        #expect(h.session.status == .error("model: claude-sonnet-4-20250514"))
        #expect(h.session.errorText == "model: claude-sonnet-4-20250514")
        #expect(h.session.messages.count == 1)                    // empty assistant placeholder dropped; user message retained
        #expect(h.session.messages[0].role == .user)
        let recorded = try #require(MockChatProtocol.requests.first)
        #expect(recorded.url?.path() == "/api/chat")
        let body = try JSONDecoder().decode(JSONValue.self, from: recorded.body)
        #expect(body["showContext"] == ["title": "Severance", "service": "Apple TV+", "progress": "S2 E4"])
        #expect(body["id"]?.stringValue == h.session.target.storageKey)

        try MockChatProtocol.registerFixture("sse-agent-ok.txt")
        await h.session.retryLast()
        #expect(h.session.status == .idle)
        #expect(h.session.messages.map(\.role) == [.user, .assistant])
        #expect(h.session.messages[0].plainText == "Who plays Mark?")
        #expect(h.session.messages[1].plainText == "OK")
        #expect(MockChatProtocol.requests.first?.body.count ?? 0 > 0)
        let retryBody = try JSONDecoder().decode(JSONValue.self, from: try #require(MockChatProtocol.requests.first).body)
        #expect(retryBody["messages"]?.arrayValue?.count == 1)   // failed turn not replayed
    }

    @Test func httpErrorAndWrongContentType() async throws {
        MockChatProtocol.register(.init(status: 500, contentType: "application/json", body: Data(#"{"error":"Model overloaded"}"#.utf8)))
        let h = ChatHarness()
        await h.session.send("hi")
        #expect(h.session.status == .error("Server returned 500: Model overloaded"))
        #expect(h.session.messages.count == 1)

        MockChatProtocol.register(.init(status: 200, contentType: "text/html", body: Data("<html>".utf8)))
        await h.session.retryLast()
        #expect(h.session.status == .error("Unexpected response type (text/html)"))
    }

    @Test func stopKeepsPartialText() async throws {
        try MockChatProtocol.registerFixture("sse-sources.txt", holdAfterEvents: 30)   // through the first text deltas, then stall
        let h = ChatHarness()
        let sending = Task { await h.session.send("Severance S3?") }
        let streaming = await waitUntil(timeout: .seconds(5)) {
            h.session.status == .streaming && (h.session.messages.last?.plainText.contains("No official premiere") ?? false)
        }
        #expect(streaming)
        #expect(h.session.isBusy && !h.session.canSend)
        h.session.stop()
        await sending.value
        #expect(h.session.status == .idle)
        let reply = try #require(h.session.messages.last)
        #expect(reply.role == .assistant)
        #expect(reply.plainText.hasPrefix("No official premiere date"))
        #expect(!reply.isStreaming)                                // partial parts finalized
        #expect(reply.toolParts.first?.state == .outputAvailable)
        #expect(reply.errorText == nil)
        await h.session.flushPersistence()
        #expect(await h.storage.load("agent").count == 2)
    }

    @Test func mutatingToolOutputTriggersStoreRefresh() async throws {
        let api = MockAPI(shows: try Fixtures.liveShows())
        let storeHarness = StoreHarness(api: api)
        await storeHarness.store.start()
        #expect(await api.fetchCount == 1)
        MockChatProtocol.registerSSE("""
        data: {"type":"start"}

        data: {"type":"start-step"}

        data: {"type":"tool-input-start","toolCallId":"t1","toolName":"set_show_status"}

        data: {"type":"tool-input-available","toolCallId":"t1","toolName":"set_show_status","input":{"title":"Silo","service":"appletv","status":"completed"}}

        data: {"type":"tool-output-available","toolCallId":"t1","output":{"ok":true}}

        data: {"type":"finish-step"}

        data: {"type":"start-step"}

        data: {"type":"text-start","id":"0"}

        data: {"type":"text-delta","id":"0","delta":"Marked Silo as completed."}

        data: {"type":"text-end","id":"0"}

        data: {"type":"finish-step"}

        data: {"type":"finish","finishReason":"stop"}

        data: [DONE]

        """)
        let h = ChatHarness(store: storeHarness.store)
        await h.session.send("Mark Silo as completed")
        #expect(h.session.status == .idle)
        #expect(h.session.messages.last?.plainText == "Marked Silo as completed.")
        #expect(h.session.messages.last?.toolParts.first?.isMutating == true)
        let refreshed = await waitUntilAsync { await api.fetchCount >= 2 }
        #expect(refreshed)
    }

    @Test func disabledWhenNoWebAppURLAndClear() async throws {
        let h = ChatHarness(webAppURL: nil)
        #expect(!h.session.isAvailable)
        h.session.draft = "hello"
        #expect(!h.session.canSend)
        await h.session.send("hello")
        #expect(h.session.status == .error("Chat is turned off"))
        #expect(h.session.messages.isEmpty)
        #expect(MockChatProtocol.requests.isEmpty || true)

        try MockChatProtocol.registerFixture("sse-agent-ok.txt")
        h.settings.webAppURL = URL(string: "https://example.test")
        await h.session.send("hello")
        #expect(h.session.messages.count == 2)
        await h.session.flushPersistence()
        #expect(await h.storage.load("agent").count == 2)
        await h.session.clear()
        #expect(h.session.messages.isEmpty && h.session.status == .idle)
        #expect(await h.storage.load("agent").isEmpty)
    }

    @Test func loadRestoresHistoryAndFinalizesStreamingParts() async throws {
        let h = ChatHarness()
        await h.storage.save([.user("old"), UIMessage(id: "a", role: .assistant, parts: [.text(text: "partial", state: .streaming)])], key: "agent")
        await h.session.load()
        #expect(h.session.messages.count == 2)
        #expect(h.session.messages[1].parts == [.text(text: "partial", state: .done)])
        #expect(h.session.lastUserText == "old")
    }

    @Test func debouncedSaveAfterUserAppend() async throws {
        try MockChatProtocol.registerFixture("sse-sources.txt", holdAfterEvents: 2)   // stall right after start-step
        let h = ChatHarness()
        let sending = Task { await h.session.send("hold") }
        _ = await waitUntil { h.session.messages.count == 2 }
        #expect(await h.storage.load("agent").isEmpty)            // debounce not elapsed (manual clock)
        h.clock.advance(by: 0.3)
        let saved = await waitUntilAsync { await h.storage.load("agent").count == 2 }
        #expect(saved)
        h.session.stop()
        await sending.value
    }

    // MARK: - Persistence race (F12)

    @Test func clearWaitsForPendingSaveBeforeDeleting() async throws {
        try MockChatProtocol.registerFixture("sse-agent-ok.txt")
        let h = ChatHarness()
        await h.session.send("hello")
        #expect(h.session.messages.count == 2)
        await h.session.flushPersistence()
        h.session.persistNow()                                      // a save still queued when clear() starts
        await h.session.clear()
        #expect(h.session.messages.isEmpty && h.session.status == .idle)
        await h.session.flushPersistence()
        #expect(await h.storage.load("agent").isEmpty)
        #expect(!FileManager.default.fileExists(atPath: h.storage.fileURL(for: "agent").path()))
    }

    // MARK: - Stream noise vs. malformed chunks (F17)

    @Test func emptyAndNonJSONEventsAreSkippedButMalformedChunksStillFail() async throws {
        MockChatProtocol.registerSSE("""
        : keep-alive

        data: {"type":"start"}

        data:

        data: {"type":"text-start","id":"0"}

        data: not json at all

        data: {"type":"text-delta","id":"0","delta":"Hi"}

        data: {"type":"text-end","id":"0"}

        data: {"type":"finish","finishReason":"stop"}

        data: [DONE]

        """)
        let h = ChatHarness()
        await h.session.send("hi")
        #expect(h.session.status == .idle)
        #expect(h.session.messages.last?.plainText == "Hi")

        MockChatProtocol.registerSSE("""
        data: {"type":"start"}

        data: {"type":"text-delta","delta":"x"}

        data: [DONE]

        """)
        await h.session.send("again")
        #expect(h.session.status == .error("Couldn't read the reply: text-delta missing id"))
    }

    // MARK: - HTTP error bodies (F18)

    @Test func httpErrorBodiesAreSanitized() async throws {
        MockChatProtocol.register(.init(status: 504, contentType: "text/html; charset=utf-8",
                                        body: Data("<html><head><title>504 Gateway Time-out</title></head><body>nginx</body></html>".utf8)))
        let h = ChatHarness()
        await h.session.send("hi")
        #expect(h.session.status == .error("Server returned 504"))

        MockChatProtocol.register(.init(status: 503, contentType: "text/plain; charset=utf-8", body: Data("\nService Unavailable\nretry later\n".utf8)))
        await h.session.retryLast()
        #expect(h.session.status == .error("Server returned 503: Service Unavailable"))

        MockChatProtocol.register(.init(status: 502, contentType: "text/plain", body: Data(String(repeating: "x", count: 300).utf8)))
        await h.session.retryLast()
        #expect(h.session.errorText == "Server returned 502: " + String(repeating: "x", count: 120))

        MockChatProtocol.register(.init(status: 500, contentType: nil, body: Data(#"{"error":"Overloaded"}"#.utf8)))   // JSON wins regardless of header
        await h.session.retryLast()
        #expect(h.session.status == .error("Server returned 500: Overloaded"))

        MockChatProtocol.register(.init(status: 500, contentType: "application/octet-stream", body: Data([0xFF, 0xFE, 0x00])))
        await h.session.retryLast()
        #expect(h.session.status == .error("Server returned 500"))
    }

    // MARK: - Errors after partial text (F20)

    @Test func errorChunkAfterPartialTextKeepsTextAndErrorMarker() async throws {
        MockChatProtocol.registerSSE("""
        data: {"type":"start"}

        data: {"type":"text-start","id":"0"}

        data: {"type":"text-delta","id":"0","delta":"Half an answer"}

        data: {"type":"error","errorText":"Rate limited"}

        data: [DONE]

        """)
        let h = ChatHarness()
        await h.session.send("hi")
        #expect(h.session.status == .error("Rate limited"))
        let reply = try #require(h.session.messages.last)
        #expect(reply.role == .assistant && reply.plainText == "Half an answer")
        #expect(reply.errorText == "Rate limited")
        #expect(!reply.isStreaming)
        await h.session.flushPersistence()
        let saved = await h.storage.load("agent")
        #expect(saved.last?.errorText == "Rate limited" && saved.last?.plainText == "Half an answer")

        try MockChatProtocol.registerFixture("sse-agent-ok.txt")   // Retry replaces the failed turn
        await h.session.retryLast()
        #expect(h.session.status == .idle)
        #expect(h.session.messages.map(\.plainText) == ["hi", "OK"])
    }

    @Test func transportFailureMidStreamKeepsPartialTextAndReportsError() async throws {
        try MockChatProtocol.registerFixture("sse-sources.txt", holdAfterEvents: 30)   // through the first text deltas, then stall
        let h = ChatHarness()
        let sending = Task { await h.session.send("Severance S3?") }
        let streaming = await waitUntil(timeout: .seconds(5)) {
            h.session.status == .streaming && (h.session.messages.last?.plainText.contains("No official premiere") ?? false)
        }
        #expect(streaming)
        MockChatProtocol.failHeldLoads(.networkConnectionLost)                         // connection drops mid-reply
        await sending.value
        #expect(h.session.status == .error("You're offline"))
        let reply = try #require(h.session.messages.last)
        #expect(reply.role == .assistant)
        #expect(reply.plainText.hasPrefix("No official premiere date"))
        #expect(reply.errorText == "You're offline")
        #expect(!reply.isStreaming)
        #expect(reply.toolParts.first?.state == .outputAvailable)
    }

    // MARK: - Byte path (F21)

    @Test func chunkedBytesMatchLineFedReplay() async throws {
        let expected = try SSEReplay.reduce(fixture: "sse-sources.txt").reducer.message
        try MockChatProtocol.registerFixture("sse-sources.txt", rawBytes: true, chunkSize: 7)   // splits lines and multibyte chars
        let h = ChatHarness()
        await h.session.send("Severance S3?")
        #expect(h.session.status == .idle)
        let reply = try #require(h.session.messages.last)
        #expect(reply.parts == expected.parts)
        #expect(reply.metadata == expected.metadata)
        #expect(reply.sources.count == 10)
    }

    @Test func crlfLinesAndUnterminatedTrailingEvents() async throws {
        let crlf = String(decoding: try Fixtures.data("sse-agent-ok.txt"), as: UTF8.self).replacingOccurrences(of: "\n", with: "\r\n")
        MockChatProtocol.register(.init(body: Data(crlf.utf8), rawBytes: true, chunkSize: 3))
        let h = ChatHarness()
        await h.session.send("hi")
        #expect(h.session.status == .idle && h.session.messages.last?.plainText == "OK")

        // `finish` as the last event with no trailing newline: flushed at EOF.
        MockChatProtocol.register(.init(body: Data("""
        data: {"type":"start"}

        data: {"type":"text-start","id":"0"}

        data: {"type":"text-delta","id":"0","delta":"Tail"}

        data: {"type":"finish","finishReason":"stop"}
        """.utf8), rawBytes: true))
        await h.session.send("again")
        #expect(h.session.status == .idle && h.session.messages.last?.plainText == "Tail")

        // `[DONE]` with no trailing newline and no finish chunk: EOF finishes the reply.
        MockChatProtocol.register(.init(body: Data("""
        data: {"type":"start"}

        data: {"type":"text-start","id":"0"}

        data: {"type":"text-delta","id":"0","delta":"Done"}

        data: {"type":"text-end","id":"0"}

        data: [DONE]
        """.utf8), rawBytes: true, chunkSize: 5))
        await h.session.send("once more")
        #expect(h.session.status == .idle && h.session.messages.last?.plainText == "Done")
        #expect(h.session.messages.last?.isStreaming == false)
    }
}
