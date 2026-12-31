import AppKit
import SwiftUI
import WatchTonightKit

/// macOS lifecycle hooks on the window root: window tabbing off, dock badge (D33), debug screenshot hook.
struct PlatformLifecycle: ViewModifier {
    @Environment(ShowStore.self) private var store
    @Environment(AppSettings.self) private var settings

    func body(content: Content) -> some View {
        content
            .onAppear { NSWindow.allowsAutomaticWindowTabbing = false }
            .onChange(of: DockBadgeController.state(store: store, settings: settings), initial: true) { _, state in
                DockBadgeController.apply(state)
            }
            .modifier(DebugScreenshotHook())
    }
}
