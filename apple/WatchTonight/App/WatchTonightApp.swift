import SwiftUI
import WatchTonightKit

@main
struct WatchTonightApp: App {
    @State private var dependencies = AppDependencies()

    var body: some Scene {
        WindowGroup("Watch Tonight", id: "main") {
            RootView()
                .environment(dependencies)
        }
        .commands { PlatformCommands() }

        #if os(macOS)
        MacScenes(dependencies: dependencies)
        #endif
    }
}
