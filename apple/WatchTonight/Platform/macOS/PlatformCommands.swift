import SwiftUI

/// macOS menu/keyboard commands attached to the main `WindowGroup`. Intentionally empty: the full menu table
/// lives in `MacCommands`, which `MacScenes` attaches because it needs `AppDependencies` (UI-SPEC §8).
struct PlatformCommands: Commands {
    var body: some Commands {
        EmptyCommands()
    }
}
