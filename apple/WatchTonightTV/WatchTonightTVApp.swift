import SwiftUI
import WatchTonightKit

@main
struct WatchTonightTVApp: App {
    @State private var dependencies = TVDependencies()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(dependencies.store)
                .environment(dependencies.settings)
                .environment(dependencies.network)
                .environment(dependencies.navigation)
                .environment(dependencies.notices)
                .environment(dependencies.sports)
                .environment(dependencies.movies)
                .environment(dependencies.news)
                .environment(dependencies.claude)
        }
    }
}
