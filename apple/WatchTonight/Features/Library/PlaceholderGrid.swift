import SwiftUI
import WatchTonightKit

/// Cold-start placeholders (UI-SPEC §11): redacted cards (6 compact / 10 regular) or 8 rows, hidden from
/// VoiceOver behind a single "Loading shows" label.
struct PlaceholderGrid: View {
    var style: PlaceholderCard.Style = .card

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(AppSettings.self) private var settings

    private var count: Int {
        switch style {
        case .card: sizeClass == .compact ? 6 : 10
        case .row: 8
        }
    }

    var body: some View {
        Group {
            switch style {
            case .card:
                let range = ShowGridView.cardWidthRange(sizeClass: sizeClass, cardSize: settings.cardSize)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: range.lowerBound, maximum: range.upperBound), spacing: WTSpacing.gridGutter)], spacing: WTSpacing.gridGutter) {
                    ForEach(0..<count, id: \.self) { _ in PlaceholderCard(style: .card) }
                }
            case .row:
                VStack(spacing: WTSpacing.md) {
                    ForEach(0..<count, id: \.self) { _ in PlaceholderCard(style: .row) }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Loading shows"))
    }
}
