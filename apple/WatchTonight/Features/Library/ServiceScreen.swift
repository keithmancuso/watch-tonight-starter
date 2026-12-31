import SwiftUI
import WatchTonightKit

/// One streaming service's shows for the current watcher, grouped by status (UI-SPEC §6.4). Reached from the
/// iPad/Mac sidebar "Services" section. Filtering goes through `ShowLists.filtered(query:services:)`.
struct ServiceScreen: View {
    let service: StreamingService

    @Environment(ShowStore.self) private var store

    private var lists: ShowLists { store.lists.filtered(query: "", services: [service.rawID]) }

    private var groups: [(status: ShowStatus, shows: [Show])] {
        let lists = lists
        return [
            (.watching, lists.watching), (.waitingForNextEpisode, lists.waitingForNextEpisode),
            (.upNext, lists.upNext), (.waitingForNextSeason, lists.waitingForNextSeason),
            (.recommended, lists.recommended), (.completed, lists.completed),
            (.abandoned, lists.abandoned), (.notInterested, lists.notInterested),
        ].filter { !$0.1.isEmpty }
    }

    var body: some View {
        let groups = groups
        let sequence = groups.flatMap(\.shows)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if groups.isEmpty {
                    ContentUnavailableView {
                        Label(service.displayName, systemImage: "tv")
                    } description: {
                        Text("No \(service.displayName) shows for \(store.selectedWatcher.displayName).")
                    }
                    .frame(maxWidth: .infinity, minHeight: 320)
                } else {
                    ForEach(Array(groups.enumerated()), id: \.element.status) { index, group in
                        SectionHeader(title: LocalizedStringKey(group.status.displayName), systemImage: group.status.systemImage,
                                      count: group.shows.count, isFirst: index == 0)
                        ShowGridView(shows: group.shows, sequence: sequence)
                    }
                }
                FooterStatus()
            }
            .padding(.horizontal, WTSpacing.lg)
            .padding(.top, WTSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .refreshable { await store.refresh(.manual) }
        .wtSoftEdge(.top)
        .navigationTitle(service.displayName)
        .modifier(LibraryTitleMode())
        .toolbar { PlatformToolbarItems(context: ToolbarContext(tab: .watching)) }
    }
}
