import Observation
import SwiftUI
import WatchTonightKit

/// Builds the long-lived objects every scene shares and injects them into the environment.
/// Image loading goes through the Kit's `ImageLoader.shared` actor and needs no injection.
@Observable
final class AppDependencies {
    let settings: AppSettings
    let network: NetworkMonitor
    let cache: SnapshotCache
    let store: ShowStore
    let router: AppRouter
    /// Agent session + LRU per-show companion sessions (Features/Chat). ADDED(integration).
    let chat: ChatStore
    /// Sports tab schedule (web `/api/sports`).
    let sports: SportsStore
    /// Movies tab (Convex `/movies`).
    let movies: MoviesStore
    /// News tab: the daily narrated Top Story video (Convex `/news`).
    let news: NewsStore
    /// "New on YouTube" tray on iPhone Watching (Convex `/youtube`).
    let youtube: YouTubeStore
    /// Which live news channels are streaming on YouTube (News tab, iPhone).
    let liveNews: LiveNewsStore
    /// Remote for the Samsung TV on the home Wi-Fi (Features/Remote, Play on TV in show menus).
    let tvRemote: SamsungTVRemote

    init(settings: AppSettings = AppSettings(), network: NetworkMonitor = NetworkMonitor()) {
        self.settings = settings
        self.network = network
        cache = SnapshotCache()
        store = ShowStore(
            cache: cache,
            settings: settings,
            network: network,
            apiFactory: { WatchTonightAPI(baseURL: $0) }       // rebuilt when the base URL changes
        )
        router = AppRouter()
        chat = ChatStore(settings: settings, store: store)
        sports = SportsStore(settings: settings)
        movies = MoviesStore(settings: settings)
        news = NewsStore(settings: settings)
        youtube = YouTubeStore(settings: settings)
        liveNews = LiveNewsStore()
        tvRemote = SamsungTVRemote()
    }
}

extension View {
    /// Injects every shared object for one scene.
    func environment(_ dependencies: AppDependencies) -> some View {
        environment(dependencies.store)
            .environment(dependencies.settings)
            .environment(dependencies.network)
            .environment(dependencies.router)
            .environment(dependencies.sports)
            .environment(dependencies.movies)
            .environment(dependencies.news)
            .environment(dependencies.youtube)
            .environment(dependencies.liveNews)
            .environment(dependencies.tvRemote)
            .environment(\.chatStore, dependencies.chat)
    }
}
