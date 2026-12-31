import SwiftUI
import WatchTonightKit

/// Show detail (UI-SPEC §9): a paged carousel of full-bleed cards over the detail sequence, like the Apple TV
/// app's show pages. The current card is centred with its neighbours peeking at both edges; swiping left/right on
/// the artwork, or past the last control in the action row, moves focus into the neighbouring card and the
/// carousel snaps to it. Default focus lands on the current card's "Open in {Service}" button.
struct TVDetailScreen: View {
    let route: TVDetailRoute

    @Environment(ShowStore.self) private var store
    @State private var currentID: Show.ID?
    @State private var deepLinks = TVDeepLinkOpener()
    /// The card whose primary action button has focus; defaulted to the opened show so "Open in …" is selected.
    @FocusState private var focusedPrimary: Show.ID?
    /// The card that contains focus (hero, star, any action); the carousel re-centres on it.
    @FocusState private var focusedCard: Show.ID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(route: TVDetailRoute) {
        self.route = route
        _currentID = State(initialValue: route.current)
    }

    private var list: [Show.ID] { route.list.isEmpty ? [route.current] : route.list }
    private var currentIndex: Int { currentID.flatMap { list.firstIndex(of: $0) } ?? 0 }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: TVLayout.detailCardGap) {
                    ForEach(list, id: \.self) { id in
                        page(id: id)
                            .focused($focusedCard, equals: id)
                            .id(id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $currentID, anchor: .center)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .safeAreaPadding(.horizontal, TVLayout.detailCardInset)
            .onChange(of: focusedCard) { _, id in
                // Focus-driven scrolling only guarantees the focused control is visible; snap the whole card to centre.
                guard let id else { return }
                withAnimation(TVMotion.resolved(TVMotion.listDiff, reduceMotion: reduceMotion, isTranslation: true)) {
                    proxy.scrollTo(id, anchor: .center)
                }
                currentID = id
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .defaultFocus($focusedPrimary, route.current)
        .tvDeepLinkFailureDialog(deepLinks)
        .accessibilityLabel(Text("Show details"))
        .accessibilityValue(Text("\(currentIndex + 1) of \(list.count)"))
    }

    @ViewBuilder
    private func page(id: Show.ID) -> some View {
        if let show = store.show(withID: id) {
            TVDetailCard(show: show, deepLinks: deepLinks, primaryFocus: $focusedPrimary)
        } else {
            ContentUnavailableView("Show not found", systemImage: "tv",
                                   description: Text("It may have been removed since the last refresh."))
                .frame(width: TVLayout.detailCardWidth, height: TVLayout.detailCardHeight)
                .background(WTColor.card, in: RoundedRectangle(cornerRadius: TVLayout.detailCardRadius, style: .continuous))
        }
    }
}
