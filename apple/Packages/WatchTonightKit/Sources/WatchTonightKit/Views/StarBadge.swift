import SwiftUI

/// Star toggle overlay (UI-SPEC §4.1). Callers only render it for star-eligible shows; there is no cap.
public struct StarBadge: View {
    public enum Request: Sendable, Hashable {
        case star, unstar
    }

    private let isStarred: Bool
    private let isUpdating: Bool
    private let size: CGFloat
    private let action: (Request) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(isStarred: Bool, isUpdating: Bool, size: CGFloat = 28, action: @escaping (Request) -> Void) {
        self.isStarred = isStarred
        self.isUpdating = isUpdating
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button {
            action(isStarred ? .unstar : .star)
        } label: {
            Image(systemName: isStarred ? "star.fill" : "star")
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(isStarred ? AnyShapeStyle(WTColor.star) : AnyShapeStyle(Color.white.opacity(0.75)))
                .frame(width: size, height: size)
                .background(Color.black.opacity(0.45), in: Circle())
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.pulse, isActive: isUpdating && !reduceMotion)
                .environment(\.colorScheme, .dark)
        }
        .buttonStyle(.plain)
        .disabled(isUpdating)
        .accessibilityLabel(Text(isStarred ? "Starred" : "Star"))
        .accessibilityValue(Text(isUpdating ? "Updating" : ""))
        .accessibilityHint(Text(isStarred ? "Removes the star" : "Stars this show"))
    }
}
