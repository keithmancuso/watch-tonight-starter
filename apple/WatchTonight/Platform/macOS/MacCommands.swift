import SwiftUI
import WatchTonightKit

/// macOS menu bar (UI-SPEC §8 + §12). App/File/Edit/Help groups live here; View and Show menus are
/// `MacViewCommands` / `MacShowCommands`. Items disable (never hide) when their context is nil.
struct MacCommands: Commands {
    let dependencies: AppDependencies

    @FocusedValue(\.focusedShow) private var focusedShow
    @FocusedValue(\.chatActions) private var chatActions
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openURL) private var openURL

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About Watch Tonight") { openWindow(id: MacWindowID.about) }
        }

        CommandGroup(after: .newItem) {
            Button("Open Show in New Window") {
                if let show = focusedShow?.show { openWindow(id: MacWindowID.show, value: show.ref) }
            }
            .keyboardShortcut("n", modifiers: [.option, .command])
            .disabled(focusedShow == nil)
        }

        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Clear Conversation") { chatActions?.clear() }
                .disabled(chatActions == nil || chatActions?.isBusy == true)
        }

        MacViewCommands(dependencies: dependencies)
        MacShowCommands(dependencies: dependencies)

        CommandGroup(replacing: .help) {
            Button("Keyboard Shortcuts…") { openWindow(id: MacWindowID.shortcuts) }
            Divider()
            Button("Report an Issue…") { openURL(Self.issuesURL) }
        }
    }

    static let issuesURL = URL(string: "https://github.com/your-name/watch-tonight/issues/new")!
}
