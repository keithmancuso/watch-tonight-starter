import SwiftUI

public extension EnvironmentValues {
    /// Injection point for tests/previews; defaults to `ImageLoader.shared`.
    @Entry var imageLoader: ImageLoader = .shared
}

/// Shared engine behind `RemoteImage` and `ShowArtwork`: synchronous memory hit renders immediately
/// (no fade); asynchronous arrival fades in over `WTMotion.fade` (no animation under Reduce Motion);
/// failure shows the placeholder and the loader refuses retries for 60 s.
struct RemoteImageContent<Content: View, Placeholder: View>: View {
    let url: URL?
    let maxPixelSize: Int?
    let content: (LoadedImage) -> Content
    let placeholder: () -> Placeholder

    @Environment(\.imageLoader) private var loader
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var loaded: LoadedImage?
    @State private var loadedKey: String?

    private var key: String? { url.map { ImageLoader.key(for: $0, maxPixelSize: maxPixelSize) } }

    var body: some View {
        ZStack {
            if let image = resolvedImage {
                content(image)
            } else {
                placeholder()
            }
        }
        .task(id: key) { await load() }
    }

    /// State wins when it matches the current key; otherwise a synchronous cache probe.
    private var resolvedImage: LoadedImage? {
        guard let key else { return nil }
        if let loaded, loadedKey == key { return loaded }
        return loader.memory.cached(for: key)
    }

    private func load() async {
        guard let url, let key else { return }
        if loader.memory.cached(for: key) != nil { return }
        do {
            let image = try await loader.image(for: url, maxPixelSize: maxPixelSize)
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : WTMotion.fade) {
                loaded = image
                loadedKey = key
            }
        } catch {
            // Placeholder stays; `ImageLoader` throttles retries to once per 60 s per key.
        }
    }
}
