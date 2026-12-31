import AppKit
import SwiftUI

/// Invisible AppKit view laid over the grid. Scrolls the enclosing `NSScrollView` (SwiftUI's `ScrollView`) so
/// a grid-space rect becomes visible, and reports the visible height for Page Up/Down. Flipped so grid (top-left)
/// coordinates map 1:1.
struct MacScrollAnchor: NSViewRepresentable {
    struct Request: Equatable {
        var id = UUID()
        var rect: CGRect
    }

    var request: Request?
    var onVisibleHeight: (CGFloat) -> Void

    func makeNSView(context: Context) -> FlippedView {
        let view = FlippedView()
        view.onVisibleHeight = onVisibleHeight
        return view
    }

    func updateNSView(_ view: FlippedView, context: Context) {
        view.onVisibleHeight = onVisibleHeight
        guard let request, request != view.lastRequest else { return }
        view.lastRequest = request
        view.scrollToVisible(request.rect.insetBy(dx: 0, dy: -24))
    }

    final class FlippedView: NSView {
        var lastRequest: Request?
        var onVisibleHeight: ((CGFloat) -> Void)?

        override var isFlipped: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            reportVisibleHeight()
        }

        override func layout() {
            super.layout()
            reportVisibleHeight()
        }

        private func reportVisibleHeight() {
            guard let height = enclosingScrollView?.contentView.bounds.height, height > 0 else { return }
            onVisibleHeight?(height)
        }
    }
}
