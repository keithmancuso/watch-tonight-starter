import SwiftUI
import WatchTonightKit

/// Sidebar header on iPad/Mac (UI-SPEC §4 `tabViewSidebarHeader`): who's watching + three-row watcher control.
struct WatcherSidebarCard: View {
    @Environment(ShowStore.self) private var store

    var body: some View {
        @Bindable var store = store
        VStack(alignment: .leading, spacing: WTSpacing.sm) {
            Text("Watching as")
                .font(WTFont.eyebrow)
                .textCase(.uppercase)
                .tracking(WTFont.eyebrowTracking)
                .foregroundStyle(.secondary)
            WatcherRowPicker(selection: $store.selectedWatcher)
        }
        .padding(.vertical, WTSpacing.sm)
        .sensoryFeedback(.selection, trigger: store.selectedWatcher)
    }
}

/// Sidebar bottom bar on iPad/Mac (UI-SPEC §4 `tabViewSidebarBottomBar`): Settings · About.
struct SidebarBottomBar: View {
    @State private var showsAbout = false

    var body: some View {
        HStack {
            SettingsButton(showsTitle: true)
                .buttonStyle(.borderless)
            Spacer()
            Button("About", systemImage: "info.circle") { showsAbout = true }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .accessibilityLabel(Text("About Watch Tonight"))
        }
        .font(.subheadline)
        .padding(.horizontal, WTSpacing.sm)
        .padding(.vertical, WTSpacing.xs)
        .sheet(isPresented: $showsAbout) {
            NavigationStack {
                AboutScreen()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showsAbout = false }
                        }
                    }
            }
            .presentationSizing(.form)
        }
    }
}
