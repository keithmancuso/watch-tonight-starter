import SwiftUI
import WatchTonightKit

/// Per-window root: wraps `RootTabView` in the platform chrome/lifecycle hooks and reports scene activity to
/// the store via the Kit `SceneActivityReporter` (D13), which also releases the scene when the window closes.
struct RootView: View {
    @Environment(ShowStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(AppRouter.self) private var router

    var body: some View {
        RootTabView()
            .modifier(PlatformTabViewChrome())
            .modifier(PlatformLifecycle())
            .wtWindowCanvas()
            .preferredColorScheme(settings.appearance.colorScheme)
            .task { await store.start() }
            .onOpenURL { router.handle($0) }
            .sceneActivityReporter(store: store)
    }
}
