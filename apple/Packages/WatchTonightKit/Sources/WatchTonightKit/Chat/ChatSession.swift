import Foundation
import Observation

/// One conversation (agent or per-show). Owns the transcript, the in-flight stream, and persistence (§6).
@MainActor @Observable
public final class ChatSession {
    public private(set) var target: ChatTarget
    public private(set) var messages: [UIMessage] = []
    public private(set) var status: Status = .idle
    public private(set) var isLoaded = false
    /// Set when a reply finishes while `isPresented == false`; cleared when presented.
    public private(set) var hasUnreadReply = false
    public var isPresented = false { didSet { if isPresented { hasUnreadReply = false } } }
    public var draft = ""
    /// Extra body fields sent with every request (the Apple TV puts the highlighted show here as `tvContext`).
    public var extraBody: [String: JSONValue] = [:]

    public enum Status: Sendable, Equatable { case idle, submitted, streaming, error(String) }

    @ObservationIgnored private let client: ChatClient
    @ObservationIgnored let storage: ChatStorage
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private weak var store: ShowStore?
    @ObservationIgnored let clock: any Clock
    @ObservationIgnored private var streamTask: Task<Void, Never>?
    @ObservationIgnored var saveTask: Task<Void, Never>?
    @ObservationIgnored private var lastSentText: String?

    static let saveDebounce: Duration = .milliseconds(300)

    public init(target: ChatTarget, client: ChatClient, storage: ChatStorage, settings: AppSettings, store: ShowStore?,
                clock: any Clock = SystemClock()) {
        self.target = target
        self.client = client
        self.storage = storage
        self.settings = settings
        self.store = store
        self.clock = clock
    }

    // MARK: - Derived

    public var isBusy: Bool { status == .submitted || status == .streaming }
    /// Chat is configured (web app URL + toggle).
    public var isAvailable: Bool { settings.chatEnabled && settings.webAppURL != nil }
    public var canSend: Bool { !isBusy && isAvailable && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    public var errorText: String? { if case .error(let text) = status { return text } else { return nil } }
    /// The last user message's text (for Retry).
    public var lastUserText: String? { messages.last(where: { $0.role == .user })?.plainText ?? lastSentText }

    // MARK: - Lifecycle

    public func load() async {
        guard !isLoaded else { return }
        let loaded = await storage.load(target.storageKey)
        if !isLoaded {
            messages = loaded.map { $0.finalizingStreamingParts() }
            isLoaded = true
        }
    }

    /// Appends the user message, streams the reply, persists after the user append and on finish.
    public func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isBusy else { return }
        guard let webAppURL = settings.webAppURL, settings.chatEnabled else {
            status = .error(ChatError.disabled.localizedDescription)
            return
        }
        if !isLoaded { await load() }
        lastSentText = trimmed
        if draft.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed { draft = "" }
        var userMessage = UIMessage.user(trimmed)
        userMessage.createdAt = clock.now
        messages.append(userMessage)
        let outgoing = Self.sanitizedHistory(messages)   // prior turns + the new message, app-only metadata stripped
        status = .submitted
        scheduleSave()

        let request = ChatRequest(endpoint: target.endpoint(webAppURL: webAppURL), chatId: target.storageKey,
                                  messages: outgoing, showContext: target.showContext, extraBody: extraBody)
        let assistantID = UUID().uuidString
        messages.append(UIMessage(id: assistantID, role: .assistant, parts: []))
        let task = Task { [client] in
            await self.consume(client.stream(request), messageID: assistantID)
        }
        streamTask = task
        await task.value
        if streamTask == task { streamTask = nil }
    }

    /// Cancels the stream, keeps partial text, returns to `.idle`.
    public func stop() {
        guard let task = streamTask else { return }
        streamTask = nil
        task.cancel()
        finalizeAssistant(error: nil)
        status = .idle
        persistNow()
    }

    /// Re-sends the last user message (dropping it and any later assistant message).
    public func retryLast() async {
        guard !isBusy, let text = lastUserText else { return }
        if let index = messages.lastIndex(where: { $0.role == .user }) { messages.removeSubrange(index...) }
        status = .idle
        await send(text)
    }

    /// Stops any stream, drops the transcript, and deletes the history file. Waits for an in-flight save to settle
    /// first so it cannot land after the delete and resurrect the transcript.
    public func clear() async {
        stop()
        messages = []
        status = .idle
        hasUnreadReply = false
        await cancelPendingSave()
        await storage.delete(target.storageKey)
    }

    public func dismissError() {
        if case .error = status { status = .idle }
    }

    /// Adopts a refreshed target for the same conversation (same `storageKey`), so a cached show session sends the
    /// show's current progress as its spoiler boundary after a scrape moved it. Other keys are ignored.
    public func updateTarget(_ newTarget: ChatTarget) {
        guard newTarget.storageKey == target.storageKey, newTarget != target else { return }
        target = newTarget
    }

    // MARK: - Streaming

    private func consume(_ stream: AsyncThrowingStream<UIMessageChunk, any Error>, messageID: String) async {
        var reducer = UIMessageReducer(messageID: messageID)
        do {
            for try await chunk in stream {
                if Task.isCancelled { return }
                if status == .submitted { status = .streaming }
                let outcome = reducer.apply(chunk)
                publish(reducer.message)
                if case .toolOutputAvailable(let toolCallId, _, _) = chunk, reducer.tool(toolCallId)?.isMutating == true {
                    let store = self.store
                    Task { @MainActor in await store?.refresh(.afterMutation) }
                }
                switch outcome {
                case .continueStreaming: continue
                case .finished: finish()
                case .failed(let errorText): fail(errorText)
                case .aborted: finalizeAssistant(error: nil); status = .idle; persistNow()
                }
                return
            }
            if Task.isCancelled { return }
            finish()   // EOF without a finish chunk
        } catch {
            if Task.isCancelled { return }
            let chatError = ChatError(transportError: error)
            if chatError == .cancelled { finalizeAssistant(error: nil); status = .idle; persistNow(); return }
            fail(chatError.localizedDescription)
        }
    }

    private func publish(_ message: UIMessage) {
        guard let index = messages.indices.last, messages[index].role == .assistant else { return }
        messages[index] = message
    }

    private func finish() {
        finalizeAssistant(error: nil)
        status = .idle
        hasUnreadReply = !isPresented
        persistNow()
        Log.chat.info("Reply finished for \(self.target.storageKey, privacy: .public)")
    }

    private func fail(_ errorText: String) {
        finalizeAssistant(error: errorText)
        status = .error(errorText)
        persistNow()
        Log.chat.error("Chat failed for \(self.target.storageKey, privacy: .public): \(errorText, privacy: .public)")
    }

    /// Marks streaming parts done; drops an assistant placeholder with nothing to show, else records the error marker.
    private func finalizeAssistant(error: String?) {
        guard let index = messages.indices.last, messages[index].role == .assistant else { return }
        var message = messages[index].finalizingStreamingParts()
        if !message.hasVisibleContent {
            messages.remove(at: index)
            return
        }
        message.errorText = error
        messages[index] = message
    }
}
