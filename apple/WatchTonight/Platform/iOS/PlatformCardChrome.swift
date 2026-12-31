import SwiftUI

/// iOS card chrome (UI-SPEC §4): pointer/trackpad hover lifts the card on iPad.
struct PlatformCardChrome: ViewModifier {
    init() {}

    func body(content: Content) -> some View {
        content.hoverEffect(.lift)
    }
}
