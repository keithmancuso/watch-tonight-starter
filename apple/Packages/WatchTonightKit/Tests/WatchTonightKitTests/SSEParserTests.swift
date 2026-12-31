import Foundation
import Testing
@testable import WatchTonightKit

@Suite("SSE parser")
struct SSEParserTests {
    @Test func blankLineDispatchesAndDataJoinsWithNewline() {
        var parser = SSEParser()
        #expect(parser.feed(line: "event: chunk") == nil)
        #expect(parser.feed(line: "id: 7") == nil)
        #expect(parser.feed(line: "data: line one") == nil)
        #expect(parser.feed(line: "data:line two") == nil)      // no space after colon is fine
        #expect(parser.feed(line: "data:  two spaces") == nil)   // only ONE leading space is stripped
        let event = parser.feed(line: "")
        #expect(event == SSEEvent(event: "chunk", data: "line one\nline two\n two spaces", id: "7"))
        #expect(parser.feed(line: "") == nil)                    // empty dispatch is dropped
        #expect(parser.feed(line: "data: next") == nil)
        let second = parser.feed(line: "")
        #expect(second?.event == nil)                            // event name resets per event
        #expect(second?.id == "7")                               // last event id persists
    }

    @Test func commentsRetryBOMAndCRLF() {
        var parser = SSEParser()
        #expect(parser.feed(line: "\u{FEFF}: stream start comment") == nil)
        #expect(parser.feed(line: "retry: 3000\r") == nil)
        #expect(parser.feed(line: "data: {\"type\":\"start\"}\r") == nil)
        let event = parser.feed(line: "\r")
        #expect(event?.data == "{\"type\":\"start\"}")
        #expect(event?.isDone == false)
    }

    @Test func doneTerminatorAndFinishFlush() {
        var parser = SSEParser()
        #expect(parser.feed(line: "data: [DONE]") == nil)
        #expect(parser.feed(line: "")?.isDone == true)
        #expect(parser.feed(line: "data") == nil)                // field without colon → empty data line
        #expect(parser.feed(line: "data: tail") == nil)
        let flushed = parser.finish()
        #expect(flushed?.data == "\ntail")
        #expect(parser.finish() == nil)
    }

    @Test func fixturesYieldExpectedEventCounts() throws {
        #expect(try SSEReplay.chunks(fixture: "sse-agent-ok.txt").count == 7)
        #expect(try SSEReplay.chunks(fixture: "sse-chat-error.txt").count == 2)
        #expect(try SSEReplay.chunks(fixture: "sse-tools.txt").count == 14)
        #expect(try SSEReplay.chunks(fixture: "sse-sources.txt").count == 44)
    }
}

@Suite("UIMessageChunk decoder")
struct UIMessageChunkDecoderTests {
    private func decode(_ json: String) throws -> UIMessageChunk? {
        try UIMessageChunkDecoder.decode(SSEEvent(data: json))
    }

