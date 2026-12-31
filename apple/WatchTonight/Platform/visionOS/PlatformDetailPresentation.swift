import SwiftUI
import WatchTonightKit

/// visionOS detail presentation (UI-SPEC §14): page-sized sheet hosting the pager.
struct PlatformDetailPresentation: ViewModifier {
    @Binding var request: DetailRequest?
    @Binding var path: [StackRoute]
    let namespace: Namespace.ID

    init(request: Binding<DetailRequest?>, path: Binding<[StackRoute]>, namespace: Namespace.ID) {
        _request = request
        _path = path
        self.namespace = namespace
    }

    func body(content: Content) -> some View {
        content.sheet(item: $request) { request in
            ShowPagerView(list: request.list, initialID: request.current, presentation: .sheet)
                .presentationSizing(.page)
        }
    }
}
