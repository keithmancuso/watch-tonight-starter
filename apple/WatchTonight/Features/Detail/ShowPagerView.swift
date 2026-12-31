import SwiftUI
import WatchTonightKit

/// How the pager is hosted — decides where the Close affordance lives (UI-SPEC §6.5).
enum DetailPresentationStyle {
    /// iPhone `fullScreenCover`: close button inside the hero, no navigation bar.
    case cover
    /// iPad/visionOS sheet: own `NavigationStack` with a cancellation-action Close.
    case sheet
    /// Pushed into an existing stack (macOS): system back button.
    case pushed
}

/// Horizontal pager over a detail sequence (UI-SPEC §6.5): paging `ScrollView` + `LazyHStack`, `scrollPosition(id:)`.
/// Only the current page ±1 keep their chat section alive. Keys: ←/→ page, Esc dismiss. A key-focused composer
/// consumes those keys itself (`ChatInputBar` returns `.handled`), so the pager must NOT read `chatActions` here:
/// reading a focused value published by a descendant re-renders the pager on every composer render, which
/// re-renders the composer, which republishes — an infinite update loop that froze the app.
struct ShowPagerView: View {
    let list: [Show.ID]
    var presentation: DetailPresentationStyle = .sheet
    var onPageChange: ((Show.ID) -> Void)? = nil

    @State private var currentID: Show.ID?
    @Environment(ShowStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(list: [Show.ID], initialID: Show.ID, presentation: DetailPresentationStyle = .sheet, onPageChange: ((Show.ID) -> Void)? = nil) {
        self.list = list.isEmpty ? [initialID] : list
        self.presentation = presentation
        self.onPageChange = onPageChange
        _currentID = State(initialValue: initialID)
    }

    private var currentIndex: Int? { currentID.flatMap { list.firstIndex(of: $0) } }
    private var canGoPrevious: Bool { (currentIndex ?? 0) > 0 }
    private var canGoNext: Bool { (currentIndex ?? list.count) < list.count - 1 }

    var body: some View {
        switch presentation {
        case .sheet:
            NavigationStack {
                pager
                    .navigationTitle(store.show(withID: currentID ?? "")?.title ?? "")
                    .toolbarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close", systemImage: "xmark") { dismiss() }
                        }
                    }
            }
        case .cover, .pushed:
            pager
        }
    }

    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element) { index, id in
                    page(id: id, index: index)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $currentID)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { handleKey { previous() } }
        .onKeyPress(.rightArrow) { handleKey { next() } }
        .onKeyPress(.escape) { handleKey { dismiss() } }
        .focusedSceneValue(\.detailNavigation, DetailNavigationActions(
            previous: canGoPrevious ? { previous() } : nil,
            next: canGoNext ? { next() } : nil
        ))
        .focusedSceneValue(\.focusedShow, focusedShow)
        .onChange(of: currentID) { _, id in
            if let id { onPageChange?(id) }
        }
        .accessibilityLabel(Text("Show details"))
        .accessibilityValue(Text("\((currentIndex ?? 0) + 1) of \(list.count)"))
    }

    @ViewBuilder
    private func page(id: Show.ID, index: Int) -> some View {
        if let show = store.show(withID: id) {
            let distance = abs(index - (currentIndex ?? index))
            ShowDetailView(
                show: show,
                presentation: presentation,
                navigation: DetailNavigationActions(previous: canGoPrevious ? { previous() } : nil,
                                                    next: canGoNext ? { next() } : nil),
                isActive: distance <= 1
            )
            .id(id)
        } else {
            ContentUnavailableView("Show removed", systemImage: "tv",
                                   description: Text("This show is no longer in your list."))
                .id(id)
        }
    }

    private var focusedShow: FocusedShowContext? {
        guard let show = store.show(withID: currentID ?? "") else { return nil }
        return FocusedShowContext(show: show, open: {})
    }

    private func handleKey(_ action: () -> Void) -> KeyPress.Result {
        action()
        return .handled
    }

    private func previous() {
        guard let index = currentIndex, index > 0 else { return }
        move(to: list[index - 1])
    }

    private func next() {
        guard let index = currentIndex, index < list.count - 1 else { return }
        move(to: list[index + 1])
    }

    private func move(to id: Show.ID) {
        withAnimation(WTMotion.resolved(WTMotion.layout, reduceMotion: reduceMotion, isTranslation: true)) {
            currentID = id
        }
    }
}
