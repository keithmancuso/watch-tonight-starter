import Foundation
import Testing
@testable import WatchTonightKit

@Suite("UIMessageReducer")
struct ChatReducerTests {
    @Test func agentOKFixture() throws {
        let (reducer, outcomes) = try SSEReplay.reduce(fixture: "sse-agent-ok.txt")
        #expect(outcomes.last == .finished(reason: "stop"))
        #expect(outcomes.dropLast().allSatisfy { $0 == .continueStreaming })
        #expect(reducer.message.role == .assistant)
        #expect(reducer.message.id == "m1")                      // no messageId in start → keeps ours
        #expect(reducer.message.parts == [.stepStart, .text(text: "OK", state: .done)])
        #expect(reducer.message.plainText == "OK")
        #expect(!reducer.message.isStreaming)
        #expect(reducer.finishReason == "stop")
    }

    @Test func chatErrorFixture() throws {
        let (reducer, outcomes) = try SSEReplay.reduce(fixture: "sse-chat-error.txt")
        #expect(outcomes == [.continueStreaming, .failed(errorText: "model: claude-sonnet-4-20250514")])
        #expect(reducer.message.parts.isEmpty)
        #expect(!reducer.message.hasVisibleContent)
    }

    @Test func toolsFixture() throws {
        let chunks = try SSEReplay.chunks(fixture: "sse-tools.txt")
        var reducer = UIMessageReducer(messageID: "m1")
        // Walk the tool lifecycle step by step.
        for chunk in chunks.prefix(3) { #expect(reducer.apply(chunk) == .continueStreaming) }      // start, start-step, tool-input-start
        var tool = try #require(reducer.tool("toolu_01PnPc5PGxesXpasVYsx9t7Z"))
        #expect(tool.state == .inputStreaming && tool.toolName == "list_shows" && tool.input == nil && !tool.isDynamic)
        _ = reducer.apply(chunks[3])                                                                 // first delta (incomplete JSON)
        tool = try #require(reducer.tool("toolu_01PnPc5PGxesXpasVYsx9t7Z"))
        #expect(tool.inputText == "{\"status\": \"watching")
        #expect(tool.input == nil)
        _ = reducer.apply(chunks[4])                                                                 // second delta completes the JSON
        tool = try #require(reducer.tool("toolu_01PnPc5PGxesXpasVYsx9t7Z"))
        #expect(tool.input == ["status": "watching"])
        #expect(tool.state == .inputStreaming)
        _ = reducer.apply(chunks[5])                                                                 // tool-input-available
        tool = try #require(reducer.tool("toolu_01PnPc5PGxesXpasVYsx9t7Z"))
        #expect(tool.state == .inputAvailable && tool.input == ["status": "watching"] && tool.inputText.isEmpty)
        #expect(ToolDisplay.stateLabel(tool.state) == "Running")
        _ = reducer.apply(chunks[6])                                                                 // tool-output-available
        tool = try #require(reducer.tool("toolu_01PnPc5PGxesXpasVYsx9t7Z"))
        #expect(tool.state == .outputAvailable)
        #expect(tool.output?.arrayValue?.count == 29)
        #expect(tool.output?[0]?["title"]?.stringValue == "Hijack")
        #expect(tool.isComplete && !tool.isMutating)

        var outcome: UIMessageReducer.Outcome = .continueStreaming
        for chunk in chunks.dropFirst(7) { outcome = reducer.apply(chunk) }
        #expect(outcome == .finished(reason: "stop"))
        let parts = reducer.message.parts
        #expect(parts.count == 4)                                 // step-start, tool, step-start, text
        #expect(parts[0] == .stepStart)
        #expect(parts[1].toolInvocation?.toolCallId == "toolu_01PnPc5PGxesXpasVYsx9t7Z")
        #expect(parts[2] == .stepStart)
        #expect(parts[3] == .text(text: "29", state: .done))
        #expect(reducer.message.toolParts.count == 1)
        #expect(reducer.message.plainText == "29")
    }

    @Test func sourcesFixture() throws {
        let (reducer, outcomes) = try SSEReplay.reduce(fixture: "sse-sources.txt")
        #expect(outcomes.last == .finished(reason: "stop"))
        let message = reducer.message
        let tool = try #require(message.toolParts.first)
        #expect(message.toolParts.count == 1)
        #expect(tool.toolName == "web_search")
        #expect(tool.providerExecuted == true)
        #expect(tool.isWebSearch)
        #expect(tool.state == .outputAvailable)
        #expect(tool.input == ["query": "Severance season 3 release date 2026"])
        #expect(tool.output?.arrayValue?.count == 10)
        #expect(tool.output?[0]?["type"]?.stringValue == "web_search_result")
        #expect(ToolDisplay.name(for: tool.toolName) == "Searching the web")

        let sourceParts = message.parts.filter { if case .sourceURL = $0 { true } else { false } }
        #expect(sourceParts.count == 12)
        #expect(message.sources.count == 10)                     // de-duplicated by URL (two citations repeat)
        #expect(message.sources.allSatisfy { $0.url.scheme == "https" })
        #expect(message.sources.first?.url.host() == "www.yahoo.com")
        #expect(message.sources.first?.title?.hasPrefix("Severance Season 3") == true)

        #expect(message.textParts.count == 4)
        let text = message.plainText
        #expect(text.hasPrefix("No official premiere date has been announced yet, but here's what we know:\n\n- Severance Season 3 began filming on **July 27, 2026**."))
        #expect(text.contains("\n- It will most likely hit Apple TV+ in **mid-to-late 2027**"))
        #expect(text.hasSuffix("post-production after filming wraps."))
        #expect(!message.isStreaming)
        #expect(message.parts.first == .stepStart)
    }

    @Test func abortAndStartRename() {
        var reducer = UIMessageReducer(messageID: "local")
        #expect(reducer.apply(.start(messageId: "srv_9", messageMetadata: ["a": 1])) == .continueStreaming)
        #expect(reducer.message.id == "srv_9")
        _ = reducer.apply(.textStart(id: "0"))
        _ = reducer.apply(.textDelta(id: "0", delta: "partial"))
        #expect(reducer.message.isStreaming)
        _ = reducer.apply(.messageMetadata(["b": 2]))
        #expect(reducer.apply(.abort(reason: "user")) == .aborted(reason: "user"))
        #expect(reducer.message.parts == [.text(text: "partial", state: .done)])
        #expect(reducer.message.metadata == ["a": 1, "b": 2])
    }

    @Test func dataReasoningAndUnknown() {
        var reducer = UIMessageReducer(messageID: "m")
        _ = reducer.apply(.reasoningStart(id: "r"))
        _ = reducer.apply(.reasoningDelta(id: "r", delta: "think"))
        _ = reducer.apply(.reasoningEnd(id: "r"))
        _ = reducer.apply(.data(type: "data-status", id: "s", data: "loading", transient: false))
        _ = reducer.apply(.data(type: "data-status", id: "s", data: "done", transient: false))        // same id → replaced
        _ = reducer.apply(.data(type: "data-ping", id: nil, data: .null, transient: true))            // transient → dropped
        _ = reducer.apply(.unknown(type: "whatever"))
        _ = reducer.apply(.toolOutputError(toolCallId: "never-started", errorText: "boom"))           // tolerated, not thrown
        _ = reducer.apply(.finish(finishReason: nil, messageMetadata: ["usage": 1]))
        #expect(reducer.message.parts == [
            .reasoning(text: "think", state: .done),
            .data(type: "data-status", id: "s", data: "done"),
            .tool(ToolInvocation(toolName: "unknown", toolCallId: "never-started", state: .outputError, errorText: "boom")),
        ])
        #expect(reducer.message.metadata == ["usage": 1])
        #expect(reducer.finishReason == nil)
    }

    @Test func outOfOrderToolChunksAdoptTheLaterName() {
        var reducer = UIMessageReducer(messageID: "m")
        _ = reducer.apply(.toolInputDelta(toolCallId: "c1", inputTextDelta: "{\"q\":1}"))              // before tool-input-start
        #expect(reducer.tool("c1")?.toolName == UIMessageReducer.unknownToolName)
        _ = reducer.apply(.toolInputStart(toolCallId: "c1", toolName: "search_shows", dynamic: false, providerExecuted: nil, title: nil))
        #expect(reducer.tool("c1")?.toolName == "search_shows")
        #expect(reducer.tool("c1")?.partType == "tool-search_shows")
        _ = reducer.apply(.toolInputStart(toolCallId: "c1", toolName: "other", dynamic: false, providerExecuted: nil, title: nil))
        #expect(reducer.tool("c1")?.toolName == "search_shows")                                        // a real name is kept

        _ = reducer.apply(.toolOutputAvailable(toolCallId: "c2", output: "done", preliminary: nil))   // output before input
        _ = reducer.apply(.toolInputAvailable(toolCallId: "c2", toolName: "mcp_thing", input: [:], dynamic: true, providerExecuted: nil))
        let dynamic = reducer.tool("c2")
        #expect(dynamic?.toolName == "mcp_thing" && dynamic?.isDynamic == true && dynamic?.partType == "dynamic-tool")
        #expect(reducer.message.toolParts.count == 2)
    }

    @Test func mutatingToolDetection() {
        for name in ["set_show_status", "set_show_watcher", "set_show_starred", "update_show_progress", "add_show"] {
            #expect(ToolInvocation(toolName: name, toolCallId: "x").isMutating)
        }
        for name in ["list_shows", "search_shows", "get_service_meta", "web_search", "webSearch"] {
            #expect(!ToolInvocation(toolName: name, toolCallId: "x").isMutating)
        }
    }
}
