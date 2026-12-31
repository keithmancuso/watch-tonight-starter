import SwiftUI
import WatchTonightKit

extension EnvironmentValues {
    /// The scene's `ChatStore`. `AppDependencies` should inject it via `.chatStore(_:)`; surfaces fall back to
    /// `ChatStore.fallback(settings:store:)` when absent, so chat works either way.
    @Entry var chatStore: ChatStore?
}

extension View {
    /// Injects the shared chat store for one scene.
    func chatStore(_ store: ChatStore) -> some View {
        environment(\.chatStore, store)
    }
}

/// Resolves the scene's `ChatStore` (injected or fallback) and hands it to `content`.
struct ChatStoreReader<Content: View>: View {
    @Environment(\.chatStore) private var injected
    @Environment(ShowStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @ViewBuilder let content: (ChatStore) -> Content

    var body: some View {
        content(injected ?? ChatStore.fallback(settings: settings, store: store))
    }
}
