import SwiftUI
import WatchTonightKit

/// macOS detail presentation (D25): the requested show is pushed onto the tab's `NavigationStack` path. The
/// request's ordered list is kept so Show ▸ Previous/Next Show (⌥⌘←/→) page by replacing the top of the path.
struct PlatformDetailPresentation: ViewModifier {
    @Binding var request: DetailRequest?
    @Binding var path: [StackRoute]
    let namespace: Namespace.ID

    @Environment(ShowStore.self) private var store
    @State private var sequence: [Show.ID] = []

    init(request: Binding<DetailRequest?>, path: Binding<[StackRoute]>, namespace: Namespace.ID) {
        _request = request
        _path = path
        self.namespace = namespace
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: request) { _, request in
                guard let request else { return }
                present(request)
                self.request = nil
            }
            .focusedSceneValue(\.detailNavigation, navigation)
    }

    private func present(_ request: DetailRequest) {
        guard let ref = store.show(withID: request.current)?.ref else { return }
        sequence = request.list
        if let top = path.last?.showRef, sequence.contains(top.id) {
            path[path.count - 1] = .show(ref)   // paging within the same list replaces instead of stacking
        } else {
            path.append(.show(ref))
        }
    }

    private var navigation: DetailNavigationActions? {
        guard let top = path.last?.showRef, let index = sequence.firstIndex(of: top.id) else { return nil }
        let previousID = index > 0 ? sequence[index - 1] : nil
        let nextID = index + 1 < sequence.count ? sequence[index + 1] : nil
        return DetailNavigationActions(
            previous: previousID.map { id in { show(id) } },
            next: nextID.map { id in { show(id) } }
        )
    }

    private func show(_ id: Show.ID) {
        guard let ref = store.show(withID: id)?.ref, path.last?.showRef != nil else { return }
        path[path.count - 1] = .show(ref)
    }
}
