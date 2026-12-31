import SwiftUI
import WatchTonightKit

/// API base URL + web app URL with validation (`AppSettings.setAPIBaseURL(from:)` / `setWebAppURL(from:)`),
/// chat toggle, connection test, reset (UI-SPEC §10). URLs commit on submit or when the field loses focus so a
/// half-typed host never tears down the store.
struct ConnectionsSection: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ShowStore.self) private var store

    @State private var apiText = ""
    @State private var webText = ""
    @State private var apiInvalid = false
    @State private var webInvalid = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable { case api, web }

    var body: some View {
        @Bindable var settings = settings
        Section {
            URLSettingField(title: "API base URL", text: $apiText, prompt: AppSettings.defaultAPIBaseURL.absoluteString,
                            isInvalid: apiInvalid, onCommit: commitAPI)
                .focused($focusedField, equals: .api)
                // Lifecycle modifiers sit on a row, not the `Section`, so the Form keeps its header/footer.
                .onAppear(perform: syncFromSettings)
                .onChange(of: settings.apiBaseURL) { _, _ in if focusedField != .api { syncFromSettings() } }
                .onChange(of: settings.webAppURL) { _, _ in if focusedField != .web { syncFromSettings() } }
                .onChange(of: focusedField) { previous, _ in
                    if previous == .api { commitAPI() }
                    if previous == .web { commitWeb() }
                }
            URLSettingField(title: "Web app URL", text: $webText, prompt: AppSettings.defaultWebAppURL.absoluteString,
                            isInvalid: webInvalid, onCommit: commitWeb)
                .focused($focusedField, equals: .web)
            Toggle("Chat assistant", isOn: $settings.chatEnabled)
                .disabled(settings.webAppURL == nil)
            ConnectionTestRow()
            Button("Reset to Defaults", role: .destructive) { reset() }
                .accessibilityHint(Text("Restores the default URLs and preferences"))
        } header: {
            Text("Connections")
        } footer: {
            Text("Chat uses the web app URL. Leave it empty to turn chat off.")
        }
    }

    private func syncFromSettings() {
        apiText = settings.apiBaseURL.absoluteString
        webText = settings.webAppURL?.absoluteString ?? ""
        apiInvalid = false
        webInvalid = false
    }

    private func commitAPI() {
        let trimmed = apiText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            settings.apiBaseURL = AppSettings.defaultAPIBaseURL
            apiInvalid = false
        } else {
            apiInvalid = !settings.setAPIBaseURL(from: trimmed)
        }
        guard !apiInvalid else { return }
        apiText = settings.apiBaseURL.absoluteString
        store.settingsDidChange()
    }

    private func commitWeb() {
        webInvalid = !settings.setWebAppURL(from: webText)
        guard !webInvalid else { return }
        webText = settings.webAppURL?.absoluteString ?? ""
    }

    private func reset() {
        settings.resetToDefaults()
        syncFromSettings()
        store.settingsDidChange()
    }
}
