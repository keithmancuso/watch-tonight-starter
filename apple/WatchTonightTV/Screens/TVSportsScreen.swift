import SwiftUI
import WatchTonightKit

/// Sports (tvOS): the next week of games grouped by day, as focusable rows. Select (or Play/Pause) on a
/// highlighted game opens the first service that carries it; the long-press menu lists every service.
/// A row of pills at the top switches between the games on Alex's services (the default) and all games.
struct TVSportsScreen: View {
    @Environment(SportsStore.self) private var sports
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch sports.phase {
            case .idle, .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                EmptyState(kind: .error(message: message), primary: { Task { await sports.load() } })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded:
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    TVSportsList(now: context.date)
                }
            }
        }
        .task { await sports.keepFresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await sports.loadIfNeeded() } }
        }
    }
}

private struct TVSportsList: View {
    let now: Date
    @Environment(SportsStore.self) private var sports
    @Environment(\.openURL) private var openURL
    @State private var deepLinks = TVDeepLinkOpener()

    var body: some View {
        let days = sports.days(now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: TVLayout.gridRowGap) {
                filters
                let others = sports.otherChannelsToday
                if others > 0 {
                    Button {
                        sports.filter = .all
                    } label: {
                        Text("\(others) more \(others == 1 ? "game" : "games") today on other channels · Show All Games")
                            .font(.callout)
                    }
                }
                if days.isEmpty {
                    Text(sports.filter == .streamable ? "Nothing on your services this week." : "No games this week.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 400)
                }
                ForEach(Array(days.enumerated()), id: \.element.id) { index, day in
                    VStack(alignment: .leading, spacing: TVLayout.doneRowGap) {
                        SectionHeader(title: LocalizedStringKey(day.title), systemImage: "calendar",
                                      count: day.games.count, showsDivider: index > 0)
                        ForEach(day.games) { game in
                            TVSportsRow(game: game, now: now, open: open)
                        }
                    }
                }
                Text("Schedule from ESPN. Highlighted games stream on a service you have.")
                    .font(WTFont.meta)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, TVLayout.safeHorizontal)
            .padding(.top, TVLayout.contentTopClearance)
            .padding(.bottom, TVLayout.safeVertical)
        }
        .wtSoftEdge(.top)
        .tvDeepLinkFailureDialog(deepLinks)
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: WTSpacing.lg) {
                pill("On My Services (\(sports.streamableCount))", selected: sports.filter == .streamable) { sports.filter = .streamable }
                pill("All Games", selected: sports.filter == .all) { sports.filter = .all }
                let leagues = sports.schedule?.activeLeagues ?? []
                if leagues.count > 1 {
                    Divider().frame(height: 40)
                    pill("All Sports", selected: sports.effectiveLeague == nil) { sports.league = nil }
                    ForEach(leagues) { league in
                        pill(league.name, selected: sports.effectiveLeague == league.id) { sports.league = league.id }
                    }
                }
            }
            .padding(.vertical, WTSpacing.lg)
        }
        .scrollClipDisabled()
        .focusSection()
    }

    private func pill(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: WTSpacing.sm) {
                if selected { Image(systemName: "checkmark") }
                Text(verbatim: title)
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func open(_ plan: DeepLinkPlan) {
        deepLinks.open(plan, openURL: openURL)
    }
}

/// Full-width focusable row: start time · matchup / league · broadcasters · service pills.
private struct TVSportsRow: View {
    let game: SportsGame
    let now: Date
    let open: (DeepLinkPlan) -> Void

    private var plans: [DeepLinkPlan] {
        game.watch.compactMap { DeepLinkResolver.plan(for: $0, in: game, platform: .tvOS) }
    }

    var body: some View {
        Button {
            if let first = plans.first { open(first) }
        } label: {
            HStack(spacing: WTSpacing.xxl) {
                SportsStartLabel(game: game, now: now)
                    .frame(width: 160, alignment: .leading)
                SportsGameSummary(game: game, logoSize: 40)
                Spacer(minLength: WTSpacing.lg)
                ForEach(game.watch, id: \.service) { option in
                    HStack(spacing: WTSpacing.sm) {
                        ServiceDot(option.streamingService, size: 14)
                        Text(option.streamingService.displayName)
                    }
                    .font(.callout.weight(.semibold))
                }
            }
            .padding(.horizontal, WTSpacing.xxl)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(alignment: .leading) {
                if let service = game.watch.first?.streamingService {
                    service.color.frame(width: 6)
                }
            }
            .opacity(game.isStreamable ? 1 : 0.55)
        }
        .buttonStyle(WTFocusStyle(scale: 1.01))
        .onPlayPauseCommand { if let first = plans.first { open(first) } }
        .contextMenu {
            ForEach(plans, id: \.self) { plan in
                Button(plan.label, systemImage: "play.fill") { open(plan) }
            }
        }
        .accessibilityHint(game.isStreamable ? Text("Opens \(game.watch[0].streamingService.appName)") : Text(""))
    }
}
