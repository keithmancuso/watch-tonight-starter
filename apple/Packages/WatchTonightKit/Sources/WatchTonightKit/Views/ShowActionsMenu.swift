import SwiftUI

/// What a show menu acts on: a show on Alex's lists. (A What's New tile was the other case until What's New was
/// removed on 2026-12-29.)
public enum ShowActionSubject: Hashable, Sendable {
    case show(Show)

    public var show: Show? {
        if case .show(let show) = self { return show }
        return nil
    }

    public var title: String {
        switch self {
        case .show(let show): show.title
        }
    }

    /// A `Show` for deep links and artwork.
    public var standInShow: Show {
        switch self {
        case .show(let show): show
        }
    }
}

/// What the screen around a tile does for the menu's link items. A nil hook hides its item.
public struct ShowMenuHooks {
    /// Watch on {Service}.
    public var open: ((Show) -> Void)?
    /// Watch Trailer (shown when the show has a trailer).
    public var trailer: ((Show) -> Void)?
    /// Details & Chat (list rows only).
    public var details: ((Show) -> Void)?
    /// Remove from Watch Tonight… (list rows only; the hook confirms).
    public var remove: ((Show) -> Void)?
    /// Play on TV: opens the show on the Samsung TV this phone is paired with (shown when the TV has an app for it).
    public var playOnTV: ((Show) -> Void)?

    public init(
        open: ((Show) -> Void)? = nil,
        trailer: ((Show) -> Void)? = nil,
        details: ((Show) -> Void)? = nil,
        remove: ((Show) -> Void)? = nil,
        playOnTV: ((Show) -> Void)? = nil
    ) {
        self.open = open
        self.trailer = trailer
        self.details = details
        self.remove = remove
        self.playOnTV = playOnTV
    }
}

/// The one show menu (2026-11-22): every long-press / context menu, ••• button and tvOS action dialog on every
/// screen renders this, so no screen can offer less than another. Web counterpart: `app/components/ShowActions.tsx`.
///
/// Sections: Watch on {Service} · Play on TV · Watch Trailer · Details & Chat → Star (a show that can't hold a star moves to
/// Up Next) → Move to ▸ every status → Watcher ▸ → caller `extra` (Share, Copy Title) → Remove….
/// `.menu` nests Move to and Watcher as pickers; `.flat` lists every choice as a button (tvOS confirmation dialogs,
/// iOS swipe "More").
public struct ShowActionsMenu<Extra: View>: View {
    public enum Style: Sendable { case menu, flat }

    private let subject: ShowActionSubject
    private let store: ShowStore
    private let style: Style
    private let hooks: ShowMenuHooks
    private let extra: Extra

    public init(
        _ subject: ShowActionSubject,
        store: ShowStore,
        style: Style = .menu,
        hooks: ShowMenuHooks = ShowMenuHooks(),
        @ViewBuilder extra: () -> Extra
    ) {
        // Always act on the store's current row so a stale copy can't undo a change made a moment ago.
        if case .show(let show) = subject, let current = store.show(withID: show.id) {
            self.subject = .show(current)
        } else {
            self.subject = subject
        }
        self.store = store
        self.style = style
        self.hooks = hooks
        self.extra = extra()
    }

    private var show: Show? { subject.show }
    private var standIn: Show { subject.standInShow }
    private var isPending: Bool { show.map { (store.pendingMutations[$0.id] ?? 0) > 0 } ?? false }
    private var current: ShowStatus? { show?.effectiveStatus }
    private var isStarred: Bool { show?.effectiveIsStarred ?? false }
    private var statuses: [ShowStatus] {
        current == .recommended ? ShowStatus.actionMenuOrder + [.recommended] : ShowStatus.actionMenuOrder
    }

    public var body: some View {
        Group {
            linkSection
            starSection
            statusSection
            if let show { watcherSection(show) }
            extra
            if let show, let remove = hooks.remove {
                Section {
                    Button(role: .destructive) { remove(show) } label: {
                        Label("Remove from Watch Tonight…", systemImage: "trash")
                    }
                }
            }
        }
        .menuOrder(.fixed)
        .disabled(isPending)
    }

