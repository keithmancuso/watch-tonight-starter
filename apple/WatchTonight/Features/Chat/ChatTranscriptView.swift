import Accessibility
import SwiftUI
import WatchTonightKit

/// The message list of one session (shared by the scrolling thread and the inline show section): empty state
/// with suggestions, day dividers, messages, and the inline error row. Posts "Reply finished" for VoiceOver.
struct ChatTranscriptView: View {
    let session: ChatSession

    private var dayStarts: Set<String> { Self.dayStarts(in: session.messages) }

    var body: some View {
        Group {
            if session.messages.isEmpty {
                ChatEmptyState(target: session.target) { suggestion in
                    Task { await session.send(suggestion) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                let dayStarts = self.dayStarts
                LazyVStack(alignment: .leading, spacing: WTSpacing.xl) {
                    ForEach(Array(session.messages.enumerated()), id: \.element.id) { index, message in
                        if dayStarts.contains(message.id), let date = message.createdAt {
                            ChatDayDivider(date: date)
                        }
                        ChatMessageView(
                            message: message,
                            target: session.target,
                            isActive: session.isBusy && message.role == .assistant && index == session.messages.count - 1,
                            showsErrorMarker: session.errorText == nil || index < session.messages.count - 1
                        )
                    }
                    if let errorText = session.errorText {
                        ChatErrorRow(text: errorText) {
                            Task { await session.retryLast() }
                        }
                    }
                }
            }
        }
        .onChange(of: session.isBusy) { wasBusy, isBusy in
            if wasBusy, !isBusy, session.errorText == nil {
                AccessibilityNotification.Announcement("Reply finished").post()
            }
        }
    }
}
