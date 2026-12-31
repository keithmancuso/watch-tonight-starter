import Observation
import WatchTonightKit

/// Long-lived objects for the tvOS app (mirrors the multiplatform `AppDependencies`).
@Observable
final class TVDependencies {
    let settings: AppSettings
    let network: NetworkMonitor
    let cache: SnapshotCache
    let store: ShowStore
    let navigation: TVNavigation
    let notices: TVNoticeCenter
    let sports: SportsStore
    let movies: MoviesStore
    let news: NewsStore
    let claude: TVClaude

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
        navigation = TVNavigation()
        notices = TVNoticeCenter()
        sports = SportsStore(settings: settings)
        movies = MoviesStore(settings: settings)
        news = NewsStore(settings: settings)
        claude = TVClaude(settings: settings, store: store, movies: movies)
    }
}
