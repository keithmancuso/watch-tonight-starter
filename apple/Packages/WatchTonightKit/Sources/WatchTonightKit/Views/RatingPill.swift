import SwiftUI

/// Rotten Tomatoes score pill for recommendation cards (`^RT: (\d+)%`).
public struct RatingPill: View {
    private let percent: Int

    public init(_ percent: Int) { self.percent = max(0, min(100, percent)) }

    private var isFresh: Bool { percent >= 60 }

    public var body: some View {
        HStack(spacing: WTSpacing.xs) {
            Image(systemName: isFresh ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                .foregroundStyle(isFresh ? WTColor.positive : WTColor.negative)
            Text("\(percent)%")
                .font(WTFont.countsCaption.weight(.semibold))
            Text("RT")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .font(.caption.weight(.semibold))
        .padding(.horizontal, WTSpacing.sm)
        .padding(.vertical, WTSpacing.xs)
        .background(WTColor.muted, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(percent) percent on Rotten Tomatoes"))
    }
}
