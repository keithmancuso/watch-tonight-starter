import Observation
import SwiftUI
import WatchTonightKit

/// What a focused tile is about, so "this one" works when Alex talks to Claude (Ask Claude bar, 2026-12-24).
struct TVClaudeSubject: Hashable, Sendable {
    enum Kind: String, Sendable { case show, movie }
    var kind: Kind
    var title: String
    /// Service display name (shows) or streaming service id (movies), if any.
    var service: String?
    /// JustWatch id for movies (`hide_movie` needs it).
    var jwId: String?

    static func show(_ show: Show) -> TVClaudeSubject {
        TVClaudeSubject(kind: .show, title: show.title, service: show.streamingService.displayName)
    }

    static func movie(_ movie: Movie) -> TVClaudeSubject {
        TVClaudeSubject(kind: .movie, title: movie.title, service: movie.streamingService, jwId: movie.jwId)
    }
}

extension FocusedValues {
    /// Set by every show and movie tile while it has focus; read by `RootTabView`.
    @Entry var claudeSubject: TVClaudeSubject?
}

extension View {
    /// Hosts the Ask Claude bar over this screen. The root passes `inCover: false`; full-screen covers pass true so
    /// the bar shows above them while they are up.
    func claudeBarHost(inCover: Bool) -> some View {
        modifier(TVClaudeBarHost(inCover: inCover))
    }

    /// Keeps the Ask Claude bar from opening while this view is up (video players own Play/Pause).
    func claudeBarBlocked() -> some View {
        modifier(TVClaudeBarBlock())
    }

    /// Publishes this tile as the thing Claude should act on while it (or something inside it) has focus.
    func claudeSubject(_ subject: TVClaudeSubject) -> some View {
        focusedValue(\.claudeSubject, subject)
    }
}

/// The Ask Claude bar: a talk-to-your-lists agent at the bottom of the TV. Alex holds Play/Pause (or picks
/// "Ask Claude" in a show's menu), dictates with the Siri button into the bar's text field, and the request goes to
/// `/api/agent` with the highlighted tile as `tvContext`. The conversation carries on until it has been idle for
/// `resetAfter`, so follow-ups like "and the next one too" work.
@MainActor @Observable
final class TVClaude {
    private(set) var isOpen = false
    /// The tile that was highlighted when the bar opened (nil = nothing specific).
    private(set) var subject: TVClaudeSubject?
    /// Tab the bar was opened on, sent as `tvContext.screen`.
    private(set) var screen: String = ""
    /// Full-screen covers (show detail) currently up; the bar draws in the topmost one, not under it.
    var coverDepth = 0
    /// Screens where holding Play/Pause belongs to something else (the News video player).
    var blockDepth = 0
    /// Bumped to pull focus back to the bar's text field (Play/Pause held while the bar is already open).
    private(set) var focusRequest = 0
    let session: ChatSession

    @ObservationIgnored private let movies: MoviesStore
    @ObservationIgnored private var lastActivity: Date?
    @ObservationIgnored private var handledToolCalls: Set<String> = []

    static let resetAfter: TimeInterval = 10 * 60

    init(settings: AppSettings, store: ShowStore, movies: MoviesStore) {
        self.movies = movies
        session = ChatSession(target: .agent, client: ChatClient(), storage: ChatStorage(directory: FileLocations.chatDirectory
            .appending(path: "tv", directoryHint: .isDirectory)), settings: settings, store: store)
    }

    var isAvailable: Bool { session.isAvailable }

    /// The newest assistant reply's text (what the bar shows).
    var lastReply: String? {
        guard let message = session.messages.last(where: { $0.role == .assistant }) else { return nil }
        let text = message.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// Tool rows of the reply in flight, for "Updating status…" while Claude works.
    var activeToolLabel: String? {
        guard session.isBusy, let message = session.messages.last, message.role == .assistant,
              let tool = message.toolParts.last(where: \.isInFlight) else { return nil }
        return ToolDisplay.name(for: tool.toolName)
    }

    var lastUserText: String? { session.messages.last(where: { $0.role == .user })?.plainText }

    func open(subject: TVClaudeSubject?, screen: String) {
        guard blockDepth == 0 else { return }
        if let lastActivity, Date().timeIntervalSince(lastActivity) > Self.resetAfter {
            Task { await session.clear() }
        }
        self.subject = subject
        self.screen = screen
        isOpen = true
    }

    /// Alex moved focus back up into the app with the bar open: follow the newly highlighted tile.
    func retarget(_ subject: TVClaudeSubject, screen: String) {
        guard isOpen else { return }
        self.subject = subject
        self.screen = screen
    }

    func refocus() {
        guard blockDepth == 0 else { return }
        focusRequest &+= 1
    }

    func close() {
        isOpen = false
    }

    func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !session.isBusy else { return }
        var context: [String: JSONValue] = ["screen": .string(screen)]
        if let subject {
            context["kind"] = .string(subject.kind.rawValue)
            context["title"] = .string(subject.title)
            if let service = subject.service { context["service"] = .string(service) }
            if let jwId = subject.jwId { context["jwId"] = .string(jwId) }
        }
        session.extraBody = ["tvContext": .object(context)]
        lastActivity = Date()
        await session.send(trimmed)
        lastActivity = Date()
        await refreshMoviesIfChanged()
    }

    /// `ChatSession` refreshes the show store after show tools; movie changes need the Movies store reloaded too.
    private func refreshMoviesIfChanged() async {
        guard let message = session.messages.last, message.role == .assistant else { return }
        let fresh = message.toolParts.filter { $0.toolName == "hide_movie" && handledToolCalls.insert($0.toolCallId).inserted }
        if !fresh.isEmpty { await movies.load() }
    }
}

private struct TVClaudeBarHost: ViewModifier {
    let inCover: Bool
    @Environment(TVClaude.self) private var claude

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if claude.isOpen, inCover || claude.coverDepth == 0 {
                    TVClaudeBar()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(TVMotion.notice, value: claude.isOpen)
            .onAppear { if inCover { claude.coverDepth += 1 } }
            .onDisappear { if inCover { claude.coverDepth = max(0, claude.coverDepth - 1) } }
    }
}

private struct TVClaudeBarBlock: ViewModifier {
    @Environment(TVClaude.self) private var claude

    func body(content: Content) -> some View {
        content
            .onAppear { claude.blockDepth += 1; claude.close() }
            .onDisappear { claude.blockDepth = max(0, claude.blockDepth - 1) }
    }
}
