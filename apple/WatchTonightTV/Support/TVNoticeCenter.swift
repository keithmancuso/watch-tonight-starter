import Accessibility
import Observation
import WatchTonightKit

/// Top-center transient notice (UI-SPEC §9/§11): mutation failures with Retry. One at a time, 8 s,
/// never auto-dismissed while VoiceOver is on.
@Observable
final class TVNoticeCenter {
    struct Notice: Identifiable, Equatable {
        let id: UUID
        var text: String
        var systemImage: String
        var retry: StoreError.Retry?
    }

    static let dismissAfter: Duration = .seconds(8)

    private(set) var current: Notice?
    @ObservationIgnored private var dismissTask: Task<Void, Never>?
    @ObservationIgnored private var lastEventID: UUID?

    /// Call from `onChange(of: store.lastEvent?.id)`.
    func handle(_ event: StoreEvent?, holdForVoiceOver: Bool) {
        guard let event, event.id != lastEventID else { return }
        lastEventID = event.id
        switch event.kind {
        case .mutationFailed(let error):
            show(Notice(id: UUID(), text: error.message, systemImage: "exclamationmark.triangle", retry: error.retry),
                 hold: holdForVoiceOver)
            AccessibilityNotification.Announcement(error.message).post()
        default:
            break
        }
    }

    func show(_ notice: Notice, hold: Bool) {
        dismissTask?.cancel()
        current = notice
        guard !hold else { return }
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: Self.dismissAfter)
            guard !Task.isCancelled else { return }
            self?.current = nil
        }
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        current = nil
    }
}
