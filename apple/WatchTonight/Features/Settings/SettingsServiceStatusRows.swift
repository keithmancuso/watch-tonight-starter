import SwiftUI
import WatchTonightKit

/// Per-service last-scrape rows as a Form disclosure (only when `ShowStore.serviceMetaIsUsable`, D5). Distinct from the
/// Library popover `ServiceStatusList`.
struct SettingsServiceStatusRows: View {
    let records: [ServiceMetaRecord]

    var body: some View {
        DisclosureGroup("Service status") {
            ForEach(records) { record in
                HStack(spacing: WTSpacing.sm) {
                    ServiceLabel(service: record.streamingService)
                    Spacer()
                    if record.isError {
                        Label("Needs attention", systemImage: "exclamationmark.triangle.fill")
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(WTColor.negative)
                    } else if let date = record.lastScrapedDate {
                        Text(date, format: .relative(presentation: .named))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .font(.footnote)
                .accessibilityElement(children: .combine)
            }
        }
    }
}
