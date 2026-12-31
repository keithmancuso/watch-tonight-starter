import SwiftUI
import WatchTonightKit

/// iPad hardware shortcuts (UI-SPEC §12): ⌘1–⌘4 tabs (⌘4 disabled when Chat is hidden), ⌘F search, ⌘R refresh.
/// Targets come from the focused scene's `SceneActions`.
struct PlatformCommands: Commands {
    @FocusedValue(\.sceneActions) private var sceneActions

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            ForEach(AppTab.commandTabs, id: \.self) { tab in
                Button(tab.title) { sceneActions?.selectTab(tab) }
                    .keyboardShortcut(tab.keyboardShortcut ?? "0", modifiers: .command)
                    .disabled(sceneActions?.availableTabs.contains(tab) != true)
            }
            Divider()
            Button("Search") { sceneActions?.selectTab(.search) }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(sceneActions == nil)
            Button("Refresh") { sceneActions?.refresh() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(sceneActions == nil)
        }
    }
}
