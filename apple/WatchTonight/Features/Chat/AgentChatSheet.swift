import SwiftUI
import WatchTonightKit

/// iPhone presentation of the agent chat (UI-SPEC §7.1): `.large` sheet on the app canvas with a Done button.
/// Presented by `PlatformTabViewChrome` (ios-shell) from `ChatAccessoryPill`.
struct AgentChatSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AgentChatScreen()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .presentationDetents([.large])
        .presentationBackground(WTColor.background)
    }
}
