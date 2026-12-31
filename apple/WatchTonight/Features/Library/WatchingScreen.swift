import SwiftUI
import WatchTonightKit

/// Watching grid + "Waiting for Next Episode" (UI-SPEC §6.1).
struct WatchingScreen: View {
    @Environment(ShowStore.self) private var store

    var body: some View {
        LibraryScreen(
            tab: .watching,
            primary: store.lists.watching,
            secondary: store.lists.waitingForNextEpisode,
            secondaryTitle: "Waiting for Next Episode",
            secondarySymbol: "hourglass",
            emptyKind: .nothingWatching
        )
    }
}
