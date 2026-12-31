import SwiftUI
import WatchTonightKit

/// Mac-only preferences (UI-SPEC §10 "Mac extras"); referenced from the macOS `SettingsScreen` only.
struct MacExtrasSection: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Section {
            Toggle("Show new-episode count on the Dock icon", isOn: $settings.dockBadgeEnabled)
            Toggle("Count new episodes for all watchers", isOn: $settings.dockBadgeAllWatchers)
                .disabled(!settings.dockBadgeEnabled)
            Toggle("Use the TV app for Apple TV+ links", isOn: $settings.useTVAppForAppleTV)
        } header: {
            Text("Mac")
        } footer: {
            Text("The Dock badge counts shows in Continue Watching and Up Next that have new episodes.")
        }
    }
}