    @ViewBuilder
    private var linkSection: some View {
        Section {
            if let open = hooks.open, let plan = DeepLinkResolver.plan(for: standIn) {
                Button { open(standIn) } label: {
                    Label(plan.label, systemImage: "play.fill")
                }
            }
            if let playOnTV = hooks.playOnTV, !SamsungTVApps.launches(for: standIn).isEmpty {
                Button { playOnTV(standIn) } label: {
                    Label("Play on TV", systemImage: "tv")
                }
            }
            if let trailer = hooks.trailer, DeepLinkResolver.trailerPlan(for: standIn) != nil {
                Button { trailer(standIn) } label: {
                    Label("Watch Trailer", systemImage: "film")
                }
            }
            if let show, let details = hooks.details {
                Button { details(show) } label: {
                    Label("Details & Chat", systemImage: "info.circle")
                }
            }
        }
    }

    private var starSection: some View {
        Section {
            Button {
                Task { await toggleStar() }
            } label: {
                Label(starLabel, systemImage: isStarred ? "star.slash" : "star")
            }
            .accessibilityHint(Text(isStarred ? "Removes the star" : "Pins this show to the top of Up Next or Watching"))
        }
    }

    private var starLabel: String {
        if isStarred { return "Unstar" }
        if let current, current.isStarEligible { return "Star" }
        return "Star in Up Next"
    }

    @ViewBuilder
    private var statusSection: some View {
        let title = show == nil ? "Add to" : "Move to"
        switch style {
        case .menu:
            Section {
                Menu {
                    Picker(title, selection: statusBinding) {
                        ForEach(statuses) { status in
                            Label(status.menuName, systemImage: status.systemImage).tag(Optional(status))
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label(title, systemImage: current?.systemImage ?? "plus.circle")
                }
                .accessibilityLabel(Text(title))
                .accessibilityValue(Text(current?.displayName ?? "Not on a list"))
            }
        case .flat:
            Section {
                ForEach(statuses.filter { $0 != current }) { status in
                    Button { Task { await setStatus(status) } } label: {
                        Label("\(title) \(status.menuName)", systemImage: status.systemImage)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func watcherSection(_ show: Show) -> some View {
        switch style {
        case .menu:
            Section {
                Menu {
                    Picker("Watcher", selection: watcherBinding(show)) {
                        ForEach(Watcher.allCases) { watcher in
                            Label(watcher.displayName, systemImage: watcher.systemImage).tag(watcher)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Watcher", systemImage: show.effectiveWatcher.systemImage)
                }
                .accessibilityLabel(Text("Watcher"))
                .accessibilityValue(Text(show.effectiveWatcher.displayName))
            }
        case .flat:
            Section {
                ForEach(Watcher.allCases.filter { $0 != show.effectiveWatcher }) { watcher in
                    Button { Task { await store.setWatcher(watcher, for: show) } } label: {
                        Label("Watcher: \(watcher.displayName)", systemImage: watcher.systemImage)
                    }
                }
            }
        }
    }

    private var statusBinding: Binding<ShowStatus?> {
        Binding(
            get: { current },
            set: { status in
                guard let status, status != current else { return }
                Task { await setStatus(status) }
            }
        )
    }

    private func watcherBinding(_ show: Show) -> Binding<Watcher> {
        Binding(
            get: { show.effectiveWatcher },
            set: { watcher in
                guard watcher != show.effectiveWatcher else { return }
                Task { await store.setWatcher(watcher, for: show) }
            }
        )
    }

    private func setStatus(_ status: ShowStatus) async {
        switch subject {
        case .show(let show):
            await store.setStatus(status, for: show)
        }
    }

    private func toggleStar() async {
        switch subject {
        case .show(let show):
            if show.effectiveIsStarred {
                await store.setStarred(false, for: show)
            } else {
                await store.star(show)
            }
        }
    }
}

public extension ShowActionsMenu where Extra == EmptyView {
    init(
        _ subject: ShowActionSubject,
        store: ShowStore,
        style: Style = .menu,
        hooks: ShowMenuHooks = ShowMenuHooks()
    ) {
        self.init(subject, store: store, style: style, hooks: hooks) { EmptyView() }
    }
}
