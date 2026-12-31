import SwiftUI
import WatchTonightKit

/// visionOS toolbar for list screens (UI-SPEC §14): watcher menu + Settings (sheet; there is no Settings scene).
struct PlatformToolbarItems: ToolbarContent {
    let context: ToolbarContext

    init(context: ToolbarContext) {
        self.context = context
    }

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            WatcherMenu()
            SettingsButton()
        }
    }
}
