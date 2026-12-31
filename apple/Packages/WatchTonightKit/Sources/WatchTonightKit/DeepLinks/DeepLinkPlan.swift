import Foundation

/// Ordered candidates plus what to offer when every candidate is refused (D31).
public struct DeepLinkPlan: Hashable, Sendable {
    /// Tried in order by `DeepLinkOpener`.
    public var candidates: [URL]
    public var fallback: Fallback
    /// "Open in Netflix" / "Open Paramount+" (when `opensShowDirectly == false`) / "Watch Trailer".
    public var label: String
    /// False when the best we can do is open the app or a search page rather than the show itself.
    public var opensShowDirectly: Bool
    public var service: StreamingService

    public enum Fallback: Hashable, Sendable {
        case web(URL)
        case searchInApp(URL)
        case appStore(URL)
        case none

        /// Button copy for the failure `confirmationDialog` (UI-SPEC §11).
        public var actionTitle: String? {
            switch self {
            case .web: "Open website"
            case .searchInApp: "Search in app"
            case .appStore: "Get the app"
            case .none: nil
            }
        }

        public var url: URL? {
            switch self {
            case .web(let url), .searchInApp(let url), .appStore(let url): url
            case .none: nil
            }
        }
    }

    public init(candidates: [URL], fallback: Fallback, label: String, opensShowDirectly: Bool, service: StreamingService) {
        self.candidates = candidates
        self.fallback = fallback
        self.label = label
        self.opensShowDirectly = opensShowDirectly
        self.service = service
    }

    /// First https candidate (macOS opens only web URLs; custom schemes are never attempted there).
    public var firstWebCandidate: URL? {
        candidates.first { $0.scheme?.lowercased() == "https" || $0.scheme?.lowercased() == "http" }
    }

    /// "Open in {App}" when the show opens directly, otherwise "Open {App}".
    public static func label(for service: StreamingService, opensShowDirectly: Bool) -> String {
        opensShowDirectly ? "Open in \(service.appName)" : "Open \(service.appName)"
    }
}
