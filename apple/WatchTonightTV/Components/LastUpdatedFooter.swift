import SwiftUI
import WatchTonightKit

/// Focusable footer: "Shows changed 2h ago · Refresh" / "Refreshing…" / stale glyph / offline (UI-SPEC §9).
struct LastUpdatedFooter: View {
    @Environment(ShowStore.self) private var store

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            Button {
                Task { await store.refresh(.manual) }
            } label: {
                HStack(spacing: WTSpacing.sm) {
                    if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
                    Text(text(now: context.date))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                }
                .font(WTFont.meta)
                .padding(.horizontal, WTSpacing.xl)
                .padding(.vertical, WTSpacing.md)
            }
            .buttonStyle(WTFocusStyle(scale: 1.02, cornerRadius: WTRadius.row))
            .disabled(store.refreshing == .manual)
            .accessibilityLabel(Text(text(now: context.date)))
            .accessibilityHint(Text("Refreshes your shows"))
        }
    }

    private var symbol: String? {
        if !store.isOnline { return "wifi.slash" }
        if store.lastError?.kind == .refresh { return "exclamationmark.triangle" }
        if store.isDataStale { return "exclamationmark.triangle" }
        return "arrow.clockwise"
    }

    private func text(now: Date) -> String {
        if store.refreshing == .manual { return "Refreshing…" }
        if !store.isOnline {
            if let date = store.lastRefreshedAt { return "Offline · cached \(RelativeDate.text(for: date, now: now))" }
            return "Offline"
        }
        if store.lastError?.kind == .refresh { return "Couldn't refresh · Retry" }
        var parts: [String] = []
        if let changed = store.newestActivity { parts.append("Shows changed \(RelativeDate.text(for: changed, now: now))") }
        if store.isDataStale { parts.append("Scrape data may be out of date") }
        parts.append("Refresh")
        return parts.joined(separator: " · ")
    }
}
