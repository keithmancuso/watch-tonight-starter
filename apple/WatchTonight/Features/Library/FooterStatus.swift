import SwiftUI
import WatchTonightKit

/// List footer (UI-SPEC §6.1): "Shows changed 2h ago · Updated just now", stale warning when `isDataStale`;
/// tap → per-service scrape status popover (only when `serviceMetaIsUsable`, D5).
struct FooterStatus: View {
    @Environment(ShowStore.self) private var store
    @State private var showsServices = false

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.xs) {
            Button {
                showsServices = true
            } label: {
                HStack(spacing: WTSpacing.sm) {
                    FreshnessText(store: store, kind: .showsChanged)
                    Text("·").font(WTFont.meta).foregroundStyle(.tertiary)
                    FreshnessText(store: store, kind: .updated)
                }
            }
            .buttonStyle(.plain)
            .disabled(!store.serviceMetaIsUsable)
            .accessibilityHint(store.serviceMetaIsUsable ? Text("Shows scrape status per service") : Text(""))
            .popover(isPresented: $showsServices) {
                ScrapeStatusPopover()
                    .presentationCompactAdaptation(.popover)
            }
            if store.isDataStale {
                Label("Scrape data may be out of date", systemImage: "exclamationmark.triangle")
                    .font(WTFont.meta)
                    .foregroundStyle(.secondary)
            }
            if store.lists.excludedUnknownCount > 0 {
                Text("\(store.lists.excludedUnknownCount) shows hidden (unknown status)")
                    .font(WTFont.meta)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, WTSpacing.xxl)
        .padding(.bottom, WTSpacing.lg)
    }
}

/// Per-service "last scraped" rows from `/service-meta` (advisory; shown only when usable).
struct ScrapeStatusPopover: View {
    @Environment(ShowStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.sm) {
            Text("Service status")
                .font(.headline)
            ForEach(store.serviceMeta) { record in
                HStack(spacing: WTSpacing.sm) {
                    ServiceLabel(service: StreamingService(rawID: record.service))
                    Spacer(minLength: WTSpacing.lg)
                    if let date = record.lastScrapedDate {
                        Text(date, format: .relative(presentation: .named))
                            .font(WTFont.meta)
                            .foregroundStyle(record.isError ? AnyShapeStyle(WTColor.negative) : AnyShapeStyle(.secondary))
                    }
                    if record.isError {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(WTColor.negative)
                            .accessibilityLabel(Text("Error"))
                    }
                }
            }
        }
        .padding()
        .frame(minWidth: 260)
    }
}
