import SwiftUI
import WatchTonightKit

/// macOS chrome around the root `TabView` (UI-SPEC §8): minimum 880×560 with the 1280×820 default as the ideal
/// size (the main `WindowGroup` has no `defaultSize`; the window opens at the root's ideal size), sidebar status
/// footer, and external events preferring the frontmost window so links never spawn a second one.
struct PlatformTabViewChrome: ViewModifier {
    func body(content: Content) -> some View {
        content
            .tabViewSidebarFooter { StatusFooter() }
            .frame(minWidth: 880, idealWidth: 1280, minHeight: 560, idealHeight: 820)
            .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
    }
}
