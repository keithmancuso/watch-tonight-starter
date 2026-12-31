import Foundation
import Observation
import WatchTonightKit

/// Owns every chat conversation in the app (UI-SPEC §7.1): the watchlist agent session plus an LRU cache of
/// three per-show companion sessions. Sessions keep streaming while their views are dismissed.
@MainActor @Observable
final class ChatStore {
    static let showSessionLimit = 3

    let agent: ChatSession

    @ObservationIgnored private let client: ChatClient
    @ObservationIgnored private let storage: ChatStorage
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private weak var store: ShowStore?
    /// Most recently used last. Not observed: `session(for:)` may run inside a view body.
    @ObservationIgnored private var showSessions: [ChatSession] = []

    init(settings: AppSettings, store: ShowStore, client: ChatClient = ChatClient(), storage: ChatStorage = ChatStorage()) {
        self.settings = settings
        self.store = store
        self.client = client
        self.storage = storage
        agent = ChatSession(target: .agent, client: client, storage: storage, settings: settings, store: store)
    }

    /// Chat is configured (`chatEnabled` + web app URL) — gates every chat surface.
    var isAvailable: Bool { agent.isAvailable }

    /// Any conversation currently streaming.
    var isBusy: Bool { agent.isBusy || showSessions.contains { $0.isBusy } }

    /// The companion session for a show, created on first use; the least recently used idle session is evicted
    /// once more than `showSessionLimit` exist (a streaming one is kept until it settles).
    func session(for show: Show) -> ChatSession {
        let target = ChatTarget.show(show)
        if let index = showSessions.firstIndex(where: { $0.target.storageKey == target.storageKey }) {
            let session = showSessions.remove(at: index)
            showSessions.append(session)
            return session
        }
        let session = ChatSession(target: target, client: client, storage: storage, settings: settings, store: store)
        showSessions.append(session)
        evictIfNeeded()
        return session
    }

    /// Stops every stream, drops every transcript, and deletes all history files.
    func clearAll() async {
        await agent.clear()
        for session in showSessions { await session.clear() }
        showSessions.removeAll()
        await storage.deleteAll()
    }

    private func evictIfNeeded() {
        while showSessions.count > Self.showSessionLimit {
            if let index = showSessions.firstIndex(where: { !$0.isBusy }) {
                showSessions.remove(at: index)
            } else {
                showSessions.removeFirst()
            }
        }
    }

    // MARK: - Fallback instances

    @ObservationIgnored private static var fallbacks: [ObjectIdentifier: ChatStore] = [:]

    /// One process-wide store per `ShowStore` for scenes that did not inject `\.chatStore` (see `ChatStoreReader`).
    static func fallback(settings: AppSettings, store: ShowStore) -> ChatStore {
        let key = ObjectIdentifier(store)
        if let existing = fallbacks[key] { return existing }
        let created = ChatStore(settings: settings, store: store)
        fallbacks[key] = created
        return created
    }
}
