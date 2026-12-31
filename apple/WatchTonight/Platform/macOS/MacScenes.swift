import SwiftUI
import WatchTonightKit

/// Window identifiers for `openWindow(id:)` (UI-SPEC §8).
enum MacWindowID {
    static let main = "main"
    static let show = "show"
    static let about = "about"
    static let shortcuts = "shortcuts"
}

/// Extra macOS scenes (UI-SPEC §8): Settings, per-show windows, About, Keyboard Shortcuts. The menu bar
/// (`MacCommands`) is attached here because it needs the shared dependencies; SwiftUI merges the commands of
/// every scene into the one menu bar, so `PlatformCommands` on the main `WindowGroup` stays empty.
struct MacScenes: Scene {
    let dependencies: AppDependencies

    var body: some Scene {
        Settings {
            SettingsScreen()
                .environment(dependencies)
        }

        WindowGroup("Show", id: MacWindowID.show, for: ShowRef.self) { $ref in
            if let ref {
                ShowWindowRoot(ref: ref)
                    .environment(dependencies)
            }
        }
        .defaultSize(width: 960, height: 720)
        .commands { MacCommands(dependencies: dependencies) }

        Window("About Watch Tonight", id: MacWindowID.about) {
            AboutScreen()
                .environment(dependencies)
                .frame(width: 360, height: 440)
                .windowMinimizeBehavior(.disabled)
                .preferredColorScheme(dependencies.settings.appearance.colorScheme)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)

        Window("Keyboard Shortcuts", id: MacWindowID.shortcuts) {
            KeyboardShortcutsSheet()
                .preferredColorScheme(dependencies.settings.appearance.colorScheme)
        }
        .defaultSize(width: 560, height: 640)
        .windowResizability(.contentMinSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}
