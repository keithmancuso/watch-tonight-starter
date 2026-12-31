import SwiftUI

/// Empty/error states with the UI-SPEC §11 copy table. Actions render only when a handler is supplied.
public struct EmptyState: View {
    public enum Kind: Hashable, Sendable {
        case nothingWatching
        case nothingQueued
        case nothingToWatch
        case nothingDone
        case noSearchResults(String)
        case noFilterMatches
        case error(message: String)
    }

    private let kind: Kind
    private let primary: (() -> Void)?
    private let secondary: (() -> Void)?

    public init(kind: Kind, primary: (() -> Void)? = nil, secondary: (() -> Void)? = nil) {
        self.kind = kind
        self.primary = primary
        self.secondary = secondary
    }

    public var body: some View {
        switch kind {
        case .noSearchResults(let text):
            ContentUnavailableView.search(text: text)
        default:
            ContentUnavailableView {
                Label(copy.title, systemImage: copy.symbol)
            } description: {
                Text(copy.description)
            } actions: {
                if let primary, let title = copy.primaryTitle {
                    Button(title, action: primary)
                        .buttonStyle(.borderedProminent)
                        .accessibilityHint(Text(copy.title))
                }
                if let secondary, let title = copy.secondaryTitle {
                    Button(title, action: secondary)
                        .buttonStyle(.bordered)
                }
            }
        }
    }

    struct Copy {
        var title: String
        var symbol: String
        var description: String
        var primaryTitle: String?
        var secondaryTitle: String?
    }

    var copy: Copy { Self.copy(for: kind) }

    static func copy(for kind: Kind) -> Copy {
        switch kind {
        case .nothingWatching:
            Copy(title: "Nothing in progress", symbol: "play.circle",
                 description: "Shows you start on any service appear here after the next check.",
                 primaryTitle: "Switch watcher")
        case .nothingQueued:
            Copy(title: "Nothing queued", symbol: "text.badge.plus",
                 description: "Set a show to Up Next and it will wait for you here.")
        case .nothingToWatch:
            Copy(title: "Nothing to watch yet", symbol: "tv",
                 description: "Shows you start on any service appear here after the next check, and anything you queue lands in Up Next.")
        case .nothingDone:
            Copy(title: "Nothing finished yet", symbol: "checkmark.circle",
                 description: "Completed, abandoned, and skipped shows collect here.")
        case .noSearchResults(let text):
            Copy(title: "No Results for \u{201C}\(text)\u{201D}", symbol: "magnifyingglass",
                 description: "Check the spelling or try a new search.")
        case .noFilterMatches:
            Copy(title: "No shows match your filters", symbol: "line.3.horizontal.decrease.circle",
                 description: "Try clearing a filter or two.", primaryTitle: "Clear Filters")
        case .error(let message):
            Copy(title: "Can't reach Watch Tonight", symbol: "exclamationmark.triangle",
                 description: "\(message.isEmpty ? "" : message + " ")Check the API URL in Settings.",
                 primaryTitle: "Retry", secondaryTitle: "Open Settings")
        }
    }
}
