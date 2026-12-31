import SwiftUI
import WatchTonightKit

/// Empty-query browse (UI-SPEC §6.3): `ServiceChips`, then "Recently updated" (12 rows) and "Starred".
/// Ordering uses the Kit comparator `ShowSorting.byRecent(\.lastProgressAt)`.
struct BrowseSection: View {
    let lists: [ShowLists]
    @Binding var services: Set<String>

    private var allShows: [Show] {
        lists.flatMap { $0.detailSequence(for: .watching) + $0.detailSequence(for: .next) + $0.detailSequence(for: .done) + $0.recommended }
    }

    private var recentlyUpdated: [Show] {
        Array(allShows.sorted(by: ShowSorting.byRecent(\.lastProgressAt)).prefix(12))
    }

    private var starred: [Show] { allShows.filter(\.effectiveIsStarred) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ServiceChips(selection: $services)
            if allShows.isEmpty {
                ContentUnavailableView("Nothing to browse yet", systemImage: "magnifyingglass",
                                       description: Text("Shows appear here after the first check."))
                    .frame(maxWidth: .infinity, minHeight: 240)
            } else {
                SectionHeader(title: "Recently updated", systemImage: "clock.arrow.circlepath", count: recentlyUpdated.count)
                LazyVStack(spacing: WTSpacing.sm) {
                    ForEach(recentlyUpdated) { show in
                        ShowRowView(show: show, sequence: recentlyUpdated, showsStatus: true)
                    }
                }
                if !starred.isEmpty {
                    SectionHeader(title: "Starred", systemImage: "star.fill", count: starred.count)
                    LazyVStack(spacing: WTSpacing.sm) {
                        ForEach(starred) { show in
                            ShowRowView(show: show, sequence: starred, showsStatus: true)
                        }
                    }
                }
            }
        }
    }
}
