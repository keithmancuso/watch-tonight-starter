import QuickLook
import SwiftUI
import WatchTonightKit

/// macOS grid behaviour (UI-SPEC §8): one focusable container, arrow keys (↑/↓ by column count), Return opens,
/// Space Quick Looks the cached artwork, Home/End/Page Up/Down, type-select (0.8 s buffer), click-to-select,
/// ⌘C copies the selected show's link. `ShowGridView` draws the selection ring and publishes `gridSelection` /
/// `focusedShow`. Geometry comes from the cards' reported frames (`MacGridLayout`), so the selection can scroll
/// to rows that are not instantiated.
struct PlatformGridBehavior: ViewModifier {
    @Binding var selection: Show.ID?
    let shows: [Show]
    let onActivate: (Show) -> Void

    @FocusState private var gridFocused: Bool
    @State private var layout = MacGridLayout()
    @State private var scrollRequest: MacScrollAnchor.Request?
    @State private var visibleHeight: CGFloat = 0
    @State private var typeSelect = MacTypeSelect()
    @State private var quickLookURL: URL?

    init(selection: Binding<Show.ID?>, shows: [Show], onActivate: @escaping (Show) -> Void) {
        _selection = selection
        self.shows = shows
        self.onActivate = onActivate
    }

    private var selectedIndex: Int? { selection.flatMap { id in shows.firstIndex { $0.id == id } } }
    private var selectedShow: Show? { selectedIndex.map { shows[$0] } }

    func body(content: Content) -> some View {
        content
            .environment(\.macGridCardEvents, MacGridCardEvents(cardClicked: select(cardID:)))
            .overlayPreferenceValue(MacCardAnchorKey.self) { anchors in
                GeometryReader { geometry in
                    let frames = anchors.mapValues { geometry[$0] }
                    MacScrollAnchor(request: scrollRequest) { visibleHeight = $0 }
                        .onChange(of: frames, initial: true) { _, frames in layout = MacGridLayout(frames: frames) }
                }
                .allowsHitTesting(false)
            }
            .focusable(true, interactions: [.activate, .edit])
            .focusEffectDisabled()
            .focused($gridFocused)
            .onMoveCommand(perform: move)
            .onKeyPress(.return) { activate(); return .handled }
            .onKeyPress(.space) { quickLook(); return .handled }
            .onKeyPress(.home) { jump(to: 0); return .handled }
            .onKeyPress(.end) { jump(to: shows.count - 1); return .handled }
            .onKeyPress(.pageUp) { page(-1); return .handled }
            .onKeyPress(.pageDown) { page(+1); return .handled }
            .onKeyPress(characters: .alphanumerics, phases: .down) { press in
                typeSelect.append(press.characters)
                guard let index = typeSelect.match(in: shows.map(\.title), after: selectedIndex) else { return .ignored }
                jump(to: index)
                return .handled
            }
            .quickLookPreview($quickLookURL)
            .copyable(selectedShow.map { [$0.ref] } ?? [])
            .onChange(of: shows.map(\.id)) { _, ids in
                if let selection, !ids.contains(selection) { self.selection = nil }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Shows"))
            .accessibilityValue(Text("\(shows.count) shows"))
    }

    // MARK: - Selection

    private func select(cardID: UUID) {
        guard let index = layout.index(of: cardID), shows.indices.contains(index) else { return }
        selection = shows[index].id
        gridFocused = true
    }

    private func jump(to index: Int) {
        guard shows.indices.contains(index) else { return }
        selection = shows[index].id
        if let frame = layout.frame(at: index) { scrollRequest = MacScrollAnchor.Request(rect: frame) }
    }

    private func move(_ direction: MoveCommandDirection) {
        guard !shows.isEmpty else { return }
        guard let current = selectedIndex else { jump(to: 0); return }
        let step: Int
        switch direction {
        case .left: step = -1
        case .right: step = 1
        case .up: step = -layout.columns
        case .down: step = layout.columns
        @unknown default: return
        }
        let target = current + step
        if shows.indices.contains(target) {
            jump(to: target)
        } else if direction == .down, current / layout.columns < (shows.count - 1) / layout.columns {
            jump(to: shows.count - 1)              // last, shorter row
        }
    }

    private func page(_ direction: Int) {
        let rows = layout.rowsPerPage(visibleHeight: visibleHeight)
        let current = selectedIndex ?? 0
        let target = current + direction * rows * layout.columns
        jump(to: min(max(target, 0), shows.count - 1))
    }

    private func activate() {
        if let show = selectedShow { onActivate(show) }
    }

    private func quickLook() {
        guard let show = selectedShow else { return }
        Task { quickLookURL = await MacArtworkQuickLook.fileURL(for: show) }
    }
}

/// Type-select buffer: characters typed within 0.8 s accumulate; a pause starts a new prefix.
struct MacTypeSelect {
    private(set) var buffer = ""
    private var lastKeystroke = Date.distantPast
    static let timeout: TimeInterval = 0.8

    mutating func append(_ characters: String) {
        let now = Date.now
        if now.timeIntervalSince(lastKeystroke) > Self.timeout { buffer = "" }
        lastKeystroke = now
        buffer += characters.lowercased()
    }

    /// First title with the buffered prefix, searching after `current` and wrapping around.
    func match(in titles: [String], after current: Int?) -> Int? {
        guard !buffer.isEmpty, !titles.isEmpty else { return nil }
        let start = buffer.count == 1 ? ((current ?? -1) + 1) % titles.count : (current ?? 0)
        for offset in 0..<titles.count {
            let index = (start + offset) % titles.count
            if titles[index].lowercased().hasPrefix(buffer) { return index }
        }
        return nil
    }
}
