import SwiftUI
import WatchTonightKit

#if DEBUG
/// Debug-only verification hook: `--wt-chat-smoke "<prompt>"` sends one prompt to the agent the first time the
/// Chat screen appears, so a live end-to-end render can be captured without UI automation. Compiles away in Release.
struct ChatSmokeTest: ViewModifier {
    let session: ChatSession

    func body(content: Content) -> some View {
        content.task {
            guard let prompt = ChatSmokeTestState.claimPrompt() else { return }
            await session.load()
            await session.send(prompt)
        }
    }
}

@MainActor
enum ChatSmokeTestState {
    private static var claimed = false

    /// The prompt after `--wt-chat-smoke`, once per process.
    static func claimPrompt(arguments: [String] = CommandLine.arguments) -> String? {
        guard !claimed, let index = arguments.firstIndex(of: "--wt-chat-smoke"), index + 1 < arguments.count else { return nil }
        claimed = true
        return arguments[index + 1]
    }
}
#else
/// Release builds: identity.
struct ChatSmokeTest: ViewModifier {
    let session: ChatSession

    func body(content: Content) -> some View { content }
}
#endif
