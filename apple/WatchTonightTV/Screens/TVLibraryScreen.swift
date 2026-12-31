import SwiftUI
import WatchTonightKit

/// Watching / Next (UI-SPEC §6.1 on tvOS): primary grid, secondary section with header, footer; detail push.
struct TVLibraryScreen: View {
    let tab: ListTab
    @Environment(ShowStore.self) private var store
    @Environment(TVNavigation.self) private var navigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var detail: TVDetailRoute?
    @Namespace private var zoom

    private var tvTab: TVTab { TVTab(listTab: tab) }
    private var sections: [[Show]] { store.lists.sections(for: tab) }
    private var primary: [Show] { sections.first ?? [] }
    private var secondary: [Show] { sections.count > 1 ? sections[1] : [] }
    private var secondaryHeader: (title: LocalizedStringKey, symbol: String) {
        tab == .watching ? ("Waiting for Next Episode", "hourglass") : ("Waiting for Next Season", "clock")
    }

    var body: some View {
        content
            .tvDetailCover($detail, zoom: zoom)
            .onChange(of: navigation.detailGeneration, initial: true) { _, _ in
                if let route = navigation.consumePendingDetail(for: tvTab) { detail = route }
            }
    }

    @ViewBuilder
    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: TVLayout.gridRowGap) {
                if !store.phase.isLoaded, !store.isShowingCachedSnapshot {
                    loadingOrError
                } else if primary.isEmpty, secondary.isEmpty {
                    emptyState
                } else {
                    if !primary.isEmpty {
                        ShowGrid(shows: primary, detailSequence: primary + secondary, namespace: zoom, onSelect: open)
                    }
                    if !secondary.isEmpty {
                        SectionHeader(title: secondaryHeader.title, systemImage: secondaryHeader.symbol,
                                      count: secondary.count, showsDivider: !primary.isEmpty)
                        ShowGrid(shows: secondary, detailSequence: primary + secondary, showsSubtitles: true,
                                 namespace: zoom, onSelect: open)
                    }
                    LastUpdatedFooter()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, TVLayout.safeHorizontal)
            .padding(.top, TVLayout.contentTopClearance)
            .padding(.bottom, TVLayout.safeVertical)
            .animation(TVMotion.listDiff, value: (primary + secondary).map(\.id))
        }
        .wtSoftEdge(.top)
    }

    @ViewBuilder
    private var loadingOrError: some View {
        if case .failedInitial(let error) = store.phase {
            EmptyState(kind: .error(message: error.errorDescription ?? ""),
                       primary: { Task { await store.refresh(.manual) } },
                       secondary: { navigation.selectedTab = .profile })
                .frame(maxWidth: .infinity, minHeight: 600)
        } else {
            PlaceholderGrid(style: .cards)
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        switch tab {
        case .next:
            EmptyState(kind: .nothingQueued)
                .frame(maxWidth: .infinity, minHeight: 600)
        default:
            EmptyState(kind: .nothingWatching, primary: { navigation.selectedTab = .profile })
                .frame(maxWidth: .infinity, minHeight: 600)
        }
    }

    private func open(_ route: TVDetailRoute) {
        detail = route
    }
}
