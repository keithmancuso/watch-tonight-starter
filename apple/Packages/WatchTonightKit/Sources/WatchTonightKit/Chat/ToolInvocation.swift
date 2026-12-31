import Foundation

/// One tool call inside an assistant message (AI SDK `tool-<name>` / `dynamic-tool` part).
public struct ToolInvocation: Hashable, Sendable, Codable {
    public var toolName: String
    public var toolCallId: String
    public var isDynamic: Bool
    public var state: State
    public var input: JSONValue?
    /// Raw streamed input text (accumulated from `tool-input-delta`); empty once `input` is authoritative.
    public var inputText: String
    public var output: JSONValue?
    public var errorText: String?
    public var providerExecuted: Bool?
    public var title: String?

    public enum State: String, Codable, Sendable {
        case inputStreaming = "input-streaming"
        case inputAvailable = "input-available"
        case approvalRequested = "approval-requested"
        case outputAvailable = "output-available"
        case outputError = "output-error"
        case outputDenied = "output-denied"
    }

    public init(
        toolName: String,
        toolCallId: String,
        isDynamic: Bool = false,
        state: State = .inputStreaming,
        input: JSONValue? = nil,
        inputText: String = "",
        output: JSONValue? = nil,
        errorText: String? = nil,
        providerExecuted: Bool? = nil,
        title: String? = nil
    ) {
        self.toolName = toolName
        self.toolCallId = toolCallId
        self.isDynamic = isDynamic
        self.state = state
        self.input = input
        self.inputText = inputText
        self.output = output
        self.errorText = errorText
        self.providerExecuted = providerExecuted
        self.title = title
    }

    /// Tools that change the watchlist; their completion triggers `ShowStore.refresh(.afterMutation)`.
    public static let mutatingToolNames: Set<String> = [
        "set_show_status", "set_show_watcher", "set_show_starred", "update_show_progress", "add_show",
        "set_return_date", "hide_movie",
    ]

    public var isMutating: Bool { Self.mutatingToolNames.contains(toolName) }

    /// Provider-executed web search (`web_search` on the agent route, `webSearch` on the show route).
    public var isWebSearch: Bool { toolName == "web_search" || toolName == "webSearch" }

    /// `output-available` or `output-error`: safe to send back as history.
    public var isComplete: Bool { state == .outputAvailable || state == .outputError }

    /// Still waiting on input or output.
    public var isInFlight: Bool { state == .inputStreaming || state == .inputAvailable || state == .approvalRequested }

    /// Wire `type` for this part.
    public var partType: String { isDynamic ? "dynamic-tool" : "tool-\(toolName)" }
}
