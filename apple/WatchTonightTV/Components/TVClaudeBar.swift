import SwiftUI
import WatchTonightKit

/// Bottom-of-screen Ask Claude bar (2026-12-24). Takes about a quarter of the screen so the shows above stay
/// visible. The text field takes focus when the bar opens: hold the Siri button to dictate into it, and a dictated
/// phrase sends itself once it lands. Swiping up moves focus back to the app (the bar stays, and follows whatever
/// tile is highlighted); Menu closes it.
struct TVClaudeBar: View {
    @Environment(TVClaude.self) private var claude
    @FocusState private var fieldFocused: Bool
    @State private var draft = ""
    @State private var autoSendTask: Task<Void, Never>?

    /// A change that adds this many characters at once is dictation (typing adds one at a time).
    private static let dictationJump = 3
    private static let autoSendDelay: Duration = .milliseconds(900)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            transcript
            HStack(spacing: 24) {
                TextField(placeholder, text: $draft)
                    .focused($fieldFocused)
                    .onSubmit { submit() }
                    .disabled(!claude.isAvailable)
                Button("Done") { claude.close() }
                    .buttonStyle(TVMonoButtonStyle())
            }
        }
        .padding(.horizontal, 48)
        .padding(.vertical, 32)
        .frame(maxWidth: 1600, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 36, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 36, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.45), radius: 40, y: 10)
        .padding(.bottom, 48)
        .focusSection()
        .defaultFocus($fieldFocused, true)
        .onExitCommand { claude.close() }
        .onAppear { fieldFocused = true }
        .onChange(of: claude.focusRequest) { _, _ in fieldFocused = true }
        .onChange(of: draft) { old, new in scheduleAutoSend(old: old, new: new) }
        .onDisappear { autoSendTask?.cancel() }
    }

    private var header: some View {
        HStack(spacing: 16) {
            Label("Claude", systemImage: "sparkles")
                .font(.headline)
            if let subject = claude.subject {
                Text(verbatim: [subject.title, subject.service].compactMap { $0 }.joined(separator: " · "))
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.14), in: Capsule())
            } else {
                Text("Your lists").font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Text("Hold \(Image(systemName: "mic.fill")) to talk · Menu to close")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var transcript: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let said = claude.lastUserText {
                Text(verbatim: "“\(said)”")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if !claude.isAvailable {
                Text("Chat is turned off in Settings.").font(.title3)
            } else if let error = claude.session.errorText {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.title3)
                    .lineLimit(2)
            } else if claude.session.isBusy {
                HStack(spacing: 16) {
                    ProgressView()
                    Text(verbatim: claude.activeToolLabel.map { "\($0)…" } ?? "Thinking…").font(.title3)
                }
            } else if let reply = claude.lastReply {
                Text(verbatim: reply)
                    .font(.title3)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(examples).font(.title3).foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 90, alignment: .topLeading)
        .animation(.easeOut(duration: 0.2), value: claude.session.isBusy)
    }

    private var placeholder: String {
        claude.subject.map { "Say what to change about \($0.title)…" } ?? "Say what to change…"
    }

    private var examples: String {
        switch claude.subject?.kind {
        case .show: "Try “we finished this one”, “star it for Riley”, or “move it to Up Next”."
        case .movie: "Try “not for me” or “which of these is on Netflix?”"
        case nil: "Try “what's Riley watching alone?” or “move Severance to Done”."
        }
    }

    private func submit() {
        autoSendTask?.cancel()
        let text = draft
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        draft = ""
        Task { await claude.send(text) }
    }

    private func scheduleAutoSend(old: String, new: String) {
        autoSendTask?.cancel()
        guard new.count - old.count >= Self.dictationJump else { return }
        autoSendTask = Task {
            try? await Task.sleep(for: Self.autoSendDelay)
            guard !Task.isCancelled, draft == new else { return }
            submit()
        }
    }
}
