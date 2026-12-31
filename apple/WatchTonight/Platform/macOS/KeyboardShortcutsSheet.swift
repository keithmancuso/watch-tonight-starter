import SwiftUI
import WatchTonightKit

/// Help ▸ Keyboard Shortcuts… (UI-SPEC §8, table §12). Shown in its own small window.
struct KeyboardShortcutsSheet: View {
    private struct Row: Identifiable {
        let action: LocalizedStringKey
        let keys: String
        var id: String { keys }
    }

    private struct Group: Identifiable {
        let title: LocalizedStringKey
        let rows: [Row]
        var id: String { rows.map(\.keys).joined() }
    }

    private let groups: [Group] = [
        Group(title: "Navigate", rows: [
            Row(action: "Watching · Next · Done · Chat", keys: "⌘1 – ⌘4"),
            Row(action: "Search", keys: "⌘F"),
            Row(action: "Refresh", keys: "⌘R"),
            Row(action: "Back", keys: "⌘["),
            Row(action: "Switch watcher: Together · Alex · Riley", keys: "⌃⌘1 – ⌃⌘3"),
            Row(action: "Show or hide sidebar", keys: "⌃⌘S"),
            Row(action: "Settings", keys: "⌘,"),
        ]),
        Group(title: "Grid", rows: [
            Row(action: "Move selection", keys: "← ↑ → ↓"),
            Row(action: "Open details", keys: "⏎"),
            Row(action: "Quick Look artwork", keys: "Space"),
            Row(action: "First · last show", keys: "Home · End"),
            Row(action: "Page up · page down", keys: "⇞ · ⇟"),
            Row(action: "Select by typing", keys: "A–Z"),
            Row(action: "Copy link", keys: "⌘C"),
        ]),
        Group(title: "Show", rows: [
            Row(action: "Open in streaming service", keys: "⌘O"),
            Row(action: "Open in browser", keys: "⌥⌘O"),
            Row(action: "Watch trailer", keys: "⇧⌘T"),
            Row(action: "Copy Watch Tonight link", keys: "⌥⌘C"),
            Row(action: "Star or unstar", keys: "⌥⌘S"),
            Row(action: "Set status (menu order)", keys: "⌥⌘1 – ⌥⌘8"),
            Row(action: "Previous · next show", keys: "⌥⌘← · ⌥⌘→"),
            Row(action: "Open in new window", keys: "⌥⌘N"),
        ]),
        Group(title: "Chat", rows: [
            Row(action: "Send", keys: "⏎ or ⌘⏎"),
            Row(action: "New line", keys: "⇧⏎ or ⌥⏎"),
            Row(action: "Stop", keys: "Esc"),
        ]),
    ]

    var body: some View {
        List {
            ForEach(groups) { group in
                Section(group.title) {
                    ForEach(group.rows) { row in
                        LabeledContent {
                            Text(row.keys)
                                .font(.body.monospaced())
                                .foregroundStyle(.secondary)
                        } label: {
                            Text(row.action)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
        .scrollContentBackground(.hidden)
        .navigationTitle("Keyboard Shortcuts")
        .frame(minWidth: 480, minHeight: 520)
        .wtWindowCanvas()
    }
}
