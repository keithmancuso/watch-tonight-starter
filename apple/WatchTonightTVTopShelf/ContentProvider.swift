import TVServices
import WatchTonightKit

/// Top Shelf (UI-SPEC §9, D34): "Continue Watching" and "Up Next" sectioned rows on the tvOS home screen, like the
/// Apple TV app's. The extension has no app group, so it fetches the list live from the default API and uses the
/// Together watcher's ordering (`ShowLists`). Select → the show's detail; Play/Pause → straight into the service.
final class ContentProvider: TVTopShelfContentProvider {
    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        let baseURL = await MainActor.run { AppSettings.defaultAPIBaseURL }   // `AppSettings` is main-actor isolated
        let api = WatchTonightAPI(baseURL: baseURL)
        guard let shows = try? await api.fetchShows() else { return nil }
        let lists = ShowLists(shows: shows, watcher: .together)
        var sections: [TVTopShelfItemCollection<TVTopShelfSectionedItem>] = []
        if !lists.continueWatching.isEmpty { sections.append(Self.collection("Continue Watching", lists.continueWatching)) }
        if !lists.queued.isEmpty { sections.append(Self.collection("Up Next", lists.queued)) }
        guard !sections.isEmpty else { return nil }
        return TVTopShelfSectionedContent(sections: sections)
    }

    private static func collection(_ title: String, _ shows: [Show]) -> TVTopShelfItemCollection<TVTopShelfSectionedItem> {
        let items = shows.map { show in
            let item = TVTopShelfSectionedItem(identifier: show.id)
            item.title = show.title
            item.imageShape = .hdtv
            if let url = show.thumbnailURL {
                item.setImageURL(url, for: [.screenScale1x, .screenScale2x])
            }
            item.displayAction = TVTopShelfAction(url: TopShelfRoutes.detailURL(for: show))
            item.playAction = TVTopShelfAction(url: TopShelfRoutes.playURL(for: show))
            return item
        }
        let collection = TVTopShelfItemCollection(items: items)
        collection.title = title
        return collection
    }
}

/// URLs the tvOS app understands (`RootTabView.handle(_:)`): the Kit show route, plus `play=1` to open the service.
enum TopShelfRoutes {
    static func detailURL(for show: Show) -> URL { AppRoute.show(show.ref).url }

    static func playURL(for show: Show) -> URL {
        guard var components = URLComponents(url: detailURL(for: show), resolvingAgainstBaseURL: false) else {
            return detailURL(for: show)
        }
        components.queryItems = (components.queryItems ?? []) + [URLQueryItem(name: "play", value: "1")]
        return components.url ?? detailURL(for: show)
    }
}
