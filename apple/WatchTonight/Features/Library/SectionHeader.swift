import SwiftUI
import WatchTonightKit

/// "Waiting for Next Episode · 3" style header (UI-SPEC §4): `Label` `.headline` secondary + monospaced count,
/// `.isHeader` trait, hairline above when not first. SF Symbols replace the web's emoji.
struct SectionHeader: View {
    let title: LocalizedStringKey
    let systemImage: String
    let count: Int
    var isFirst = false

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.md) {
            if !isFirst {
                Divider()
            }
            HStack(alignment: .firstTextBaseline, spacing: WTSpacing.sm) {
                Label(title, systemImage: systemImage)
                    .font(WTFont.sectionHeader)
                    .foregroundStyle(.secondary)
                Text("\(count)")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
                    .contentTransition(.numericText())
                Spacer(minLength: 0)
            }
        }
        .padding(.top, isFirst ? 0 : WTSpacing.xl)
        .padding(.bottom, WTSpacing.md)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text("\(count) shows"))
    }
}
