import SwiftUI

/// "New" pill — yellow background, black text (web parity).
public struct NewEpisodesBadge: View {
    public init() {}

    public var body: some View {
        Text("New")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, WTSpacing.sm - 2)
            .padding(.vertical, WTSpacing.xxs)
            .background(WTColor.newBadge, in: Capsule())
            .foregroundStyle(WTColor.newBadgeText)
            .accessibilityLabel(Text("New episodes"))
    }
}
