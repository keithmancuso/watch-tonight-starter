import Foundation

/// Folds `UIMessageChunk`s into one assistant `UIMessage` (port of the AI SDK `processUIMessageStream` rules).
///
/// Text/reasoning parts are tracked by chunk id, tool parts by `toolCallId` (created on first sight), `data-*`
/// parts are appended unless transient, metadata merges from start/finish/message-metadata, unknown chunks are
/// ignored. Chunks for ids that were never started are tolerated (a part is created) rather than thrown.
public struct UIMessageReducer: Sendable {
    public private(set) var message: UIMessage
    public private(set) var finishReason: String?

    private var activeText: [String: Int] = [:]        // chunk id → part index
    private var activeReasoning: [String: Int] = [:]

    public init(messageID: String) {
        message = UIMessage(id: messageID, role: .assistant, parts: [])
    }

    public enum Outcome: Sendable, Equatable {
        case continueStreaming
        case finished(reason: String?)
        case failed(errorText: String)
        case aborted(reason: String?)
    }

    public mutating func apply(_ chunk: UIMessageChunk) -> Outcome {
        switch chunk {
        case .start(let messageId, let metadata):
            if let messageId, !messageId.isEmpty { message.id = messageId }
            mergeMetadata(metadata)
        case .startStep:
            message.parts.append(.stepStart)
        case .finishStep:
            activeText = [:]
            activeReasoning = [:]
        case .textStart(let id):
            activeText[id] = message.parts.count
            message.parts.append(.text(text: "", state: .streaming))
        case .textDelta(let id, let delta):
            let index = textIndex(id)
            if case .text(let text, _) = message.parts[index] { message.parts[index] = .text(text: text + delta, state: .streaming) }
        case .textEnd(let id):
            let index = textIndex(id)
            if case .text(let text, _) = message.parts[index] { message.parts[index] = .text(text: text, state: .done) }
            activeText[id] = nil
        case .reasoningStart(let id):
            activeReasoning[id] = message.parts.count
            message.parts.append(.reasoning(text: "", state: .streaming))
        case .reasoningDelta(let id, let delta):
            let index = reasoningIndex(id)
            if case .reasoning(let text, _) = message.parts[index] { message.parts[index] = .reasoning(text: text + delta, state: .streaming) }
        case .reasoningEnd(let id):
            let index = reasoningIndex(id)
            if case .reasoning(let text, _) = message.parts[index] { message.parts[index] = .reasoning(text: text, state: .done) }
            activeReasoning[id] = nil
        case .sourceURL(let sourceId, let url, let title):
            message.parts.append(.sourceURL(sourceId: sourceId, url: url, title: title))
        case .sourceDocument(let sourceId, let mediaType, let title, let filename):
            message.parts.append(.sourceDocument(sourceId: sourceId, mediaType: mediaType, title: title, filename: filename))
        case .file(let url, let mediaType):
            message.parts.append(.file(mediaType: mediaType, url: url, filename: nil))
        case .toolInputStart(let toolCallId, let toolName, let dynamic, let providerExecuted, let title):
            updateTool(toolCallId, toolName: toolName, dynamic: dynamic) { tool in
                tool.state = .inputStreaming
                tool.inputText = ""
                if let providerExecuted { tool.providerExecuted = providerExecuted }
                if let title { tool.title = title }
            }
        case .toolInputDelta(let toolCallId, let delta):
            updateTool(toolCallId, toolName: nil, dynamic: false) { tool in
                tool.inputText += delta
                tool.input = JSONValue.parse(tool.inputText) ?? tool.input   // complete prefixes only; no partial repair
            }
        case .toolInputAvailable(let toolCallId, let toolName, let input, let dynamic, let providerExecuted):
            updateTool(toolCallId, toolName: toolName, dynamic: dynamic) { tool in
                tool.state = .inputAvailable
                tool.input = input
                tool.inputText = ""
                if let providerExecuted { tool.providerExecuted = providerExecuted }
            }
        case .toolInputError(let toolCallId, let toolName, let input, let errorText):
            updateTool(toolCallId, toolName: toolName, dynamic: false) { tool in
                tool.state = .outputError
                if let input { tool.input = input }
                tool.errorText = errorText
            }
        case .toolApprovalRequest(_, let toolCallId):
            updateTool(toolCallId, toolName: nil, dynamic: false) { $0.state = .approvalRequested }
        case .toolOutputAvailable(let toolCallId, let output, _):
            updateTool(toolCallId, toolName: nil, dynamic: false) { tool in
                tool.state = .outputAvailable
                tool.output = output
                tool.errorText = nil
            }
        case .toolOutputError(let toolCallId, let errorText):
            updateTool(toolCallId, toolName: nil, dynamic: false) { tool in
                tool.state = .outputError
                tool.errorText = errorText
            }
        case .toolOutputDenied(let toolCallId):
            updateTool(toolCallId, toolName: nil, dynamic: false) { $0.state = .outputDenied }
        case .data(let type, let id, let data, let transient):
            guard !transient else { break }
            if let id, let index = message.parts.firstIndex(where: { if case .data(type, id, _) = $0 { true } else { false } }) {
                message.parts[index] = .data(type: type, id: id, data: data)
            } else {
                message.parts.append(.data(type: type, id: id, data: data))
            }
        case .messageMetadata(let metadata):
            mergeMetadata(metadata)
        case .finish(let reason, let metadata):
            mergeMetadata(metadata)
            if let reason { finishReason = reason }
            message = message.finalizingStreamingParts()
            return .finished(reason: finishReason)
        case .error(let errorText):
            message = message.finalizingStreamingParts()
            return .failed(errorText: errorText)
        case .abort(let reason):
            message = message.finalizingStreamingParts()
            return .aborted(reason: reason)
        case .unknown:
            break
        }
        return .continueStreaming
    }

