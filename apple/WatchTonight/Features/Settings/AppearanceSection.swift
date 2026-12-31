import SwiftUI
import WatchTonightKit

/// System / Dark / Light (applied via `.preferredColorScheme` in `RootView`) plus inline-trailer playback.
struct AppearanceSection: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Section {
            Picker("Appearance", selection: $settings.appearance) {
                ForEach(AppSettings.Appearance.allCases) { appearance in
                    Text(appearance.displayName).tag(appearance)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityValue(Text(settings.appearance.displayName))
            Toggle("Play trailers inline", isOn: $settings.trailersInline)
        } header: {
            Text("Appearance")
        } footer: {
            Text("Inline trailers play in a sheet. Off opens YouTube instead.")
        }
    }
}
