import Foundation

/// Decodes one SSE event into a `UIMessageChunk`. Returns nil for the `[DONE]` terminator.
public enum UIMessageChunkDecoder {
    public static func decode(_ event: SSEEvent) throws(ChatError) -> UIMessageChunk? {
        if event.isDone { return nil }
        guard let raw = JSONValue.parse(event.data) else {
            throw .malformedChunk(String(event.data.prefix(120)))
        }
        return try decode(raw)
    }

    public static func decode(_ raw: JSONValue) throws(ChatError) -> UIMessageChunk {
        guard let type = raw["type"]?.stringValue else { throw .malformedChunk("chunk without type") }
        func string(_ key: String) -> String? { raw[key]?.stringValue }
        func require(_ key: String) throws(ChatError) -> String {
            guard let value = string(key) else { throw .malformedChunk("\(type) missing \(key)") }
            return value
        }
        let dynamic = raw["dynamic"]?.boolValue ?? false
        let providerExecuted = raw["providerExecuted"]?.boolValue

        switch type {
        case "start": return .start(messageId: string("messageId"), messageMetadata: raw["messageMetadata"])
        case "start-step": return .startStep
        case "finish-step": return .finishStep
        case "text-start": return .textStart(id: try require("id"))
        case "text-delta": return .textDelta(id: try require("id"), delta: string("delta") ?? "")
        case "text-end": return .textEnd(id: try require("id"))
        case "reasoning-start": return .reasoningStart(id: try require("id"))
        case "reasoning-delta": return .reasoningDelta(id: try require("id"), delta: string("delta") ?? "")
        case "reasoning-end": return .reasoningEnd(id: try require("id"))
        case "source-url":
            return .sourceURL(sourceId: try require("sourceId"), url: try require("url"), title: string("title"))
        case "source-document":
            return .sourceDocument(sourceId: try require("sourceId"), mediaType: try require("mediaType"),
                                   title: try require("title"), filename: string("filename"))
        case "file": return .file(url: try require("url"), mediaType: try require("mediaType"))
        case "tool-input-start":
            return .toolInputStart(toolCallId: try require("toolCallId"), toolName: try require("toolName"),
                                   dynamic: dynamic, providerExecuted: providerExecuted, title: string("title"))
        case "tool-input-delta":
            return .toolInputDelta(toolCallId: try require("toolCallId"), inputTextDelta: string("inputTextDelta") ?? "")
        case "tool-input-available":
            return .toolInputAvailable(toolCallId: try require("toolCallId"), toolName: try require("toolName"),
                                       input: raw["input"] ?? .null, dynamic: dynamic, providerExecuted: providerExecuted)
        case "tool-input-error":
            return .toolInputError(toolCallId: try require("toolCallId"), toolName: try require("toolName"),
                                   input: raw["input"], errorText: string("errorText") ?? "Tool input error")
        case "tool-approval-request":
            return .toolApprovalRequest(approvalId: try require("approvalId"), toolCallId: try require("toolCallId"))
        case "tool-output-available":
            return .toolOutputAvailable(toolCallId: try require("toolCallId"), output: raw["output"] ?? .null,
                                        preliminary: raw["preliminary"]?.boolValue)
        case "tool-output-error":
            return .toolOutputError(toolCallId: try require("toolCallId"), errorText: string("errorText") ?? "Tool error")
        case "tool-output-denied": return .toolOutputDenied(toolCallId: try require("toolCallId"))
        case "message-metadata":
            guard let metadata = raw["messageMetadata"] else { throw .malformedChunk("message-metadata missing messageMetadata") }
            return .messageMetadata(metadata)
        case "finish": return .finish(finishReason: string("finishReason"), messageMetadata: raw["messageMetadata"])
        case "error": return .error(errorText: string("errorText") ?? "Unknown error")
        case "abort": return .abort(reason: string("reason"))
        default:
            if type.hasPrefix("data-") {
                return .data(type: type, id: string("id"), data: raw["data"] ?? .null, transient: raw["transient"]?.boolValue ?? false)
            }
            return .unknown(type: type)
        }
    }
}
