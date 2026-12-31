import SwiftUI
import WatchTonightKit

/// One Home tray: a tappable "Title ›" header that pushes the full list, over a paged horizontal row of
/// `TrayCardView`s sized to 2/5 of the width so about two and a half cards share the viewport (Apple TV app
/// style).
struct ShowTray: View {
    let list: HomeList
    let shows: [Show]

    @Environment(\.zoomNamespace) private var zoomNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Card width = `widthSpan / widthDenominator` of the scroll view's width.
    static let widthDenominator = 5
    static let widthSpan = 2
    /// Artwork 16:9 plus the two-line caption (≈ 46 pt at a 150 pt card width).
    static let cardAspect: CGFloat = 16 / 13.9

    var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.md) {
            NavigationLink(value: StackRoute.list(list)) {
                ShowTrayHeader(list: list, isLink: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: list.title))
            .accessibilityHint(Text("Shows the full list"))

            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: WTSpacing.md) {
                    ForEach(shows) { show in
                        TrayCardView(show: show, list: list, sequence: shows, namespace: zoomNamespace)
                            .containerRelativeFrame(.horizontal, count: Self.widthDenominator, span: Self.widthSpan, spacing: WTSpacing.md)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, WTSpacing.lg)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .animation(WTMotion.resolved(WTMotion.layout, reduceMotion: reduceMotion), value: shows.map(\.id))
        }
    }
}

/// "Continue Watching ›" — title2 bold with a trailing chevron when it links somewhere.
struct ShowTrayHeader: View {
    let list: HomeList
    var isLink: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: WTSpacing.xs) {
            Text(verbatim: list.title)
                .font(.title2.bold())
                .foregroundStyle(.primary)
            if isLink {
                Image(systemName: "chevron.right")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, WTSpacing.lg)
        .contentShape(Rectangle())
    }
}
