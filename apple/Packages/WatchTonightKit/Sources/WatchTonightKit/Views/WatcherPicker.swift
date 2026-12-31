import SwiftUI

/// Together / Alex / Riley picker. Callers choose the style (`.segmented`, `.menu`, inline in a `Form`).
public struct WatcherPicker: View {
    @Binding private var selection: Watcher

    public init(selection: Binding<Watcher>) { _selection = selection }

    public var body: some View {
        Picker(selection: $selection) {
            ForEach(Watcher.allCases) { watcher in
                Label(watcher.displayName, systemImage: watcher.systemImage)
                    .tag(watcher)
            }
        } label: {
            Label("Watcher", systemImage: "person.2")
        }
        .accessibilityLabel(Text("Watcher"))
        .accessibilityValue(Text(selection.displayName))
    }
}
