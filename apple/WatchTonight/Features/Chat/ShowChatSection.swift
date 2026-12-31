import SwiftUI
import WatchTonightKit

/// Per-show AI companion (UI-SPEC §6.5 step 4, §7.1). `scrolls == false` (compact detail): renders the header and
/// transcript inline inside the page's scroll view; the page pins `ShowChatComposer` in its bottom safe-area bar and
/// hands in a `scrollProxy` so a new message scrolls the transcript's end into view. `scrolls == true` (two-column
/// detail): owns its scroll view with the composer pinned in a bottom safe-area bar.
struct ShowChatSection: View {
    let show: Show
    var scrolls = false
    var scrollProxy: ScrollViewProxy?

    /// `id` of the inline transcript's trailing anchor (`scrollTo` target).
    static let bottomAnchor = "show-chat-bottom"

    init(show: Show, scrolls: Bool = false, scrollProxy: ScrollViewProxy? = nil) {
        self.show = show
        self.scrolls = scrolls
        self.scrollProxy = scrollProxy
    }

    var body: some View {
        ChatStoreReader { chat in
            if chat.isAvailable {
                ShowChatContent(show: show, session: chat.session(for: show), scrolls: scrolls, scrollProxy: scrollProxy)
            }
        }
    }
}

/// The compact detail page's pinned composer (`safeAreaBar(edge: .bottom)`), sharing the section's session.
/// Renders nothing while chat is unavailable so the bar collapses.
struct ShowChatComposer: View {
    let show: Show

    var body: some View {
        ChatStoreReader { chat in
            if chat.isAvailable {
                let session = chat.session(for: show)
                ChatInputBar(session: session, placeholder: session.target.placeholder)
            }
        }
    }
}

private struct ShowChatContent: View {
    let show: Show
    let session: ChatSession
    let scrolls: Bool
    var scrollProxy: ScrollViewProxy?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if scrolls {
                VStack(spacing: 0) {
                    header.padding(.horizontal, WTSpacing.lg).padding(.top, WTSpacing.lg)
                    ChatThreadView(session: session)
                        .safeAreaBar(edge: .bottom) {
                            ChatInputBar(session: session, placeholder: session.target.placeholder, autoFocus: sizeClass == .regular && !DebugLaunch.isScripted)
                        }
                }
            } else {
                VStack(alignment: .leading, spacing: WTSpacing.lg) {
                    header.padding(.horizontal, WTSpacing.lg)
                    ChatTranscriptView(session: session)
                        .padding(.horizontal, session.messages.isEmpty ? 0 : WTSpacing.lg)
                    Color.clear.frame(height: 1).id(ShowChatSection.bottomAnchor)
                }
                .onChange(of: session.messages.count) { old, new in
                    guard new > old, let scrollProxy else { return }
                    withAnimation(WTMotion.resolved(WTMotion.layout, reduceMotion: reduceMotion, isTranslation: true)) {
                        scrollProxy.scrollTo(ShowChatSection.bottomAnchor, anchor: .bottom)
                    }
                }
            }
        }
        .task(id: ObjectIdentifier(session)) { await session.load() }
        // A cached session keeps streaming across pages; the spoiler boundary follows the show's current progress.
        .onChange(of: ChatTarget.show(show), initial: true) { _, target in session.updateTarget(target) }
        .onAppear { session.isPresented = true }
        .onDisappear { session.isPresented = false }
    }

    /// Eyebrow + the spoiler boundary once a conversation exists (the empty state carries it otherwise) + Clear.
    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: WTSpacing.xxs) {
                Text("AI Companion")
                    .font(WTFont.eyebrow)
                    .textCase(.uppercase)
                    .tracking(WTFont.eyebrowTracking)
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                if !session.messages.isEmpty {
                    Text(session.target.emptySubtitle)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
            if !session.messages.isEmpty {
                Button("Clear") { Task { await session.clear() } }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .disabled(session.isBusy)
                    .accessibilityHint("Deletes this show's conversation")
            }
        }
    }
}
