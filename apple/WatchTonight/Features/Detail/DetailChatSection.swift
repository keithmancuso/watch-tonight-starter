import SwiftUI
import WatchTonightKit

/// AI companion slot in show detail (UI-SPEC §6.5 item 4). Forwards to chat-ui's `ShowChatSection`;
/// `scrolls` is true in the two-column layout where the chat owns its scroll view; single-column passes the page's
/// `scrollProxy` so sending scrolls the transcript into view above the pinned `ShowChatComposer`.
struct DetailChatSection: View {
    let show: Show
    var scrolls = false
    var scrollProxy: ScrollViewProxy?

    var body: some View {
        ShowChatSection(show: show, scrolls: scrolls, scrollProxy: scrollProxy)
    }
}
