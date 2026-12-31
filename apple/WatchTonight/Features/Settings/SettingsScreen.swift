import SwiftUI
import WatchTonightKit

#if os(macOS)

/// macOS `Settings` scene: General / Advanced tabs, fixed 520-wide form (UI-SPEC §10).
struct SettingsScreen: View {
    enum Pane: String { case general, advanced }

    @Environment(\.openWindow) private var openWindow
    @State private var pane = SettingsScreen.initialPane

    var body: some View {
        TabView(selection: $pane) {
            Tab("General", systemImage: "gearshape", value: Pane.general) {
                Form {
                    WatcherSettingsSection()
                    AppearanceSection()
                    MacExtrasSection()
                    Section {
                        Button("About Watch Tonight…") { openWindow(id: "about") }
                            .accessibilityHint(Text("Opens the About window"))
                    }
                }
                .formStyle(.grouped)
            }
            Tab("Advanced", systemImage: "wrench.and.screwdriver", value: Pane.advanced) {
                Form {
                    ConnectionsSection()
                    DataSection()
                }
                .formStyle(.grouped)
            }
        }
        .frame(width: 520, height: 560)
    }

    /// DEBUG screenshots: `--wt-settings-tab advanced` opens the Advanced pane (pairs with `--wt-tab settings`).
    private static var initialPane: Pane {
        #if DEBUG
        let arguments = CommandLine.arguments
        if let index = arguments.firstIndex(of: "--wt-settings-tab"), index + 1 < arguments.count,
           let pane = Pane(rawValue: arguments[index + 1].lowercased()) {
            return pane
        }
        #endif
        return .general
    }
}

#else

/// iPhone (sheet) / iPad (`.presentationSizing(.form)`) / visionOS settings form inside the presenter's
/// `NavigationStack` (UI-SPEC §10).
struct SettingsScreen: View {
    var body: some View {
        Form {
            WatcherSettingsSection()
            ConnectionsSection()
            DataSection()
            AppearanceSection()
            Section {
                NavigationLink("About Watch Tonight") { AboutScreen() }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .toolbarTitleDisplayMode(.inline)
    }
}

#endif
