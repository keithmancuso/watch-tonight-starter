#if os(iOS)
import SwiftUI
import WatchTonightKit

/// Toolbar button that opens the Samsung TV remote as a sheet (iPhone and iPad).
struct TVRemoteButton: View {
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Label("TV Remote", systemImage: "av.remote")
                .labelStyle(.iconOnly)
        }
        .accessibilityHint(Text("Opens a remote for the TV"))
        .sheet(isPresented: $isPresented) {
            TVRemoteScreen()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}
#endif
