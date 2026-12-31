import Foundation

/// One decoded SSE `data:` payload from `toUIMessageStreamResponse()`.
public enum UIMessageChunk: Sendable, Hashable {
    case start(messageId: String?, messageMetadata: JSONValue?)
    case startStep
    case finishStep
    case textStart(id: String)
    case textDelta(id: String, delta: String)
    case textEnd(id: String)
    case reasoningStart(id: String)
    case reasoningDelta(id: String, delta: String)
    case reasoningEnd(id: String)
    case sourceURL(sourceId: String, url: String, title: String?)
    case sourceDocument(sourceId: String, mediaType: String, title: String, filename: String?)
    case file(url: String, mediaType: String)
    case toolInputStart(toolCallId: String, toolName: String, dynamic: Bool, providerExecuted: Bool?, title: String?)
    case toolInputDelta(toolCallId: String, inputTextDelta: String)
    case toolInputAvailable(toolCallId: String, toolName: String, input: JSONValue, dynamic: Bool, providerExecuted: Bool?)
    case toolInputError(toolCallId: String, toolName: String, input: JSONValue?, errorText: String)
    case toolApprovalRequest(approvalId: String, toolCallId: String)
    case toolOutputAvailable(toolCallId: String, output: JSONValue, preliminary: Bool?)
    case toolOutputError(toolCallId: String, errorText: String)
    case toolOutputDenied(toolCallId: String)
    /// `type` is the full wire type (`data-<name>`).
    case data(type: String, id: String?, data: JSONValue, transient: Bool)
    case messageMetadata(JSONValue)
    case finish(finishReason: String?, messageMetadata: JSONValue?)
    case error(errorText: String)
    case abort(reason: String?)
    case unknown(type: String)
}
