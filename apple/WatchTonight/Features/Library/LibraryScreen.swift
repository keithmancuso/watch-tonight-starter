import SwiftUI
import WatchTonightKit

/// Shared body of the Watching and Next tabs (UI-SPEC §6.1): primary grid, optional secondary section with a
/// `SectionHeader`, `FooterStatus`; placeholders / empty / error states per §11.
struct LibraryScreen: View {
    let tab: AppTab
    let primary: [Show]
    let secondary: [Show]
    let secondaryTitle: LocalizedStringKey
    let secondarySymbol: String
    let emptyKind: EmptyState.Kind

    @Environment(ShowStore.self) private var store
    @State private var showsSettings = false

    private var sequence: [Show] { primary + secondary }
    private var hasContent: Bool { !primary.isEmpty || !secondary.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch store.phase {
                case .idle, .loadingInitial:
                    if store.shows.isEmpty { PlaceholderGrid() } else { content }
                case .failedInitial(let error):
                    if store.shows.isEmpty {
                        EmptyState(kind: .error(message: error.errorDescription ?? ""),
                                   primary: { Task { await store.refresh(.manual) } },
                                   secondary: { showsSettings = true })
                            .frame(maxWidth: .infinity, minHeight: 320)
                    } else {
                        content
                    }
                case .loaded:
                    content
                }
                FooterStatus()
            }
            .padding(.horizontal, WTSpacing.lg)
            .padding(.top, WTSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .refreshable { await store.refresh(.manual) }
        .wtSoftEdge(.top)
        .navigationTitle(tab.title)
        .modifier(LibraryTitleMode())
        .modifier(TabSubtitle(tab: tab))
        .toolbar { PlatformToolbarItems(context: ToolbarContext(tab: tab)) }
        .sheet(isPresented: $showsSettings) {
            NavigationStack { SettingsScreen() }
                .presentationSizing(.form)
        }
    }

    @ViewBuilder
    private var content: some View {
        if hasContent {
            if !primary.isEmpty {
                ShowGridView(shows: primary, sequence: sequence)
            }
            if !secondary.isEmpty {
                SectionHeader(title: secondaryTitle, systemImage: secondarySymbol, count: secondary.count, isFirst: primary.isEmpty)
                ShowGridView(shows: secondary, sequence: sequence)
            }
        } else {
            EmptyState(kind: emptyKind)      // `.nothingWatching`'s "Switch watcher" action is tvOS-only
                .frame(maxWidth: .infinity, minHeight: 320)
        }
    }
}
