#if os(macOS)
import SwiftUI

/// Done list styling (UI-SPEC §6.2, D24). macOS: `.inset` with alternating row backgrounds.
struct DoneListStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listStyle(.inset)
            .alternatingRowBackgrounds(.enabled)
    }
}
#else
import SwiftUI
import WatchTonightKit

/// Done list styling (UI-SPEC §6.2, D24). iOS/visionOS: inset grouped on the app canvas with card-colored rows.
struct DoneListStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .listSectionSpacing(WTSpacing.xxl)
    }
}
#endif
