import SwiftUI
import WatchTonightKit

/// 4 × 400 poster grid (gutter 48, row gap 56). Tracks focus so the card under focus brightens its title,
/// restores default focus to the first card, and prefetches the first 12 artworks.
struct ShowGrid: View {
    let shows: [Show]
    /// Paging order for the detail screen (defaults to `shows`).
    var detailSequence: [Show]? = nil
    var showsSubtitles = false
    /// Zoom-transition namespace shared with the presenting screen's detail cover.
    let namespace: Namespace.ID
    let onSelect: (TVDetailRoute) -> Void

    @Environment(\.openURL) private var openURL
    @Environment(AppSettings.self) private var settings
    @Environment(\.imageLoader) private var imageLoader
    @FocusState private var focusedID: Show.ID?
    @State private var deepLinks = TVDeepLinkOpener()

    private let columns = Array(repeating: GridItem(.fixed(TVLayout.cardWidth), spacing: TVLayout.gridGutter),
                                count: TVLayout.gridColumns)

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: TVLayout.gridRowGap) {
            ForEach(shows) { show in
                ShowPosterCard(
                    show: show,
                    isFocused: focusedID == show.id,
                    showsSubtitle: showsSubtitles,
                    zoomNamespace: namespace,
                    onSelect: { select(show) },
                    onPlayPause: { deepLinks.playPause(show, openURL: openURL) }
                )
                .focused($focusedID, equals: show.id)
            }
        }
        .tvDeepLinkFailureDialog(deepLinks)
        .task {
            guard TVLaunchArguments.focusesFirstCard else { return }
            try? await Task.sleep(for: .milliseconds(500))
            focusedID = shows.first?.id
        }
        .task(id: prefetchURLs) {
            await imageLoader.prefetch(prefetchURLs, maxPixelSize: TVLayout.pixels(forWidth: TVLayout.cardWidth))
        }
    }

    /// Select = details, unless Settings → "Pressing a show: Open streaming app" and the show has a link (UI-SPEC §12).
    private func select(_ show: Show) {
        if settings.primaryCardAction == .openApp, DeepLinkResolver.plan(for: show) != nil {
            deepLinks.openShow(show, openURL: openURL)
        } else {
            onSelect(TVDetailRoute(shows: detailSequence ?? shows, current: show))
        }
    }

    private var prefetchURLs: [URL] {
        shows.prefix(TVLayout.prefetchCount).compactMap(\.thumbnailURL)
    }
}
