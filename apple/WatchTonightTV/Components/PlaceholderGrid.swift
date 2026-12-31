import SwiftUI
import WatchTonightKit

/// Cold-start placeholders (UI-SPEC §11): 8 redacted cards or 8 rows; one "Loading shows" label for VoiceOver.
struct PlaceholderGrid: View {
    enum Style { case cards, rows }
    var style: Style = .cards

    private let columns = Array(repeating: GridItem(.fixed(TVLayout.cardWidth), spacing: TVLayout.gridGutter),
                                count: TVLayout.gridColumns)

    var body: some View {
        Group {
            switch style {
            case .cards:
                LazyVGrid(columns: columns, alignment: .leading, spacing: TVLayout.gridRowGap) {
                    ForEach(0..<8, id: \.self) { _ in
                        PlaceholderCard(style: .card).frame(width: TVLayout.cardWidth)
                    }
                }
            case .rows:
                VStack(alignment: .leading, spacing: TVLayout.doneRowGap) {
                    ForEach(0..<8, id: \.self) { _ in
                        PlaceholderCard(style: .row).frame(width: TVLayout.doneRowWidth, height: TVLayout.doneRowHeight)
                    }
                }
            }
        }
        .accessibilityHidden(true)
        .overlay {
            Text("Loading shows")
                .opacity(0)
                .accessibilityHidden(false)
                .accessibilityLabel(Text("Loading shows"))
        }
    }
}
