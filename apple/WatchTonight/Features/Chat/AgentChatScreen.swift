import SwiftUI
import WatchTonightKit

/// Watchlist agent chat (UI-SPEC §7.1): nav title "Chat", subtitle "Your watchlist agent", trailing Clear
/// (confirmed when the transcript is long). Shown as a tab on iPad/Mac/visionOS and inside the iPhone sheet.
struct AgentChatScreen: View {
    var body: some View {
        ChatStoreReader { chat in
            AgentChatContent(session: chat.agent)
        }
    }
}

private struct AgentChatContent: View {
    let session: ChatSession
    @State private var confirmClear = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    private static let confirmThreshold = 10

    var body: some View {
        Group {
            if session.isAvailable {
                ChatThreadView(session: session)
                    .safeAreaBar(edge: .bottom) {
                        ChatInputBar(session: session, placeholder: session.target.placeholder, autoFocus: sizeClass == .regular && !DebugLaunch.isScripted)
                    }
            } else {
                ContentUnavailableView {
                    Label("Chat is turned off", systemImage: AppTab.chat.systemImage)
                } description: {
                    Text("Turn on Chat and set the web app URL in Settings.")
                }
            }
        }
        .navigationTitle("Chat")
        .wtSubtitle(Text("Your watchlist agent"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Clear", systemImage: "trash") {
                    if session.messages.count > Self.confirmThreshold { confirmClear = true } else { clear() }
                }
                .disabled(session.messages.isEmpty || session.isBusy)
                .accessibilityHint("Deletes this conversation")
            }
        }
        .confirmationDialog("Clear this conversation?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear \(session.messages.count) messages", role: .destructive, action: clear)
        } message: {
            Text("The agent keeps your watchlist; only the chat history is removed.")
        }
        .task(id: ObjectIdentifier(session)) { await session.load() }
        .modifier(ChatSmokeTest(session: session))
        .onAppear { session.isPresented = true }
        .onDisappear { session.isPresented = false }
    }

    private func clear() {
        Task { await session.clear() }
    }
}
