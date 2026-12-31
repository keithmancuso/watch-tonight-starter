import SwiftUI
import WatchTonightKit

/// Per-tab `NavigationStack(path: [StackRoute])` (UI-SPEC §2). The path is persisted per window as Data via
/// `@SceneStorage`; detail requests from the tab's screens arrive through the `openDetail` environment action
/// and are presented by `PlatformDetailPresentation` (sheet/cover on iOS & visionOS, push on macOS). Home's
/// tray headers push `StackRoute.list` directly.
struct DestinationStack<Root: View>: View {
    let selection: RootSelection
    @ViewBuilder var root: () -> Root

    @State private var path: [StackRoute] = []
    @State private var detailRequest: DetailRequest?
    @State private var removing: Show?
    @SceneStorage private var pathData: Data?
    @Namespace private var namespace
    @Environment(\.pendingDetail) private var pendingDetail
    @Environment(ShowStore.self) private var store

    init(selection: RootSelection, @ViewBuilder root: @escaping () -> Root) {
        self.selection = selection
        self.root = root
        _pathData = SceneStorage("path.\(selection.rawValue)")
    }

    var body: some View {
        NavigationStack(path: $path) {
            root()
                .navigationDestination(for: StackRoute.self) { route in
                    switch route {
                    case .show(let ref): ShowDetailView(ref: ref)
                    case .list(let list): HomeListScreen(list: list)
                    case .done: DoneScreen()
                    }
                }
        }
        .modifier(PlatformDetailPresentation(request: $detailRequest, path: $path, namespace: namespace))
        .environment(\.openDetail, OpenDetailAction { detailRequest = $0 })
        .environment(\.destinationTab, selection.tab)
        .environment(\.removeShow, RemoveShowAction { removing = $0 })
        .confirmationDialog(
            Text("Remove “\(removing?.title ?? "")”?"),
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            titleVisibility: .visible,
            presenting: removing
        ) { show in
            Button("Remove", role: .destructive) {
                Task { await store.delete(show) }
            }
        } message: { show in
            Text("This removes the show and its progress from Watch Tonight. The next scrape adds it back if it is still in your \(show.streamingService.displayName) continue-watching list. To hide it for good, move it to Not Interested instead.")
        }
        .environment(\.zoomNamespace, namespace)
        .onAppear(perform: restorePath)
        .task { await pushDebugList() }
        .onChange(of: pendingDetail?.id, initial: true) { _, _ in
            guard let pendingDetail, pendingDetail.tab == selection.tab else { return }
            detailRequest = pendingDetail.request
        }
        .onChange(of: path) { _, newValue in
            pathData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue)
        }
    }

    /// DEBUG `--wt-list <HomeList rawValue>`: push that Home list once the tab is on screen (screenshots).
    private func pushDebugList() async {
        #if DEBUG
        let arguments = CommandLine.arguments
        guard selection == .tab(.home), path.isEmpty,
              let index = arguments.firstIndex(of: "--wt-list"), index + 1 < arguments.count,
              let list = HomeList(rawValue: arguments[index + 1]) else { return }
        try? await Task.sleep(for: .milliseconds(500))
        if !Task.isCancelled, path.isEmpty { path = [.list(list)] }
        #endif
    }

    private func restorePath() {
        guard path.isEmpty, let pathData, let restored = try? JSONDecoder().decode([StackRoute].self, from: pathData) else { return }
        path = restored
    }
}

extension EnvironmentValues {
    /// Namespace shared by grid cards (`wtZoomSource`) and the detail presentation (`wtZoomTransition`).
    @Entry var zoomNamespace: Namespace.ID?
}
