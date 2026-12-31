import SwiftUI
import WatchTonightKit

/// Adaptive card grid (UI-SPEC §4): `LazyVGrid` inside the screen's `ScrollView`; columns by width class and
/// `AppSettings.cardSize`; accessibility text sizes switch to a single-column `ShowRowView` list.
struct ShowGridView: View {
    let shows: [Show]
    /// Detail paging order for cards in this grid (defaults to `shows`).
    var sequence: [Show]? = nil

    @Environment(AppSettings.self) private var settings
    @Environment(ShowStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.zoomNamespace) private var zoomNamespace
    @Environment(\.openDetail) private var openDetail
    @State private var selection: Show.ID?

    private var pagingSequence: [Show] { sequence ?? shows }

    private var columns: [GridItem] {
        let range = Self.cardWidthRange(sizeClass: sizeClass, cardSize: settings.cardSize)
        return [GridItem(.adaptive(minimum: range.lowerBound, maximum: range.upperBound), spacing: WTSpacing.gridGutter, alignment: .top)]
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                LazyVStack(spacing: WTSpacing.md) {
                    ForEach(shows) { show in
                        ShowRowView(show: show, sequence: pagingSequence)
                    }
                }
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: WTSpacing.gridGutter) {
                    ForEach(shows) { show in
                        ShowCardView(show: show, context: ShowCardContext(sequence: pagingSequence, namespace: zoomNamespace))
                            .overlay {
                                if selection == show.id {
                                    RoundedRectangle(cornerRadius: WTRadius.card + 3, style: .continuous)
                                        .strokeBorder(Color.accentColor, lineWidth: 2)
                                        .padding(-3)
                                        .allowsHitTesting(false)
                                }
                            }
                    }
                }
            }
        }
        .animation(WTMotion.resolved(WTMotion.layout, reduceMotion: reduceMotion), value: shows.map(\.id))
        .modifier(PlatformGridBehavior(selection: $selection, shows: shows) { show in
            openDetail(show, in: pagingSequence)
        })
        .focusedSceneValue(\.gridSelection, selection)
        .focusedSceneValue(\.focusedShow, focusedShow)
    }

    private var focusedShow: FocusedShowContext? {
        guard let selection, let show = store.show(withID: selection) else { return nil }
        return FocusedShowContext(show: show) { openDetail(show, in: pagingSequence) }
    }

    /// Compact `(136, 220)`, regular `(184, 264)`, card-size minimum 176/216/272 (UI-SPEC §4).
    static func cardWidthRange(sizeClass: UserInterfaceSizeClass?, cardSize: AppSettings.CardSize) -> ClosedRange<CGFloat> {
        if sizeClass == .compact { return 136...220 }
        switch cardSize {
        case .small: return 176...240
        case .medium: return 216...280
        case .large: return 272...340
        }
    }
}
