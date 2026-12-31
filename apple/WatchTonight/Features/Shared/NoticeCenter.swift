import Accessibility
import Foundation
import Observation
import WatchTonightKit

/// One transient notice at a time (latest wins). Dismisses after 8 s — never while VoiceOver is on (D10).
/// Fed from `ShowStore.lastEvent` by `RootTabView`; any feature may also post its own (e.g. undo).
@MainActor @Observable
final class NoticeCenter {
    struct Notice: Identifiable, Equatable {
        enum Tone: Equatable { case info, failure }

        let id = UUID()
        var text: String
        var systemImage: String
        var tone: Tone
        var actionTitle: String?
        @ObservationIgnored var action: (@MainActor () -> Void)?

        static func == (lhs: Notice, rhs: Notice) -> Bool { lhs.id == rhs.id }
    }

    private(set) var current: Notice?
    /// Set by the root view from `accessibilityVoiceOverEnabled`; suppresses the auto-dismiss timer.
    var voiceOverRunning = false
    @ObservationIgnored private var dismissTask: Task<Void, Never>?
    @ObservationIgnored private var lastEventID: UUID?

    static let autoDismiss: Duration = .seconds(8)

    func post(_ notice: Notice) {
        dismissTask?.cancel()
        current = notice
        AccessibilityNotification.Announcement(notice.text).post()
        guard !voiceOverRunning else { return }
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: Self.autoDismiss)
            guard !Task.isCancelled else { return }
            self?.dismiss(notice.id)
        }
    }

    func dismiss(_ id: UUID? = nil) {
        guard let current, id == nil || current.id == id else { return }
        dismissTask?.cancel()
        self.current = nil
    }

    /// Maps store events to notices. Only mutation failures surface here; refresh/offline state lives in the
    /// title area (UI-SPEC §1.6).
    func handle(_ event: StoreEvent?, store: ShowStore) {
        guard let event, event.id != lastEventID else { return }
        lastEventID = event.id
        guard case .mutationFailed(let error) = event.kind else { return }
        var action: (@MainActor () -> Void)?
        if let retry = error.retry {
            action = { Task { await store.retry(retry) } }
        }
        post(Notice(
            text: error.message.isEmpty ? "Couldn't save change" : error.message,
            systemImage: "exclamationmark.triangle",
            tone: .failure,
            actionTitle: action == nil ? nil : "Retry",
            action: action
        ))
    }
}
