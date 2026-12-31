import SwiftUI
import WatchTonightKit

/// The show menu for iPhone, iPad, Mac and visionOS: Kit `ShowActionsMenu` (the same menu on every screen and on
/// Apple TV) wired to this app's deep links, detail, removal, Share and Copy Title. Every long-press / context menu
/// and ••• button on a show renders this.
struct ShowContextMenu: View {
    let subject: ShowActionSubject
    /// Shows in the list the show was opened from (detail paging order).
    var sequence: [Show] = []
    var launcher: DeepLinkLauncher?
    /// Overrides Watch on {Service} and Watch Trailer.
    var watch: ((Show) -> Void)?
    var playTrailer: ((Show) -> Void)?
    /// Overrides Remove (detail confirms and dismisses itself).
    var onRemove: ((Show) -> Void)?

    @Environment(ShowStore.self) private var store
    @Environment(\.openDetail) private var openDetail
    @Environment(\.removeShow) private var removeShow
    @Environment(\.openURL) private var openURL
    @Environment(SamsungTVRemote.self) private var tvRemote: SamsungTVRemote?
    @Environment(NoticeCenter.self) private var notices: NoticeCenter?

    init(show: Show, sequence: [Show] = [], launcher: DeepLinkLauncher? = nil, onRemove: ((Show) -> Void)? = nil) {
        self.subject = .show(show)
        self.sequence = sequence
        self.launcher = launcher
        self.onRemove = onRemove
    }

    var body: some View {
        ShowActionsMenu(subject, store: store, hooks: hooks) {
            Section {
                ShareLink(item: subject.standInShow.ref.webURL, subject: Text(subject.title)) {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                Button("Copy Title", systemImage: "doc.on.doc") {
                    Clipboard.copy(subject.title)
                }
            }
        }
    }

    private var hooks: ShowMenuHooks {
        ShowMenuHooks(
            open: { show in
                if let watch { return watch(show) }
                guard let plan = DeepLinkResolver.plan(for: show) else { return }
                Task { await open(plan) }
            },
            trailer: { show in
                if let playTrailer { return playTrailer(show) }
                guard let plan = DeepLinkResolver.trailerPlan(for: show) else { return }
                Task { await open(plan) }
            },
            details: { show in openDetail(show, in: sequence) },
            remove: { show in
                if let onRemove { onRemove(show) } else { removeShow(show) }
            },
            playOnTV: playOnTVHook
        )
    }

    /// Play on TV, on iPhone and iPad once the TV has allowed this phone (TV Remote in the toolbar pairs it).
    private var playOnTVHook: ((Show) -> Void)? {
        #if os(iOS)
        guard let remote = tvRemote, remote.isPaired else { return nil }
        let notices = notices
        return { show in
            Task {
                let app = await remote.open(show)
                notices?.post(NoticeCenter.Notice(
                    text: app.map { "Opening \(show.title) in \($0) on the TV" } ?? "Couldn't reach the TV",
                    systemImage: app == nil ? "exclamationmark.triangle" : "tv",
                    tone: app == nil ? .failure : .info
                ))
            }
        }
        #else
        return nil
        #endif
    }

    private func open(_ plan: DeepLinkPlan) async {
        if let launcher {
            await launcher.open(plan, openURL: openURL)
        } else {
            _ = await DeepLinkOpener(openURL: openURL).open(plan)
        }
    }
}
