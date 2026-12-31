import SwiftUI
import WatchTonightKit

/// "Waiting for Next Episode  12" — `Label` `.headline` secondary + monospaced count; header trait.
struct SectionHeader: View {
    let title: LocalizedStringKey
    let systemImage: String
    let count: Int
    var showsDivider = true

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.lg) {
            if showsDivider { Divider() }
            HStack(alignment: .firstTextBaseline, spacing: WTSpacing.md) {
                Label(title, systemImage: systemImage)
                    .font(WTFont.sectionHeader)
                    .foregroundStyle(.secondary)
                Text(count, format: .number)
                    .font(WTFont.sectionHeader)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
                    .contentTransition(.numericText())
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
