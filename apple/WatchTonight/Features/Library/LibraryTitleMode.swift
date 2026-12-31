#if os(iOS)
import SwiftUI

/// Title mode per UI-SPEC §6.1: iPhone `.large` (collapses), iPad `.inlineLarge`; pushed lists use `.inline`.
struct LibraryTitleMode: ViewModifier {
    var inline = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        content.toolbarTitleDisplayMode(inline ? .inline : (sizeClass == .compact ? .large : .inlineLarge))
    }
}
#else
import SwiftUI

/// Title mode per UI-SPEC §6.1: Mac/visionOS `.inlineLarge`; pushed lists use `.inline`.
struct LibraryTitleMode: ViewModifier {
    var inline = false

    func body(content: Content) -> some View {
        content.toolbarTitleDisplayMode(inline ? .inline : .inlineLarge)
    }
}
#endif
