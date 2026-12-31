import SwiftUI
import WatchTonightKit

/// Root of a standalone show window (`WindowGroup(for: ShowRef.self)`, UI-SPEC §8): no sidebar, detail pushed
/// at the root of its own stack, previous/next unavailable. Reports scene activity so polling continues while
/// only show windows are open.
struct ShowWindowRoot: View {
    let ref: ShowRef
    @Environment(ShowStore.self) private var store
    @Environment(AppSettings.self) private var settings

    var body: some View {
        NavigationStack {
            ShowDetailView(ref: ref)
                .navigationDestination(for: ShowRef.self) { ShowDetailView(ref: $0) }
        }
        .frame(minWidth: 640, minHeight: 480)
        .wtWindowCanvas()
        .preferredColorScheme(settings.appearance.colorScheme)
        .task { await store.start() }
        .sceneActivityReporter(store: store)
        .focusedSceneValue(\.detailNavigation, DetailNavigationActions(previous: nil, next: nil))
    }
}
