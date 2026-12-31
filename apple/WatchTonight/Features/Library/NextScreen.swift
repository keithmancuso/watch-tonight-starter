import SwiftUI
import WatchTonightKit

/// Up Next grid + "Waiting for Next Season" (UI-SPEC §6.1).
struct NextScreen: View {
    @Environment(ShowStore.self) private var store

    var body: some View {
        LibraryScreen(
            tab: .next,
            primary: store.lists.upNext,
            secondary: store.lists.waitingForNextSeason,
            secondaryTitle: "Waiting for Next Season",
            secondarySymbol: "clock",
            emptyKind: .nothingQueued
        )
    }
}
