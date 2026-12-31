import SwiftUI
import WatchTonightKit

/// View menu (UI-SPEC §8): tabs ⌘1–⌘4, Watcher ⌃⌘1–3, Card Size (⌘+/⌘−), Search ⌘F, Refresh ⌘R. Inserted
/// before the system Show/Hide Sidebar item. Filter and Sort are P2 and not offered yet.
struct MacViewCommands: Commands {
    let dependencies: AppDependencies

    private var store: ShowStore { dependencies.store }
    private var settings: AppSettings { dependencies.settings }
    private var router: AppRouter { dependencies.router }

    private static let tabs: [AppTab] = AppTab.commandTabs
    private static let watcherKeys: [Watcher: KeyEquivalent] = [.together: "1", .alex: "2", .riley: "3"]

    var body: some Commands {
        CommandGroup(before: .sidebar) {
            ForEach(Self.tabs, id: \.self) { tab in
                Button {
                    router.open(tab)
                } label: {
                    Label(tab.title, systemImage: tab.systemImage)
                }
                .keyboardShortcut(tab.keyboardShortcut.map { KeyboardShortcut($0, modifiers: .command) })
                .disabled(!isAvailable(tab))
            }
            Divider()
            Menu("Watcher") {
                ForEach(Watcher.allCases) { watcher in
                    Toggle(isOn: binding(for: watcher)) {
                        Label(watcher.displayName, systemImage: watcher.systemImage)
                    }
                    .keyboardShortcut(Self.watcherKeys[watcher].map { KeyboardShortcut($0, modifiers: [.control, .command]) })
                }
            }
            Divider()
            Menu("Card Size") {
                ForEach(AppSettings.CardSize.allCases) { size in
                    Toggle(isOn: binding(for: size)) { Text(Self.title(for: size)) }
                }
            }
            Button("Larger") { step(+1) }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(settings.cardSize == .large)
            Button("Smaller") { step(-1) }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(settings.cardSize == .small)
            Divider()
            Button("Search") { router.open(.search) }
                .keyboardShortcut("f", modifiers: .command)
            Button("Refresh") {
                Task { await store.refresh(.manual) }
            }
            .keyboardShortcut("r", modifiers: .command)
            .disabled(store.refreshing == .manual)
            Divider()
        }
    }

    private func isAvailable(_ tab: AppTab) -> Bool {
        switch tab {
        case .chat: settings.chatEnabled && settings.webAppURL != nil
        default: true
        }
    }

    private func binding(for watcher: Watcher) -> Binding<Bool> {
        Binding(
            get: { store.selectedWatcher == watcher },
            set: { if $0 { store.selectedWatcher = watcher } }
        )
    }

    private func binding(for size: AppSettings.CardSize) -> Binding<Bool> {
        Binding(
            get: { settings.cardSize == size },
            set: { if $0 { settings.cardSize = size } }
        )
    }

    private func step(_ delta: Int) {
        let sizes = AppSettings.CardSize.allCases
        guard let index = sizes.firstIndex(of: settings.cardSize) else { return }
        let next = min(max(index + delta, 0), sizes.count - 1)
        settings.cardSize = sizes[next]
    }

    static func title(for size: AppSettings.CardSize) -> LocalizedStringKey {
        switch size {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }
}
