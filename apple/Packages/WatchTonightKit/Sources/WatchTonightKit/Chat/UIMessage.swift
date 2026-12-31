import Foundation

/// AI SDK `UIMessage` — what the web app sends and stores, so histories stay compatible.
public struct UIMessage: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var role: Role
    public var parts: [UIMessagePart]
    public var metadata: JSONValue?

    public enum Role: String, Codable, Sendable { case system, user, assistant }

    public init(id: String = UUID().uuidString, role: Role, parts: [UIMessagePart], metadata: JSONValue? = nil) {
        self.id = id
        self.role = role
        self.parts = parts
        self.metadata = metadata
    }

    public static func user(_ text: String) -> UIMessage {
        UIMessage(role: .user, parts: [.text(text: text, state: nil)])
    }

    public static func assistant(id: String = UUID().uuidString, _ text: String) -> UIMessage {
        UIMessage(id: id, role: .assistant, parts: [.text(text: text, state: .done)])
    }

    /// Metadata key used by `ChatSession` to mark a reply that ended in an error.
    public static let errorMetadataKey = "wt.error"
    /// Metadata key holding the moment a message was sent (seconds since 1970). Stripped from requests by
    /// `ChatSession.sanitizedHistory`; the transcript uses it for day dividers.
    public static let createdAtMetadataKey = "wt.createdAt"

    // MARK: - Derived

    /// Text parts in order, concatenated (streamed text arrives as contiguous fragments).
    public var plainText: String { textParts.joined() }

    public var textParts: [String] {
        parts.compactMap { if case .text(let text, _) = $0 { return text } else { return nil } }
    }

    public var toolParts: [ToolInvocation] { parts.compactMap(\.toolInvocation) }

    /// Cited http(s) links, de-duplicated by URL. Server-sent `source-url` parts with any other scheme are dropped.
    public var sources: [(id: String, url: URL, title: String?)] {
        var seen: Set<String> = []
        return parts.compactMap { part in
            guard case .sourceURL(let sourceId, let urlString, let title) = part, let url = URLParsing.httpURL(from: urlString),
                  seen.insert(urlString).inserted else { return nil }
            return (id: sourceId, url: url, title: title)
        }
    }

    public var hasVisibleContent: Bool {
        parts.contains { part in
            switch part {
            case .text(let text, _): !text.isEmpty
            case .reasoning(let text, _): !text.isEmpty
            case .tool, .sourceURL, .sourceDocument, .file, .data: true
            case .stepStart, .unknown: false
            }
        }
    }

    /// Any text part still streaming or any tool still in flight.
    public var isStreaming: Bool {
        parts.contains { part in
            switch part {
            case .text(_, let state), .reasoning(_, let state): state == .streaming
            case .tool(let invocation): invocation.isInFlight
            default: false
            }
        }
    }

    /// Error text recorded by `ChatSession` when the reply failed (`metadata["wt.error"]`).
    public var errorText: String? {
        get { metadata?[Self.errorMetadataKey]?.stringValue }
        set {
            var object = metadata?.objectValue ?? [:]
            if let newValue { object[Self.errorMetadataKey] = .string(newValue) } else { object.removeValue(forKey: Self.errorMetadataKey) }
            metadata = object.isEmpty ? nil : .object(object)
        }
    }

    /// When the message was sent (`metadata["wt.createdAt"]`); nil for histories written before timestamps existed
    /// and for assistant replies (which follow their user message).
    public var createdAt: Date? {
        get { metadata?[Self.createdAtMetadataKey]?.doubleValue.map(Date.init(timeIntervalSince1970:)) }
        set {
            var object = metadata?.objectValue ?? [:]
            if let newValue {
                object[Self.createdAtMetadataKey] = .number(newValue.timeIntervalSince1970.rounded())
            } else {
                object.removeValue(forKey: Self.createdAtMetadataKey)
            }
            metadata = object.isEmpty ? nil : .object(object)
        }
    }

    /// Marks every streaming part as done (used when a stream stops early).
    public func finalizingStreamingParts() -> UIMessage {
        var copy = self
        copy.parts = parts.map { part in
            switch part {
            case .text(let text, .streaming): .text(text: text, state: .done)
            case .reasoning(let text, .streaming): .reasoning(text: text, state: .done)
            default: part
            }
        }
        return copy
    }
}
