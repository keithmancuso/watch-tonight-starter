import SwiftUI
import WatchTonightKit

/// iOS detail presentation (UI-SPEC §6.5): iPhone compact → `fullScreenCover`; iPad regular → `.sheet` with
/// `.presentationSizing(.page)`; both zoom from the card whose id matches the current page.
struct PlatformDetailPresentation: ViewModifier {
    @Binding var request: DetailRequest?
    @Binding var path: [StackRoute]
    let namespace: Namespace.ID

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var currentID: Show.ID?

    init(request: Binding<DetailRequest?>, path: Binding<[StackRoute]>, namespace: Namespace.ID) {
        _request = request
        _path = path
        self.namespace = namespace
    }

    func body(content: Content) -> some View {
        content
            .fullScreenCover(item: coverRequest) { request in
                pager(request, presentation: .cover)
            }
            .sheet(item: sheetRequest) { request in
                pager(request, presentation: .sheet)
                    .presentationSizing(.page)
            }
            .onChange(of: request?.id) { _, id in currentID = id }
    }

    private func pager(_ request: DetailRequest, presentation: DetailPresentationStyle) -> some View {
        ShowPagerView(list: request.list, initialID: request.current, presentation: presentation) { currentID = $0 }
            .modifier(ZoomTransition(sourceID: currentID ?? request.current, namespace: namespace, reduceMotion: reduceMotion))
    }

    private var coverRequest: Binding<DetailRequest?> {
        Binding(get: { sizeClass == .compact ? request : nil }, set: { request = $0 })
    }

    private var sheetRequest: Binding<DetailRequest?> {
        Binding(get: { sizeClass == .compact ? nil : request }, set: { request = $0 })
    }
}

/// Zoom from the matching card; Reduce Motion → `.automatic`.
private struct ZoomTransition: ViewModifier {
    let sourceID: Show.ID
    let namespace: Namespace.ID
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        if reduceMotion {
            content.navigationTransition(.automatic)
        } else {
            content.wtZoomTransition(sourceID: sourceID, in: namespace)
        }
    }
}
