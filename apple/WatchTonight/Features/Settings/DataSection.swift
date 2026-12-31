import SwiftUI
import WatchTonightKit

/// Refresh now, freshness values, service status, polling interval, image cache, chat history (UI-SPEC §10).
struct DataSection: View {
    @Environment(ShowStore.self) private var store
    @Environment(AppSettings.self) private var settings
    @Environment(\.chatStore) private var chatStore

    @State private var imageCacheBytes: Int?
    @State private var confirmClearChat = false
    @State private var chatCleared = false

    var body: some View {
        Section {
            refreshRow
            // `FreshnessText` carries its own "Updated …" / "Shows changed …" prefix, so no extra labels.
            FreshnessText(store: store, kind: .updated)
            FreshnessText(store: store, kind: .showsChanged)
            if store.serviceMetaIsUsable {
                SettingsServiceStatusRows(records: store.serviceMeta)
            }
            Picker("Refresh interval", selection: intervalSelection) {
                ForEach(RefreshIntervalOption.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            imageCacheRow
            chatHistoryRow
        } header: {
            Text("Data")
        }
    }

    private var refreshRow: some View {
        HStack {
            Button("Refresh Now") {
                Task { await store.refresh(.manual) }
            }
            .disabled(store.refreshing != nil || !store.isOnline)
            .accessibilityHint(Text(store.isOnline ? "Fetches the latest shows" : "Unavailable while offline"))
            if store.refreshing == .manual {
                Spacer()
                ProgressView().controlSize(.small)
                    .accessibilityLabel(Text("Refreshing"))
            }
        }
    }

    private var imageCacheRow: some View {
        LabeledContent("Image cache") {
            HStack(spacing: WTSpacing.md) {
                Text(imageCacheBytes.map(Formatting.bytes) ?? "—")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Button("Clear") { Task { await clearImageCache() } }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled((imageCacheBytes ?? 0) == 0)
                    .accessibilityLabel(Text("Clear image cache"))
            }
        }
        .task { await loadImageCacheSize() }
    }

    private var chatHistoryRow: some View {
        Button(chatCleared ? "Chat History Cleared" : "Clear Chat History", role: .destructive) {
            confirmClearChat = true
        }
        .disabled(chatCleared)
        .confirmationDialog("Clear all chat history?", isPresented: $confirmClearChat, titleVisibility: .visible) {
            Button("Clear Chat History", role: .destructive) { Task { await clearChat() } }
        } message: {
            Text("Removes every saved conversation on this device.")
        }
    }

    private var intervalSelection: Binding<RefreshIntervalOption> {
        Binding(
            get: { RefreshIntervalOption(duration: settings.refreshInterval) },
            set: { settings.refreshInterval = $0.duration }
        )
    }

    private func loadImageCacheSize() async {
        imageCacheBytes = await ImageLoader.shared.diskCacheSizeBytes()
    }

    private func clearImageCache() async {
        await ImageLoader.shared.clearDiskCache()
        await ImageLoader.shared.clearMemoryCache()
        await loadImageCacheSize()
    }

    private func clearChat() async {
        // Clear through the live sessions so in-memory transcripts cannot re-save what was just deleted.
        if let chatStore {
            await chatStore.clearAll()
        } else {
            await ChatStore.fallback(settings: settings, store: store).clearAll()
        }
        chatCleared = true
    }
}

/// Off / 30 s / 60 s / 5 min ↔ `AppSettings.refreshInterval` (nil = off).
nonisolated enum RefreshIntervalOption: CaseIterable, Identifiable, Hashable, Sendable {
    case off, thirtySeconds, oneMinute, fiveMinutes

    var id: Self { self }

    var duration: Duration? {
        switch self {
        case .off: nil
        case .thirtySeconds: .seconds(30)
        case .oneMinute: .seconds(60)
        case .fiveMinutes: .seconds(300)
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .off: "Off"
        case .thirtySeconds: "30 seconds"
        case .oneMinute: "1 minute"
        case .fiveMinutes: "5 minutes"
        }
    }

    /// Unknown stored values snap to the nearest option, never crash.
    init(duration: Duration?) {
        guard let duration else { self = .off; return }
        let seconds = duration.components.seconds
        self = switch seconds {
        case ..<45: .thirtySeconds
        case 45..<180: .oneMinute
        default: .fiveMinutes
        }
    }
}
