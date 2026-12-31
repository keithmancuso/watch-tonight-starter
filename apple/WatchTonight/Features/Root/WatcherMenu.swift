import SwiftUI
import WatchTonightKit

/// Watcher switcher for toolbars (UI-SPEC §6.1): `Menu` with an inline radio `Picker` of `Watcher.allCases`
/// plus Refresh. Glyph-only on compact width, glyph + name on regular.
struct WatcherMenu: View {
    @Environment(ShowStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        @Bindable var store = store
        Menu {
            Picker("Watcher", selection: $store.selectedWatcher) {
                ForEach(Watcher.allCases) { watcher in
                    Label(watcher.displayName, systemImage: watcher.systemImage).tag(watcher)
                }
            }
            .pickerStyle(.inline)
            Divider()
            Button("Refresh", systemImage: "arrow.clockwise") {
                Task { await store.refresh(.manual) }
            }
            .disabled(store.refreshing == .manual)
        } label: {
            Label(store.selectedWatcher.displayName, systemImage: store.selectedWatcher.systemImage)
                .labelStyle(sizeClass == .compact ? AnyLabelStyle(.iconOnly) : AnyLabelStyle(.titleAndIcon))
                .contentTransition(.symbolEffect(.replace))
        }
        .menuOrder(.fixed)
        .sensoryFeedback(.selection, trigger: store.selectedWatcher)
        .accessibilityLabel(Text("Watcher"))
        .accessibilityValue(Text(store.selectedWatcher.displayName))
        .accessibilityHint(Text("Switches whose shows are listed"))
    }
}

/// Type-erased label style so one `Label` can switch between icon-only and title+icon.
struct AnyLabelStyle: LabelStyle {
    private let make: @MainActor (Configuration) -> AnyView

    init(_ style: some LabelStyle) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View {
        make(configuration)
    }
}
