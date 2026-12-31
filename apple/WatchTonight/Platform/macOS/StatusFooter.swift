import SwiftUI
import WatchTonightKit

/// Sidebar footer (UI-SPEC §8): freshness, offline state, stale-scrape hint and the last mutation failure with a
/// Retry action. Glyph + phrase, never color-only (D10: no timers, the line stays until the store clears it).
struct StatusFooter: View {
    @Environment(ShowStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.xs) {
            FreshnessText(store: store, kind: .showsChanged, lineLimit: 2)
            FreshnessText(store: store, kind: .updated, lineLimit: 2)
            if store.isDataStale {
                Label("Scrape data may be out of date", systemImage: "exclamationmark.triangle")
                    .font(WTFont.meta)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            if let error = store.lastError, error.kind != .refresh {
                errorLine(error)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, WTSpacing.sm)
        .padding(.vertical, WTSpacing.sm)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Status"))
    }

    @ViewBuilder
    private func errorLine(_ error: StoreError) -> some View {
        if let retry = error.retry {
            Button {
                Task { await store.retry(retry) }
            } label: {
                Label {
                    Text("\(error.message) · Retry")
                } icon: {
                    Image(systemName: error.kind == .offline ? "wifi.slash" : "exclamationmark.triangle")
                }
            }
            .buttonStyle(.plain)
            .font(WTFont.meta)
            .foregroundStyle(.secondary)
            .lineLimit(3)
            .multilineTextAlignment(.leading)
            .help(Text("Retries the failed change"))
            .accessibilityLabel(Text(error.message))
            .accessibilityHint(Text("Retries the failed change"))
        } else {
            Label(error.message, systemImage: error.kind == .offline ? "wifi.slash" : "exclamationmark.triangle")
                .font(WTFont.meta)
                .foregroundStyle(.secondary)
                .lineLimit(3)
        }
    }
}