    @Test func everyChunkTypeDecodes() throws {
        #expect(try decode(#"{"type":"start","messageId":"msg_1","messageMetadata":{"a":1}}"#) == .start(messageId: "msg_1", messageMetadata: ["a": 1]))
        #expect(try decode(#"{"type":"start"}"#) == .start(messageId: nil, messageMetadata: nil))
        #expect(try decode(#"{"type":"start-step"}"#) == .startStep)
        #expect(try decode(#"{"type":"finish-step"}"#) == .finishStep)
        #expect(try decode(#"{"type":"text-start","id":"0","providerMetadata":{"x":{}}}"#) == .textStart(id: "0"))
        #expect(try decode(#"{"type":"text-delta","id":"0","delta":"Hi"}"#) == .textDelta(id: "0", delta: "Hi"))
        #expect(try decode(#"{"type":"text-end","id":"0"}"#) == .textEnd(id: "0"))
        #expect(try decode(#"{"type":"reasoning-start","id":"r"}"#) == .reasoningStart(id: "r"))
        #expect(try decode(#"{"type":"reasoning-delta","id":"r","delta":"hm"}"#) == .reasoningDelta(id: "r", delta: "hm"))
        #expect(try decode(#"{"type":"reasoning-end","id":"r"}"#) == .reasoningEnd(id: "r"))
        #expect(try decode(#"{"type":"source-url","sourceId":"s","url":"https://a.b","title":"T"}"#) == .sourceURL(sourceId: "s", url: "https://a.b", title: "T"))
        #expect(try decode(#"{"type":"source-document","sourceId":"s","mediaType":"text/plain","title":"Doc","filename":"d.txt"}"#)
                == .sourceDocument(sourceId: "s", mediaType: "text/plain", title: "Doc", filename: "d.txt"))
        #expect(try decode(#"{"type":"file","url":"data:x","mediaType":"image/png"}"#) == .file(url: "data:x", mediaType: "image/png"))
        #expect(try decode(#"{"type":"tool-input-start","toolCallId":"c","toolName":"web_search","providerExecuted":true}"#)
                == .toolInputStart(toolCallId: "c", toolName: "web_search", dynamic: false, providerExecuted: true, title: nil))
        #expect(try decode(#"{"type":"tool-input-start","toolCallId":"c","toolName":"x","dynamic":true,"title":"X"}"#)
                == .toolInputStart(toolCallId: "c", toolName: "x", dynamic: true, providerExecuted: nil, title: "X"))
        #expect(try decode(#"{"type":"tool-input-delta","toolCallId":"c","inputTextDelta":"{\"q"}"#) == .toolInputDelta(toolCallId: "c", inputTextDelta: "{\"q"))
        #expect(try decode(#"{"type":"tool-input-available","toolCallId":"c","toolName":"list_shows","input":{"status":"watching"},"providerMetadata":{"anthropic":{"caller":{"type":"direct"}}}}"#)
                == .toolInputAvailable(toolCallId: "c", toolName: "list_shows", input: ["status": "watching"], dynamic: false, providerExecuted: nil))
        #expect(try decode(#"{"type":"tool-input-error","toolCallId":"c","toolName":"add_show","input":{"t":1},"errorText":"bad"}"#)
                == .toolInputError(toolCallId: "c", toolName: "add_show", input: ["t": 1], errorText: "bad"))
        #expect(try decode(#"{"type":"tool-approval-request","approvalId":"a","toolCallId":"c"}"#) == .toolApprovalRequest(approvalId: "a", toolCallId: "c"))
        #expect(try decode(#"{"type":"tool-output-available","toolCallId":"c","output":[1,2],"preliminary":true}"#)
                == .toolOutputAvailable(toolCallId: "c", output: [1, 2], preliminary: true))
        #expect(try decode(#"{"type":"tool-output-error","toolCallId":"c","errorText":"boom"}"#) == .toolOutputError(toolCallId: "c", errorText: "boom"))
        #expect(try decode(#"{"type":"tool-output-denied","toolCallId":"c"}"#) == .toolOutputDenied(toolCallId: "c"))
        #expect(try decode(#"{"type":"data-weather","id":"w","data":{"temp":70},"transient":true}"#)
                == .data(type: "data-weather", id: "w", data: ["temp": 70], transient: true))
        #expect(try decode(#"{"type":"message-metadata","messageMetadata":{"model":"x"}}"#) == .messageMetadata(["model": "x"]))
        #expect(try decode(#"{"type":"finish","finishReason":"stop","messageMetadata":{"usage":{"t":5}}}"#)
                == .finish(finishReason: "stop", messageMetadata: ["usage": ["t": 5]]))
        #expect(try decode(#"{"type":"error","errorText":"model: claude"}"#) == .error(errorText: "model: claude"))
        #expect(try decode(#"{"type":"abort","reason":"user"}"#) == .abort(reason: "user"))
        #expect(try decode(#"{"type":"future-thing","x":1}"#) == .unknown(type: "future-thing"))
        #expect(try decode("[DONE]") == nil)
    }

    @Test func malformedChunksThrow() {
        #expect(throws: ChatError.self) { try UIMessageChunkDecoder.decode(SSEEvent(data: "not json")) }
        #expect(throws: ChatError.malformedChunk("chunk without type")) { try UIMessageChunkDecoder.decode(SSEEvent(data: #"{"id":"1"}"#)) }
        #expect(throws: ChatError.malformedChunk("text-delta missing id")) { try UIMessageChunkDecoder.decode(SSEEvent(data: #"{"type":"text-delta","delta":"x"}"#)) }
    }
}
