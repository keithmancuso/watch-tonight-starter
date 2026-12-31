import SwiftUI
import WatchTonightKit

/// iOS toolbar for list screens (UI-SPEC §6.1). iPhone: leading gear (Settings sheet), trailing watcher menu
/// (glyph only) and the TV remote. iPad regular: TV remote and watcher menu (glyph + name). Manual refresh lives in the watcher
/// menu, pull-to-refresh and ⌘R — there is no toolbar Refresh button (removed 2026-09-02).
struct PlatformToolbarItems: ToolbarContent {
    let context: ToolbarContext

    init(context: ToolbarContext) {
        self.context = context
    }

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            CompactOnly { SettingsButton() }
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            TVRemoteButton()
        }
        ToolbarItem(placement: .topBarTrailing) {
            WatcherMenu()
        }
    }
}

/// Renders its content only on compact width (iPhone, Slide Over).
private struct CompactOnly<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        if PhoneLayout.isCompact(sizeClass) { content() }
    }
}
