import SwiftUI
import WatchTonightKit

/// Sports tab: the next week of games grouped by day, from `GET {webAppURL}/api/sports`. Games on one of the
/// services in the app are tinted in that service's color and carry "Watch on …" buttons that open the app;
/// the rest are listed dimmed under All Games. A segmented control picks On My Services (the default) or All Games, chips pick a league.
struct SportsScreen: View {
    @Environment(SportsStore.self) private var sports
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        content
            .navigationTitle(AppTab.sports.title)
            .modifier(LibraryTitleMode())
            #if os(macOS)
            .toolbar {
                ToolbarItem {
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await sports.load() } }
                        .help(Text("Refresh schedule"))
                }
            }
            #endif
            .task { await sports.keepFresh() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await sports.loadIfNeeded() } }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch sports.phase {
        case .idle, .loading:
            ProgressView("Loading schedule…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            EmptyState(kind: .error(message: message), primary: { Task { await sports.load() } })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded:
            TimelineView(.periodic(from: .now, by: 60)) { context in
                SportsList(now: context.date)
            }
        }
    }
}

private struct SportsList: View {
    let now: Date
    @Environment(SportsStore.self) private var sports
    @State private var launcher = DeepLinkLauncher()

    var body: some View {
        let days = sports.days(now: now)
        List {
            Section {
                filters
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: filterInset, bottom: 0, trailing: filterInset))
                    .listRowSeparator(.hidden)
            }
            if days.isEmpty {
                Section {
                    Text(sports.filter == .streamable ? "Nothing on your services this week." : "No games this week.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 160)
                        .listRowBackground(Color.clear)
                }
            }
            ForEach(days) { day in
                Section {
                    ForEach(day.games) { game in
                        SportsGameRow(game: game, now: now, launcher: launcher)
                            .listRowBackground(rowBackground(for: game))
                    }
                } header: {
                    dayHeader(day)
                }
            }
            Section {
                Text(footer)
                    .font(WTFont.meta)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .modifier(SportsListStyle())
        .refreshable { await sports.load() }
        .deepLinkFailureDialog(launcher)
    }

    /// Day title and game count. On iPhone, iPad and visionOS the list is plain so this header stays pinned to the
    /// top while its day scrolls past (long All Games days would otherwise lose the date); it carries its own bar
    /// background so rows don't show through.
    private func dayHeader(_ day: SportsDay) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: WTSpacing.sm) {
            Text(verbatim: day.title)
            Text("\(day.games.count)").monospacedDigit().foregroundStyle(.tertiary)
        }
        .font(WTFont.sectionHeader)
        .foregroundStyle(.secondary)
        .textCase(nil)
        .accessibilityAddTraits(.isHeader)
        #if !os(macOS)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, WTSpacing.lg)
        .padding(.vertical, WTSpacing.sm)
        .background(.bar)
        .listRowInsets(EdgeInsets())
        #endif
    }

    /// The plain list (everything but macOS) has no section margins, so the filters bring their own.
    private var filterInset: CGFloat {
        #if os(macOS)
        0
        #else
        WTSpacing.lg
        #endif
    }

    private var filters: some View {
        @Bindable var sports = sports
        return VStack(alignment: .leading, spacing: WTSpacing.md) {
            Picker("Show", selection: $sports.filter) {
                Text("On My Services (\(sports.streamableCount))").tag(SportsFilter.streamable)
                Text("All Games").tag(SportsFilter.all)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            let others = sports.otherChannelsToday
            if others > 0 {
                Button {
                    sports.filter = .all
                } label: {
                    Text("\(others) more \(others == 1 ? "game" : "games") today on other channels · **Show All Games**")
                        .font(.footnote)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }

            let leagues = sports.schedule?.activeLeagues ?? []
            if leagues.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: WTSpacing.sm) {
                        chip("All Sports", selected: sports.effectiveLeague == nil) { sports.league = nil }
                        ForEach(leagues) { league in
                            chip(league.name, selected: sports.effectiveLeague == league.id) { sports.league = league.id }
                        }
                    }
                }
                .scrollClipDisabled()
            }
        }
        .padding(.vertical, WTSpacing.sm)
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, WTSpacing.md)
                .padding(.vertical, WTSpacing.xs + 2)
                .foregroundStyle(selected ? Color.primary : Color.secondary)
                .background(selected ? AnyShapeStyle(.tint.opacity(0.25)) : AnyShapeStyle(.quaternary), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func rowBackground(for game: SportsGame) -> some View {
        ZStack(alignment: .leading) {
            WTColor.card
            if let service = game.watch.first?.streamingService {
                service.color.opacity(0.14)
                service.color.frame(width: 4)
            }
        }
    }

    private var footer: String {
        var text = "Schedule from ESPN. Highlighted games stream on a service you have."
        if let generated = sports.schedule?.generatedDate {
            text += " Updated \(generated.formatted(date: .omitted, time: .shortened))."
        }
        return text
    }
}

/// One game: start time (or LIVE), matchup, league · broadcasters, and a "Watch on …" button per service.
private struct SportsGameRow: View {
    let game: SportsGame
    let now: Date
    let launcher: DeepLinkLauncher
    @Environment(\.openURL) private var openURL

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: WTSpacing.md) {
                start.frame(width: 72, alignment: .leading)
                summary
                Spacer(minLength: WTSpacing.sm)
                watchButtons
            }
            VStack(alignment: .leading, spacing: WTSpacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: WTSpacing.md) {
                    start
                    Spacer(minLength: 0)
                }
                summary
                if game.isStreamable { watchButtons }
            }
        }
        .padding(.vertical, WTSpacing.xs)
        .foregroundStyle(game.isStreamable ? Color.primary : Color.secondary)
        .contextMenu {
            ForEach(game.watch, id: \.service) { option in
                if let plan = DeepLinkResolver.plan(for: option, in: game) {
                    Button(plan.label, systemImage: "play.fill") { open(plan) }
                }
            }
        }
    }

    private var start: some View { SportsStartLabel(game: game, now: now) }

    private var summary: some View { SportsGameSummary(game: game) }

    private var watchButtons: some View {
        HStack(spacing: WTSpacing.sm) {
            ForEach(game.watch, id: \.service) { option in
                if let plan = DeepLinkResolver.plan(for: option, in: game) {
                    Button { open(plan) } label: {
                        HStack(spacing: WTSpacing.xs) {
                            ServiceDot(option.streamingService)
                            Text(option.streamingService.displayName)
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, WTSpacing.md)
                        .padding(.vertical, WTSpacing.xs + 1)
                        .overlay(Capsule().strokeBorder(option.streamingService.color, lineWidth: 1))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.primary)
                    .accessibilityLabel(Text(plan.label))
                }
            }
        }
    }

    private func open(_ plan: DeepLinkPlan) {
        Task { await launcher.open(plan, openURL: openURL) }
    }
}

/// macOS keeps the Done list look. Elsewhere a plain list, whose section headers stick while scrolling
/// (inset-grouped headers scroll away with their rows).
private struct SportsListStyle: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        content.modifier(DoneListStyle())
        #else
        content
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        #endif
    }
}
