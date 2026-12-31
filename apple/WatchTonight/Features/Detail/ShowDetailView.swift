import SwiftUI
import WatchTonightKit

/// Single-show detail (UI-SPEC §6.5): hero, meta row, trailer, AI companion. Single column below 900 pt (composer
/// pinned in the bottom safe-area bar); two columns (56 % media / 44 % chat with its own scroll) from 900 pt.
struct ShowDetailView: View {
    let show: Show
    var presentation: DetailPresentationStyle = .pushed
    var navigation = DetailNavigationActions()
    /// False for pages more than one step away from the current one — their chat session is not created.
    var isActive = true

    @Environment(ShowStore.self) private var store
    @State private var width: CGFloat = 0
    @State private var topInset: CGFloat = 0
    @State private var launcher = DeepLinkLauncher()

    static let twoColumnThreshold: CGFloat = 900

    init(show: Show, presentation: DetailPresentationStyle = .pushed, navigation: DetailNavigationActions = DetailNavigationActions(), isActive: Bool = true) {
        self.show = show
        self.presentation = presentation
        self.navigation = navigation
        self.isActive = isActive
    }

    /// Resolves the show from the store (pushed destinations and show windows hand over a `ShowRef`).
    init(ref: ShowRef) {
        self.init(show: Show(ref: ref))
    }

    private var current: Show { store.show(withID: show.id) ?? show }
    private var isTwoColumn: Bool { width >= Self.twoColumnThreshold }
    /// iPhone full-screen cover: the hero runs under the status bar; its controls are pushed down by the inset.
    private var heroExtendsUnderTop: Bool { presentation == .cover && !isTwoColumn }

    var body: some View {
        Group {
            if isTwoColumn {
                HStack(alignment: .top, spacing: 0) {
                    ScrollView { media(heroWidth: width * 0.56) }
                        .frame(width: width * 0.56)
                    Divider()
                    chat
                        .frame(maxWidth: .infinity)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            media(heroWidth: width)
                            chat(scrollProxy: proxy)
                        }
                    }
                }
                .ignoresSafeArea(.container, edges: heroExtendsUnderTop ? .top : [])
                .safeAreaBar(edge: .bottom) {
                    if isActive { ShowChatComposer(show: current) }
                }
            }
        }
        .wtSoftEdge(.bottom)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { topInset = $0 }
        .deepLinkFailureDialog(launcher)
        .navigationTitle(current.title)
        .toolbarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func media(heroWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: WTSpacing.lg) {
            DetailHero(show: current, width: heroWidth, presentation: presentation, navigation: navigation,
                       launcher: launcher, topInset: heroExtendsUnderTop ? topInset : 0)
            DetailMetaRow(show: current, launcher: launcher)
                .padding(.horizontal, WTSpacing.lg)
            if current.effectiveStatus == .waitingForNextSeason {
                DetailReturnDateRow(show: current)
                    .padding(.horizontal, WTSpacing.lg)
            }
            if current.trailerUrl.map({ !$0.isEmpty }) == true {
                VStack(alignment: .leading, spacing: WTSpacing.sm) {
                    DetailEyebrow("Trailer")
                    TrailerPlayerView(show: current)
                }
                .padding(.horizontal, WTSpacing.lg)
            }
        }
        .padding(.bottom, WTSpacing.lg)
    }

    /// `ShowChatSection` renders its own "AI Companion" header.
    private var chat: some View { chat(scrollProxy: nil) }

    /// Single column: `scrollProxy` lets a new message scroll the transcript's end above the pinned composer.
    private func chat(scrollProxy: ScrollViewProxy?) -> some View {
        VStack(alignment: .leading, spacing: WTSpacing.sm) {
            if isActive {
                DetailChatSection(show: current, scrolls: isTwoColumn, scrollProxy: scrollProxy)
            } else {
                Color.clear.frame(height: 200)
            }
        }
        .padding(.top, isTwoColumn ? WTSpacing.lg : 0)
        .padding(.bottom, isTwoColumn ? 0 : WTSpacing.lg)
    }
}

/// Uppercase caption eyebrow ("TRAILER", "AI COMPANION").
struct DetailEyebrow: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .font(WTFont.eyebrow)
            .textCase(.uppercase)
            .tracking(WTFont.eyebrowTracking)
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

private extension Show {
    /// Minimal row for a ref whose show is not (yet) in the store; the store's row wins when present.
    init(ref: ShowRef) {
        self.init(id: ref.id, creationTime: 0, title: ref.title, service: ref.service)
    }
}
