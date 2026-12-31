import Foundation

public enum APIError: Error, Sendable, LocalizedError, Equatable {
    case invalidBaseURL(String)
    case offline
    case cancelled
    case notFound
    case transport(code: Int, description: String)
    /// `message` is the body's `error` string when present (D4), else nil → UI shows "Couldn't save change".
    case httpStatus(Int, message: String?)
    case decoding(description: String, snippet: String)

    public var errorDescription: String? {
        switch self {
        case .invalidBaseURL(let raw): "Invalid API URL “\(raw)”."
        case .offline: "You're offline."
        case .cancelled: "Cancelled."
        case .notFound: "Not found (404)."
        case .transport(_, let description): description
        case .httpStatus(let code, let message): message ?? "Server error (HTTP \(code))."
        case .decoding: "Couldn't read the server response."      // details go to `Log.decoding`, never to users
        }
    }

    public var isRetryable: Bool {
        switch self {
        case .offline, .transport: true
        case .httpStatus(let code, _): code == 408 || code == 429 || code >= 500
        case .invalidBaseURL, .cancelled, .notFound, .decoding: false
        }
    }

    /// Maps a thrown `URLError`/other transport error.
    public init(transportError error: any Error) {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
                self = .offline
            case .cancelled:
                self = .cancelled
            default:
                self = .transport(code: urlError.code.rawValue, description: urlError.localizedDescription)
            }
        } else if error is CancellationError {
            self = .cancelled
        } else {
            self = .transport(code: (error as NSError).code, description: error.localizedDescription)
        }
    }
}
