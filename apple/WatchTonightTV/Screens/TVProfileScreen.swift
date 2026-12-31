import SwiftUI
import WatchTonightKit

/// Trailing icon tab: "Who's watching?" tiles plus the Settings entry (UI-SPEC §9, tabs trimmed for 1080p).
/// Settings is presented as a full-screen cover (Back dismisses) — see `TVDetailCover` for why not a push.
struct TVProfileScreen: View {
    @Environment(ShowStore.self) private var store
    @Environment(TVNavigation.self) private var navigation
    @State private var settingsPresented = false

    var body: some View {
        VStack(spacing: TVLayout.watcherTileGap) {
            Text("Who's watching?")
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: TVLayout.watcherTileGap) {
                ForEach(Watcher.allCases) { watcher in
                    WatcherTile(watcher: watcher, isSelected: store.selectedWatcher == watcher) {
                        store.selectedWatcher = watcher
                        navigation.selectedTab = .watching
                    }
                }
            }
            Button {
                settingsPresented = true
            } label: {
                Label("Settings", systemImage: "gear")
                    .padding(.horizontal, WTSpacing.xl)
            }
            .buttonStyle(.bordered)
            .accessibilityHint(Text("Opens Settings"))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fullScreenCover(isPresented: $settingsPresented) {
            NavigationStack { TVSettingsScreen() }
                .wtWindowCanvas()
                .claudeBarHost(inCover: true)
        }
        .onChange(of: navigation.wantsSettings, initial: true) { _, wants in
            guard wants else { return }
            navigation.wantsSettings = false
            settingsPresented = true
        }
    }
}
