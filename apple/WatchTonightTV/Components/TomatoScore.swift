import SwiftUI

/// "🍅 92%": the Rotten Tomatoes Tomatometer on every show tile.
/// Draws nothing when there is no score.
struct TomatoScore: View {
    let percent: Int?

    var body: some View {
        if let percent {
            Text(verbatim: "🍅 \(percent)%")
                .font(.caption.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                .fixedSize()
                .accessibilityLabel(Text("\(percent) percent on Rotten Tomatoes"))
        }
    }
}
