import Foundation

public struct SSEEvent: Hashable, Sendable {
    public var event: String?
    public var data: String
    public var id: String?
    /// `data: [DONE]` terminator.
    public var isDone: Bool { data == "[DONE]" }

    public init(event: String? = nil, data: String, id: String? = nil) {
        self.event = event
        self.data = data
        self.id = id
    }
}

/// Line-fed Server-Sent Events parser (WHATWG event-stream rules).
///
/// Feed each line without its terminator; a blank line dispatches the pending event. `data:` lines are joined
/// with "\n" (one optional leading space stripped), `event:`/`id:` are captured, `retry:` and `:` comments are
/// ignored, a leading BOM is stripped, and a stray "\r" is trimmed so CRLF input works too.
public struct SSEParser: Sendable {
    private var dataLines: [String] = []
    private var event: String?
    private var id: String?
    private var sawFirstLine = false

    public init() {}

    public mutating func feed(line rawLine: String) -> SSEEvent? {
        var line = rawLine
        if line.hasSuffix("\r") { line.removeLast() }
        if !sawFirstLine {
            sawFirstLine = true
            if line.hasPrefix("\u{FEFF}") { line.removeFirst() }
        }
        if line.isEmpty { return dispatch() }
        if line.hasPrefix(":") { return nil }

        let field: Substring
        var value: Substring
        if let colon = line.firstIndex(of: ":") {
            field = line[..<colon]
            value = line[line.index(after: colon)...]
            if value.hasPrefix(" ") { value.removeFirst() }
        } else {
            field = line[...]
            value = ""
        }
        switch field {
        case "data": dataLines.append(String(value))
        case "event": event = String(value)
        case "id": if !value.contains("\0") { id = String(value) }
        default: break   // retry: and unknown fields are ignored
        }
        return nil
    }

    /// Flushes a trailing event that was not followed by a blank line (EOF).
    public mutating func finish() -> SSEEvent? {
        dispatch()
    }

    private mutating func dispatch() -> SSEEvent? {
        defer { dataLines = []; event = nil }
        guard !dataLines.isEmpty else { return nil }
        return SSEEvent(event: event, data: dataLines.joined(separator: "\n"), id: id)
    }
}
