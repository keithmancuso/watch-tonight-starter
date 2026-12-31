import Foundation

public enum ChatError: Error, Sendable, LocalizedError, Equatable {
    /// Non-2xx response; `body` is a short message extracted from the response (JSON `error` field or the first line
    /// of a `text/plain` body), nil for HTML and other bodies.
    case http(Int, body: String?)
    /// 2xx but not `text/event-stream`.
    case notEventStream(contentType: String?)
    case transport(String)
    case malformedChunk(String)
    /// An `{"type":"error"}` chunk from the server.
    case server(errorText: String)
    case cancelled
    /// Chat is switched off or no web app URL is configured.
    case disabled

    public var errorDescription: String? {
        switch self {
        case .http(let code, let body):
            if let body, !body.isEmpty { return "Server returned \(code): \(body)" }
            return "Server returned \(code)"
        case .notEventStream(let contentType):
            return "Unexpected response type\(contentType.map { " (\($0))" } ?? "")"
        case .transport(let description):
            return description
        case .malformedChunk(let description):
            return "Couldn't read the reply: \(description)"
        case .server(let errorText):
            return errorText
        case .cancelled:
            return "Stopped"
        case .disabled:
            return "Chat is turned off"
        }
    }

    /// Maps URLSession failures; other errors become `.transport(localizedDescription)`.
    public init(transportError error: any Error) {
        if let chatError = error as? ChatError {
            self = chatError
        } else if error is CancellationError {
            self = .cancelled
        } else if let urlError = error as? URLError {
            switch urlError.code {
            case .cancelled: self = .cancelled
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                self = .transport("You're offline")
            default: self = .transport(urlError.localizedDescription)
            }
        } else {
            self = .transport(error.localizedDescription)
        }
    }
}