    /// The tool invocation for `toolCallId`, if the message has one.
    public func tool(_ toolCallId: String) -> ToolInvocation? {
        message.toolParts.first { $0.toolCallId == toolCallId }
    }

    // MARK: - Helpers

    private mutating func mergeMetadata(_ metadata: JSONValue?) {
        guard let metadata else { return }
        message.metadata = message.metadata.map { $0.merging(metadata) } ?? metadata
    }

    private mutating func textIndex(_ id: String) -> Int {
        if let index = activeText[id], index < message.parts.count { return index }
        activeText[id] = message.parts.count
        message.parts.append(.text(text: "", state: .streaming))
        return message.parts.count - 1
    }

    private mutating func reasoningIndex(_ id: String) -> Int {
        if let index = activeReasoning[id], index < message.parts.count { return index }
        activeReasoning[id] = message.parts.count
        message.parts.append(.reasoning(text: "", state: .streaming))
        return message.parts.count - 1
    }

    /// Placeholder name for a tool first seen through a chunk that carries no `toolName` (out-of-order delivery).
    public static let unknownToolName = "unknown"

    private mutating func updateTool(_ toolCallId: String, toolName: String?, dynamic: Bool, _ update: (inout ToolInvocation) -> Void) {
        if let index = message.parts.firstIndex(where: { $0.toolInvocation?.toolCallId == toolCallId }),
           var tool = message.parts[index].toolInvocation {
            if let toolName {
                if tool.toolName == Self.unknownToolName {          // placeholder → adopt the real identity
                    tool.toolName = toolName
                    tool.isDynamic = dynamic
                } else if tool.isDynamic {
                    tool.toolName = toolName
                }
            }
            update(&tool)
            message.parts[index] = .tool(tool)
        } else {
            var tool = ToolInvocation(toolName: toolName ?? Self.unknownToolName, toolCallId: toolCallId, isDynamic: dynamic)
            update(&tool)
            message.parts.append(.tool(tool))
        }
    }
}
