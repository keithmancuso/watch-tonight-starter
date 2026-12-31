import SwiftUI
import WatchTonightKit

/// iOS chrome around the root `TabView`: tab bar minimizes on scroll; on compact width the Chat tab is replaced by a
/// bottom accessory pill (UI-SPEC §7.1, D20 availability wrapper).
struct PlatformTabViewChrome: ViewModifier {
    @Environment(AppSettings.self) private var settings
    @Environment(\.horizontalSizeClass) private var sizeClass
    /// Lives here, not in the accessory: the system rebuilds the accessory content when its placement flips
    /// (expanded ↔ inline as the tab bar minimizes), which would reset a `@State` there and dismiss the sheet.
    @State private var isChatPresented = false

    private var showsAccessory: Bool {
        PhoneLayout.isCompact(sizeClass) && settings.webAppURL != nil && settings.chatEnabled
    }

    func body(content: Content) -> some View {
        accessory(content.tabBarMinimizeBehavior(.onScrollDown))
            .sheet(isPresented: $isChatPresented) { AgentChatSheet() }
    }

    @ViewBuilder
    private func accessory(_ content: some View) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: showsAccessory) {
                ChatAccessoryHost { isChatPresented = true }
            }
        } else {
            content.tabViewBottomAccessory {
                if showsAccessory { ChatAccessoryHost { isChatPresented = true } }
            }
        }
    }
}

/// Hosts chat-ui's `ChatAccessoryPill` over the scene's agent session; tap → full-height chat sheet
/// (`AgentChatSheet`, presented by `PlatformTabViewChrome`). The accessory itself supplies the glass (D8).
private struct ChatAccessoryHost: View {
    let open: () -> Void
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        ChatStoreReader { chat in
            ChatAccessoryPill(session: chat.agent, isInline: placement == .inline, action: open)
        }
    }
}
