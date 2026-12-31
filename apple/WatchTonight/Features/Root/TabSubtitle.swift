#if os(iOS)
import SwiftUI
import WatchTonightKit

/// Freshness in the title area (UI-SPEC §4 `TabSubtitle`). iOS: `ToolbarItem(placement: .largeSubtitle)` under the
/// large title — "Updated 2h ago" · "Updating…" · "Offline · cached 2h ago" · "Couldn't refresh · Retry".
struct TabSubtitle: ViewModifier {
    let tab: AppTab
    @Environment(ShowStore.self) private var store

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .largeSubtitle) {
                FreshnessText(store: store, kind: .updated)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
#else
import SwiftUI
import WatchTonightKit

/// Freshness in the title area (UI-SPEC §4 `TabSubtitle`). macOS: `navigationSubtitle` "12 shows · Together"
/// (UI-SPEC §8); the Kit `wtSubtitle` is identity on visionOS.
struct TabSubtitle: ViewModifier {
    let tab: AppTab
    @Environment(ShowStore.self) private var store

    func body(content: Content) -> some View {
        content.wtSubtitle(subtitle)
    }

    private var subtitle: Text {
        guard let listTab = tab.listTab, store.phase.isLoaded else { return Text("") }
        let count = store.lists.count(for: listTab)
        return Text("\(count) shows · \(store.selectedWatcher.displayName)")
    }
}
#endif
