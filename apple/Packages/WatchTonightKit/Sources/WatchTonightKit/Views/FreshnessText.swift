import SwiftUI

/// "Updated 2h ago" / "Updating…" / "Offline · cached 2h ago" / "Couldn't refresh · Retry" (tappable).
/// Re-evaluates every minute; "Just now" under 60 s (D6, UI-SPEC §4).
public struct FreshnessText: View {
    public enum Kind: Sendable {
        /// Last successful `GET /shows` ("Updated …").
        case updated
        /// Newest show activity from the payload ("Shows changed …").
        case showsChanged
    }

    private let store: ShowStore
    private let kind: Kind
    private let lineLimit: Int?

    public init(store: ShowStore, kind: Kind = .updated) {
        self.init(store: store, kind: kind, lineLimit: 1)
    }

    // ADDED(mac-polish): narrow sidebars (macOS tab sidebar footer) need the line to wrap instead of truncating.
    public init(store: ShowStore, kind: Kind = .updated, lineLimit: Int?) {
        self.store = store
        self.kind = kind
        self.lineLimit = lineLimit
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            content(now: context.date)
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        if store.refreshing == .manual {
            label(Text("Updating…"), symbol: nil)
        } else if !store.isOnline {
            if let date = store.lastRefreshedAt {
                label(Text("Offline · cached \(relative(date, now: now))"), symbol: "wifi.slash")
            } else {
                label(Text("Offline"), symbol: "wifi.slash")
            }
        } else if store.lastError?.kind == .refresh {
            Button {
                Task { await store.refresh(.manual) }
            } label: {
                label(Text("Couldn't refresh · Retry"), symbol: "exclamationmark.triangle")
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Couldn't refresh"))
            .accessibilityHint(Text("Retries now"))
        } else if let date = anchorDate {
            label(prefixed(relative(date, now: now)), symbol: store.isDataStale && kind == .showsChanged ? "exclamationmark.triangle" : nil)
        } else {
            label(Text("Not updated yet"), symbol: nil)
        }
    }

    private var anchorDate: Date? {
        switch kind {
        case .updated: store.lastRefreshedAt
        case .showsChanged: store.newestActivity
        }
    }

    private func prefixed(_ relative: Text) -> Text {
        switch kind {
        case .updated: Text("Updated \(relative)")
        case .showsChanged: Text("Shows changed \(relative)")
        }
    }

    private func relative(_ date: Date, now: Date) -> Text {
        if now.timeIntervalSince(date) < RelativeDate.justNowThreshold {
            return Text("just now")
        }
        return Text(date, format: .relative(presentation: .named))
    }

    @ViewBuilder
    private func label(_ text: Text, symbol: String?) -> some View {
        HStack(spacing: WTSpacing.xs) {
            if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
            text.monospacedDigit().contentTransition(.numericText())
        }
        .font(WTFont.meta)
        .foregroundStyle(.secondary)
        .lineLimit(lineLimit)
    }
}
