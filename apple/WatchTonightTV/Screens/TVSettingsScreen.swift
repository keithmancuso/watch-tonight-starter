import SwiftUI
import WatchTonightKit

/// Settings `Form` (UI-SPEC §9): Connection · Watching · Data · About.
struct TVSettingsScreen: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ShowStore.self) private var store
    @Environment(\.imageLoader) private var imageLoader

    @State private var apiText = ""
    @State private var apiInvalid = false
    @State private var report: AppSettings.ConnectionReport?
    @State private var isTesting = false
    @State private var imageCacheBytes: Int?
    @State private var confirmResetShows = false

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section {
                TextField("API URL", text: $apiText)
                    .onSubmit(commitAPI)
                    .accessibilityHint(Text("Convex site URL"))
                if apiInvalid { footnote("Enter an http(s) URL with a host.") }
                Button(isTesting ? "Testing…" : "Test connection", action: testConnection)
                    .disabled(isTesting)
                if let report { Text(reportText(report)).font(.caption).foregroundStyle(.secondary) }
            } header: { Text("Connection") }

            Section("Watching") {
                Picker("Watcher", selection: $settings.selectedWatcher) {
                    ForEach(Watcher.allCases) { Text($0.displayName).tag($0) }
                }
                Picker("Pressing a show", selection: $settings.primaryCardAction) {
                    Text("Show details").tag(AppSettings.PrimaryCardAction.details)
                    Text("Open streaming app").tag(AppSettings.PrimaryCardAction.openApp)
                }
            }

            Section("Data") {
                Button(store.refreshing == .manual ? "Refreshing…" : "Refresh now") { Task { await store.refresh(.manual) } }
                    .disabled(store.refreshing == .manual)
                if store.serviceMetaIsUsable {
                    ForEach(store.serviceMeta) { record in
                        LabeledContent(record.streamingService.displayName) {
                            Text(record.isError ? "Error" : "OK")
                                .foregroundStyle(record.isError ? WTColor.negative : Color.secondary)
                        }
                    }
                } else {
                    Text("Scrape status unavailable").foregroundStyle(.secondary)
                }
                Button(imageCacheBytes.map { "Clear image cache (\(Formatting.bytes($0)))" } ?? "Clear image cache") {
                    Task {
                        await imageLoader.clearDiskCache()
                        await imageLoader.clearMemoryCache()
                        imageCacheBytes = await imageLoader.diskCacheSizeBytes()
                    }
                }
                Button("Reset cached shows", role: .destructive) { confirmResetShows = true }
                    .confirmationDialog("Reset cached shows?", isPresented: $confirmResetShows, titleVisibility: .visible) {
                        Button("Reset", role: .destructive) { Task { await store.refresh(.manual) } }
                    } message: { Text("Shows are fetched again from the API.") }
            }

            Section("About") {
                LabeledContent("Version", value: versionText)
                Text("Press play/pause on a show to open it — or its trailer if it hasn't started")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Settings")
        .task {
            apiText = settings.apiBaseURL.absoluteString
            imageCacheBytes = await imageLoader.diskCacheSizeBytes()
        }
    }

    private func footnote(_ text: LocalizedStringKey) -> some View {
        Text(text).font(.caption).foregroundStyle(WTColor.negative)
    }

    private func commitAPI() {
        apiInvalid = !settings.setAPIBaseURL(from: apiText)
        if !apiInvalid { apiText = settings.apiBaseURL.absoluteString }
    }

    private func testConnection() {
        isTesting = true
        Task {
            report = await settings.testConnection()
            isTesting = false
        }
    }

    private func reportText(_ report: AppSettings.ConnectionReport) -> String {
        switch report {
        case .ok(let count, let ms): "OK · \(Formatting.showCount(count)) · \(Formatting.milliseconds(ms))"
        case .failed(let message): message
        }
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
