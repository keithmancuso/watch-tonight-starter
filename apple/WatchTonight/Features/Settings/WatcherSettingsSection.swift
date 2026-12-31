import SwiftUI
import WatchTonightKit

/// Segmented watcher picker bound to `AppSettings.selectedWatcher` — the same source the toolbar uses (D14).
struct WatcherSettingsSection: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Section {
            WatcherPicker(selection: $settings.selectedWatcher)
                .pickerStyle(.segmented)
                .labelsHidden()
        } header: {
            Text("Watcher")
        } footer: {
            Text("Lists, badges, and the star limit follow the selected watcher.")
        }
    }
}
