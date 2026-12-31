import SwiftUI
import UIKit

/// Calls `action` when Play/Pause is held (≥ `minimumDuration`) anywhere in the window. A tap still reaches the
/// focused view's `onPlayPauseCommand` (open in the streaming app); a recognized hold cancels that press so the tile
/// does not also open. Used to open the Ask Claude bar (2026-12-24).
struct PlayPauseHold: UIViewRepresentable {
    var minimumDuration: TimeInterval = 0.6
    let action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeUIView(context: Context) -> HostView {
        let view = HostView()
        view.coordinator = context.coordinator
        view.minimumDuration = minimumDuration
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: HostView, context: Context) {
        context.coordinator.action = action
    }

    static func dismantleUIView(_ uiView: HostView, coordinator: Coordinator) {
        uiView.detach()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }

        @objc func handle(_ recognizer: UILongPressGestureRecognizer) {
            if recognizer.state == .began { action() }
        }

        // Live alongside SwiftUI's own recognizers (focus, select, menu).
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }

    /// Installs the recognizer on the window once it is in one, so it sees Play/Pause wherever focus is.
    final class HostView: UIView {
        weak var coordinator: Coordinator?
        var minimumDuration: TimeInterval = 0.6
        private var recognizer: UILongPressGestureRecognizer?
        private weak var installedOn: UIWindow?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let window, installedOn !== window, let coordinator else { return }
            detach()
            let recognizer = UILongPressGestureRecognizer(target: coordinator, action: #selector(Coordinator.handle(_:)))
            recognizer.allowedPressTypes = [NSNumber(value: UIPress.PressType.playPause.rawValue)]
            recognizer.allowedTouchTypes = []
            recognizer.minimumPressDuration = minimumDuration
            recognizer.delegate = coordinator
            window.addGestureRecognizer(recognizer)
            self.recognizer = recognizer
            installedOn = window
        }

        func detach() {
            if let recognizer { installedOn?.removeGestureRecognizer(recognizer) }
            recognizer = nil
            installedOn = nil
        }
    }
}
