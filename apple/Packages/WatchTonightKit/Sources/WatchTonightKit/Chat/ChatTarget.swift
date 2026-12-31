import CryptoKit
import Foundation

/// Which backend conversation a `ChatSession` talks to.
public enum ChatTarget: Hashable, Sendable {
    /// Whole-watchlist agent (`/api/agent`, tools).
    case agent
    /// Spoiler-aware per-show companion (`/api/chat`, `showContext`).
    case show(ref: ShowRef, title: String, serviceDisplayName: String, progress: String)

    public static func show(_ show: Show) -> ChatTarget {
        .show(ref: show.ref, title: show.title, serviceDisplayName: show.streamingService.displayName, progress: show.progress)
    }

    public var path: String {
        switch self {
        case .agent: "/api/agent"
        case .show: "/api/chat"
        }
    }

    public func endpoint(webAppURL: URL) -> URL {
        webAppURL.appending(path: String(path.dropFirst()), directoryHint: .notDirectory)
    }

    public var showContext: ShowContext? {
        switch self {
        case .agent: nil
        case .show(_, let title, let serviceDisplayName, let progress):
            ShowContext(title: title, service: serviceDisplayName, progress: progress)
        }
    }

    /// D19: `agent` or `show-<first 24 hex of SHA256("\(service.rawID)|\(title)")>` — stable across renames of display names.
    public var storageKey: String {
        switch self {
        case .agent: return "agent"
        case .show(let ref, _, _, _):
            let digest = SHA256.hash(data: Data("\(ref.service)|\(ref.title)".utf8))
            let hex = digest.map { String(format: "%02x", $0) }.joined()
            return "show-" + String(hex.prefix(24))
        }
    }

    public var isShow: Bool { if case .show = self { return true } else { return false } }

    public var suggestions: [String] {
        switch self {
        case .agent:
            ["What should I watch tonight?", "Mark Severance as up next", "What's Riley watching alone?", "Recommend something new"]
        case .show:
            ["Who are the main cast members?", "Recap where I left off", "Any shows like this?"]
        }
    }

    public var emptyTitle: String {
        switch self {
        case .agent: "Ask anything about your shows"
        case .show(_, let title, _, _): "Ask me about \(title)"
        }
    }

    public var emptySubtitle: String {
        switch self {
        case .agent:
            return "I can read and update your whole watchlist."
        case .show(_, _, _, let progress):
            let trimmed = progress.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.caseInsensitiveCompare("Not started") == .orderedSame {
                return "I'll keep it spoiler-free."
            }
            return "I won't spoil anything past \(trimmed)."
        }
    }

    /// Composer placeholder.
    public var placeholder: String {
        switch self {
        case .agent: "Ask about your shows…"
        case .show(_, let title, _, _): "Ask about \(title)…"
        }
    }
}

/// `showContext` body field for `/api/chat` (service is the display name, matching the web app).
public struct ShowContext: Codable, Hashable, Sendable {
    public var title: String
    public var service: String
    public var progress: String

    public init(title: String, service: String, progress: String) {
        self.title = title
        self.service = service
        self.progress = progress
    }
}

/// One POST to the chat backend.
public struct ChatRequest: Sendable {
    public var endpoint: URL
    public var chatId: String
    public var messages: [UIMessage]
    public var showContext: ShowContext?
    /// Extra top-level body fields (e.g. `tvContext` from the Apple TV's Ask Claude bar). Never overrides the
    /// fields above.
    public var extraBody: [String: JSONValue]

    public init(endpoint: URL, chatId: String, messages: [UIMessage], showContext: ShowContext? = nil,
                extraBody: [String: JSONValue] = [:]) {
        self.endpoint = endpoint
        self.chatId = chatId
        self.messages = messages
        self.showContext = showContext
        self.extraBody = extraBody
    }

    /// `{"id","messages","trigger":"submit-message","showContext"?}` with sorted keys.
    public func bodyData() throws -> Data {
        var object: [String: JSONValue] = extraBody
        object.merge([
            "id": .string(chatId),
            "messages": .array(messages.map(\.jsonValue)),
            "trigger": "submit-message",
        ]) { _, new in new }
        if let showContext {
            object["showContext"] = .object([
                "title": .string(showContext.title), "service": .string(showContext.service), "progress": .string(showContext.progress),
            ])
        }
        return try JSONCoding.encoder().encode(JSONValue.object(object))
    }

    public func urlRequest() throws -> URLRequest {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.addWatchTonightKey()
        request.httpBody = try bodyData()
        return request
    }
}

extension UIMessage {
    /// Wire representation as a JSON object.
    public var jsonValue: JSONValue {
        var object: [String: JSONValue] = [
            "id": .string(id), "role": .string(role.rawValue), "parts": .array(parts.map(\.jsonValue)),
        ]
        if let metadata { object["metadata"] = metadata }
        return .object(object)
    }
}
