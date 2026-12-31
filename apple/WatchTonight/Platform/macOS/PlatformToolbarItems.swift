import SwiftUI
import WatchTonightKit

/// macOS toolbar for list screens (UI-SPEC §8): watcher picker · view options · fixed spacer · refresh. Every
/// item carries an id so the owning screen can opt into `.toolbar(id: "main")` customization; inside a plain
/// `.toolbar { }` the ids are ignored. Filter (P2) is not offered yet.
struct PlatformToolbarItems: CustomizableToolbarContent {
    let context: ToolbarContext

    init(context: ToolbarContext) {
        self.context = context
    }

    var body: some CustomizableToolbarContent {
        ToolbarItem(id: "watcher") { MacWatcherToolbarPicker() }
        ToolbarItem(id: "viewOptions") { MacViewOptionsMenu() }
        ToolbarSpacer(.fixed)
        ToolbarItem(id: "refresh") { MacRefreshButton(isEnabled: context.allowsRefresh) }
    }
}

/// Menu-style watcher picker whose toolbar label shows the selected watcher (icon + name).
private struct MacWatcherToolbarPicker: View {
    @Environment(ShowStore.self) private var store

    var body: some View {
        @Bindable var store = store
        Menu {
            WatcherPicker(selection: $store.selectedWatcher)
                .pickerStyle(.inline)
        } label: {
            Label(store.selectedWatcher.displayName, systemImage: store.selectedWatcher.systemImage)
                .labelStyle(.titleAndIcon)
        }
        .help(Text("Watcher (⌃⌘1–3)"))
        .accessibilityLabel(Text("Watcher"))
        .accessibilityValue(Text(store.selectedWatcher.displayName))
    }
}

/// `square.grid.2x2`: Card Size S/M/L (Sort is P2).
private struct MacViewOptionsMenu: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Menu {
            Picker("Card Size", selection: $settings.cardSize) {
                ForEach(AppSettings.CardSize.allCases) { size in
                    Text(MacViewCommands.title(for: size)).tag(size)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("View Options", systemImage: "square.grid.2x2")
        }
        .help(Text("View options"))
        .accessibilityLabel(Text("View options"))
    }
}

/// Refresh stays enabled while refreshing; a small spinner swaps in for the glyph.
private struct MacRefreshButton: View {
    let isEnabled: Bool
    @Environment(ShowStore.self) private var store

    var body: some View {
        if isEnabled {
            Button {
                Task { await store.refresh(.manual) }
            } label: {
                if store.refreshing != nil {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityHidden(true)
                } else {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }
            .help(Text("Refresh (⌘R)"))
            .accessibilityLabel(Text("Refresh"))
            .accessibilityValue(Text(store.refreshing != nil ? "Updating" : ""))
        }
    }
}
