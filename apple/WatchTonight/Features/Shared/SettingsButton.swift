#if os(macOS)
import SwiftUI

/// Opens Settings. macOS: the system `Settings` scene via `SettingsLink`. Whole-file platform alternative.
struct SettingsButton: View {
    var showsTitle = false

    var body: some View {
        SettingsLink {
            if showsTitle {
                Label("Settings", systemImage: "gear")
            } else {
                Label("Settings", systemImage: "gear").labelStyle(.iconOnly)
            }
        }
        .accessibilityLabel(Text("Settings"))
        .accessibilityHint(Text("Opens Settings"))
    }
}
#else
import SwiftUI
import WatchTonightKit

/// Opens Settings as a `.large` sheet (UI-SPEC §6.1, §10). Whole-file platform alternative.
struct SettingsButton: View {
    var showsTitle = false
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            if showsTitle {
                Label("Settings", systemImage: "gear")
            } else {
                Label("Settings", systemImage: "gear").labelStyle(.iconOnly)
            }
        }
        .accessibilityLabel(Text("Settings"))
        .accessibilityHint(Text("Opens Settings"))
        .sheet(isPresented: $isPresented) {
            NavigationStack {
                SettingsScreen()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isPresented = false }
                        }
                    }
            }
            .presentationDetents([.large])
            .presentationSizing(.form)
        }
    }
}
#endif
