import SwiftUI

/// Bounds of every instantiated card, reported by `PlatformCardChrome` and resolved by `PlatformGridBehavior`.
struct MacCardAnchorKey: PreferenceKey {
    static let defaultValue: [UUID: Anchor<CGRect>] = [:]

    static func reduce(value: inout [UUID: Anchor<CGRect>], nextValue: () -> [UUID: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// Grid → card events (click selection). Installed by `PlatformGridBehavior`; a no-op outside a grid.
struct MacGridCardEvents {
    var cardClicked: (UUID) -> Void = { _ in }
}

extension EnvironmentValues {
    @Entry var macGridCardEvents = MacGridCardEvents()
}

/// Derives the `LazyVGrid` geometry from the visible cards' frames (grid coordinate space). All cards share
/// one size, so `index = row × columns + column` follows from a frame's origin even for rows that are not
/// instantiated — which is what lets keyboard navigation scroll to offscreen shows.
struct MacGridLayout: Equatable {
    var frames: [UUID: CGRect] = [:]
    var cellSize: CGSize = .zero
    var columnPitch: CGFloat = 0
    var rowPitch: CGFloat = 0
    var columns = 1
    var origin: CGPoint = .zero

    var isReady: Bool { cellSize.width > 0 && cellSize.height > 0 }

    init() {}

    init(frames: [UUID: CGRect]) {
        self.frames = frames
        guard let first = frames.values.min(by: { ($0.minY, $0.minX) < ($1.minY, $1.minX) }) else { return }
        cellSize = first.size
        origin = CGPoint(x: first.minX, y: first.minY)
        let xs = Set(frames.values.map { $0.minX.rounded() }).sorted()
        let ys = Set(frames.values.map { $0.minY.rounded() }).sorted()
        columns = max(1, xs.count)
        columnPitch = xs.count > 1 ? xs[1] - xs[0] : first.width
        rowPitch = ys.count > 1 ? ys[1] - ys[0] : first.height
        if let firstRowMin = frames.values.filter({ abs($0.minY - first.minY) < 1 }).map(\.minX).min() {
            origin.x = firstRowMin
        }
        // A partially instantiated first row may under-count columns; rows above tell the truth.
        let firstRowCount = frames.values.count { abs($0.minY - first.minY) < 1 }
        columns = max(columns, firstRowCount)
    }

    /// Index of the card occupying `frame`, or nil before the layout is known.
    func index(of frame: CGRect) -> Int? {
        guard isReady, columnPitch > 0, rowPitch > 0 else { return nil }
        let column = Int(((frame.minX - origin.x) / columnPitch).rounded())
        let row = Int(((frame.minY - origin.y) / rowPitch).rounded())
        guard column >= 0, column < columns, row >= 0 else { return nil }
        return row * columns + column
    }

    func index(of cardID: UUID) -> Int? {
        frames[cardID].flatMap(index(of:))
    }

    /// Instantiated frame for `index` (nil when that row is not on screen).
    func visibleFrame(at index: Int) -> CGRect? {
        frames.values.first { self.index(of: $0) == index }
    }

    /// Computed frame for any index, instantiated or not.
    func frame(at index: Int) -> CGRect? {
        guard isReady else { return nil }
        let row = index / columns
        let column = index % columns
        return CGRect(
            x: origin.x + CGFloat(column) * columnPitch,
            y: origin.y + CGFloat(row) * rowPitch,
            width: cellSize.width,
            height: cellSize.height
        )
    }

    /// Rows that fit in `visibleHeight` (≥ 1) — the Page Up/Down step.
    func rowsPerPage(visibleHeight: CGFloat) -> Int {
        guard rowPitch > 0 else { return 1 }
        return max(1, Int(visibleHeight / rowPitch))
    }
}
