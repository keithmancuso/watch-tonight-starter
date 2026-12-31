import Foundation

/// AI SDK UI message part. Keyed on `type`: text, reasoning, source-url, source-document, file, step-start,
/// `tool-<name>`, `dynamic-tool`, `data-<name>`; anything else round-trips as `.unknown`.
public enum UIMessagePart: Hashable, Sendable, Codable {
    case text(text: String, state: StreamState?)
    case reasoning(text: String, state: StreamState?)
    case sourceURL(sourceId: String, url: String, title: String?)
    case sourceDocument(sourceId: String, mediaType: String, title: String, filename: String?)
    case file(mediaType: String, url: String, filename: String?)
    case stepStart
    case tool(ToolInvocation)
    /// `type` is the full wire type (`data-<name>`).
    case data(type: String, id: String?, data: JSONValue)
    case unknown(type: String, raw: JSONValue)

    public enum StreamState: String, Codable, Sendable { case streaming, done }

    public static func text(_ text: String) -> UIMessagePart { .text(text: text, state: .done) }

    public var wireType: String {
        switch self {
        case .text: "text"
        case .reasoning: "reasoning"
        case .sourceURL: "source-url"
        case .sourceDocument: "source-document"
        case .file: "file"
        case .stepStart: "step-start"
        case .tool(let invocation): invocation.partType
        case .data(let type, _, _): type
        case .unknown(let type, _): type
        }
    }

    public var toolInvocation: ToolInvocation? {
        if case .tool(let invocation) = self { return invocation } else { return nil }
    }

    // MARK: - Codable (via JSONValue so unknown shapes survive)

    public init(from decoder: any Decoder) throws {
        let raw = try JSONValue(from: decoder)
        guard let type = raw["type"]?.stringValue else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "part without type"))
        }
        self = Self.decode(type: type, raw: raw)
    }

    static func decode(type: String, raw: JSONValue) -> UIMessagePart {
        func string(_ key: String) -> String? { raw[key]?.stringValue }
        switch type {
        case "text":
            return .text(text: string("text") ?? "", state: string("state").flatMap(StreamState.init(rawValue:)))
        case "reasoning":
            return .reasoning(text: string("text") ?? "", state: string("state").flatMap(StreamState.init(rawValue:)))
        case "source-url":
            guard let sourceId = string("sourceId"), let url = string("url") else { return .unknown(type: type, raw: raw) }
            return .sourceURL(sourceId: sourceId, url: url, title: string("title"))
        case "source-document":
            guard let sourceId = string("sourceId"), let mediaType = string("mediaType"), let title = string("title") else {
                return .unknown(type: type, raw: raw)
            }
            return .sourceDocument(sourceId: sourceId, mediaType: mediaType, title: title, filename: string("filename"))
        case "file":
            guard let mediaType = string("mediaType"), let url = string("url") else { return .unknown(type: type, raw: raw) }
            return .file(mediaType: mediaType, url: url, filename: string("filename"))
        case "step-start":
            return .stepStart
        case "dynamic-tool":
            guard let invocation = Self.toolInvocation(from: raw, toolName: string("toolName"), dynamic: true) else {
                return .unknown(type: type, raw: raw)
            }
            return .tool(invocation)
        default:
            if type.hasPrefix("tool-") {
                let name = String(type.dropFirst("tool-".count))
                guard let invocation = Self.toolInvocation(from: raw, toolName: name, dynamic: false) else {
                    return .unknown(type: type, raw: raw)
                }
                return .tool(invocation)
            }
            if type.hasPrefix("data-") {
                return .data(type: type, id: string("id"), data: raw["data"] ?? .null)
            }
            return .unknown(type: type, raw: raw)
        }
    }

    private static func toolInvocation(from raw: JSONValue, toolName: String?, dynamic: Bool) -> ToolInvocation? {
        guard let toolName, !toolName.isEmpty, let toolCallId = raw["toolCallId"]?.stringValue,
              let state = raw["state"]?.stringValue.flatMap(ToolInvocation.State.init(rawValue:)) else { return nil }
        return ToolInvocation(
            toolName: toolName, toolCallId: toolCallId, isDynamic: dynamic, state: state,
            input: raw["input"], inputText: "", output: raw["output"],
            errorText: raw["errorText"]?.stringValue, providerExecuted: raw["providerExecuted"]?.boolValue,
            title: raw["title"]?.stringValue
        )
    }

    public func encode(to encoder: any Encoder) throws {
        try jsonValue.encode(to: encoder)
    }

    /// Wire representation as a JSON object.
    public var jsonValue: JSONValue {
        var object: [String: JSONValue] = ["type": .string(wireType)]
        switch self {
        case .text(let text, let state), .reasoning(let text, let state):
            object["text"] = .string(text)
            if let state { object["state"] = .string(state.rawValue) }
        case .sourceURL(let sourceId, let url, let title):
            object["sourceId"] = .string(sourceId)
            object["url"] = .string(url)
            if let title { object["title"] = .string(title) }
        case .sourceDocument(let sourceId, let mediaType, let title, let filename):
            object["sourceId"] = .string(sourceId)
            object["mediaType"] = .string(mediaType)
            object["title"] = .string(title)
            if let filename { object["filename"] = .string(filename) }
        case .file(let mediaType, let url, let filename):
            object["mediaType"] = .string(mediaType)
            object["url"] = .string(url)
            if let filename { object["filename"] = .string(filename) }
        case .stepStart:
            break
        case .tool(let invocation):
            if invocation.isDynamic { object["toolName"] = .string(invocation.toolName) }
            object["toolCallId"] = .string(invocation.toolCallId)
            object["state"] = .string(invocation.state.rawValue)
            if let input = invocation.input { object["input"] = input }
            if let output = invocation.output { object["output"] = output }
            if let errorText = invocation.errorText { object["errorText"] = .string(errorText) }
            if let providerExecuted = invocation.providerExecuted { object["providerExecuted"] = .bool(providerExecuted) }
            if let title = invocation.title { object["title"] = .string(title) }
        case .data(_, let id, let data):
            if let id { object["id"] = .string(id) }
            object["data"] = data
        case .unknown(_, let raw):
            return raw
        }
        return .object(object)
    }
}
