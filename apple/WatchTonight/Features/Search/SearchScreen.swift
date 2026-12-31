import SwiftUI
import WatchTonightKit

/// `Tab(role: .search)` content (UI-SPEC §6.3): `.searchable` + scopes (current watcher | Everyone), Browse when the
/// query is empty, results grouped by status in `menuOrder`, `ContentUnavailableView.search` on no match.
struct SearchScreen: View {
    enum Scope: Hashable { case watcher, everyone }

    @Environment(ShowStore.self) private var store
    @SceneStorage("search.query") private var query = ""
    @State private var scope: Scope = .everyone
    @State private var services: Set<String> = []

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isBrowsing: Bool { trimmedQuery.isEmpty && services.isEmpty }

    /// Scope → lists. "Everyone" merges one `ShowLists` per watcher (Kit filtering/sorting, concatenated per section).
    private var scopedLists: [ShowLists] {
        switch scope {
        case .watcher: [store.lists]
        case .everyone: Watcher.allCases.map { ShowLists(shows: store.shows, watcher: $0) }
        }
    }

    private var results: SearchResults {
        SearchResults(lists: scopedLists.map { $0.filtered(query: trimmedQuery, services: services) })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if isBrowsing {
                    BrowseSection(lists: scopedLists, services: $services)
                } else {
                    let results = results
                    if results.isEmpty {
                        if trimmedQuery.isEmpty {
                            EmptyState(kind: .noFilterMatches, primary: { services = [] })
                                .frame(maxWidth: .infinity, minHeight: 320)
                        } else {
                            EmptyState(kind: .noSearchResults(trimmedQuery))
                                .frame(maxWidth: .infinity, minHeight: 320)
                        }
                    } else {
                        if !services.isEmpty || trimmedQuery.isEmpty {
                            ServiceChips(selection: $services).padding(.bottom, WTSpacing.md)
                        }
                        ForEach(Array(results.groups.enumerated()), id: \.element.status) { index, group in
                            SectionHeader(title: LocalizedStringKey(group.status.displayName), systemImage: group.status.systemImage,
                                          count: group.shows.count, isFirst: index == 0)
                            LazyVStack(spacing: WTSpacing.sm) {
                                ForEach(group.shows) { show in
                                    ShowRowView(show: show, sequence: results.sequence)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, WTSpacing.lg)
            .padding(.top, WTSpacing.sm)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .wtSoftEdge(.top)
        .navigationTitle(AppTab.search.title)
        .modifier(LibraryTitleMode())
        .searchable(text: $query, prompt: "Search shows")
        .searchScopes($scope) {
            Text(store.selectedWatcher.displayName).tag(Scope.watcher)
            Text("Everyone").tag(Scope.everyone)
        }
        // SPEC-DEVIATION: `.searchToolbarBehavior(.minimize)` is unavailable on macOS (moot on iPhone); omitted.
        .toolbar { PlatformToolbarItems(context: ToolbarContext(tab: .search, allowsRefresh: false)) }
    }
}

/// Search results grouped by status in `ShowStatus.menuOrder`; `sequence` is the detail paging order.
struct SearchResults {
    struct Group {
        var status: ShowStatus
        var shows: [Show]
    }

    var groups: [Group]

    init(lists: [ShowLists]) {
        func merged(_ key: (ShowLists) -> [Show]) -> [Show] { lists.flatMap(key) }
        let byStatus: [ShowStatus: [Show]] = [
            .watching: merged(\.watching), .upNext: merged(\.upNext),
            .waitingForNextEpisode: merged(\.waitingForNextEpisode), .completed: merged(\.completed),
            .waitingForNextSeason: merged(\.waitingForNextSeason), .abandoned: merged(\.abandoned),
            .notInterested: merged(\.notInterested), .recommended: merged(\.recommended),
        ]
        groups = ShowStatus.menuOrder.compactMap { status in
            guard let shows = byStatus[status], !shows.isEmpty else { return nil }
            return Group(status: status, shows: shows)
        }
    }

    var isEmpty: Bool { groups.isEmpty }
    var sequence: [Show] { groups.flatMap(\.shows) }
}
