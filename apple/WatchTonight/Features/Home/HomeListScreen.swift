import SwiftUI
import WatchTonightKit

/// Full list behind a Home tray header (UI-SPEC §5): inline title, plain rows (`ShowRowView`) in the tray's
/// order; rows whose status differs from the tray's primary status (waiting shows) show a status caption.
struct HomeListScreen: View {
    let list: HomeList

    @Environment(ShowStore.self) private var store

    private var shows: [Show] { list.shows(in: store.lists) }

    var body: some View {
        Group {
            if shows.isEmpty {
                EmptyState(kind: list.emptyKind)
                    .frame(maxWidth: .infinity, minHeight: 320)
            } else {
                List {
                    ForEach(shows) { show in
                        ShowRowView(show: show, sequence: shows, showsStatus: show.effectiveStatus != list.primaryStatus)
                            .listRowInsets(EdgeInsets(top: WTSpacing.sm, leading: WTSpacing.lg, bottom: WTSpacing.sm, trailing: WTSpacing.md))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                }
                .listStyle(.plain)
            }
        }
        .refreshable { await store.refresh(.manual) }
        .navigationTitle(Text(verbatim: list.title))
        .modifier(LibraryTitleMode(inline: true))
        .wtSubtitle(Text("\(shows.count) shows"))
    }
}
