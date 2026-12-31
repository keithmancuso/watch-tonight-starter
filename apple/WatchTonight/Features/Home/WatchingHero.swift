import SwiftUI
import WatchTonightKit

/// One suggestion in the Watching hero: a show from Alex's own lists, with a kicker and an optional line of why.
struct WatchingHeroSlide: Identifiable, Hashable {
    let show: Show
    let kicker: String
    let line: String?

    var id: String { "show|\(show.id)" }
    var title: String { show.title }
    var service: StreamingService { show.streamingService }
    var thumbnailURL: URL? { show.thumbnailURL }
    var rating: Int? { show.ratingPercent }

    /// The Frame TV app's "what to watch tonight" order (2026-12-29, after What's New was removed): Watching shows
    /// with new episodes, then two Watching shows and three Up Next shows picked by a per-day shuffle, then the rest
    /// of that shuffle. Up to six, no repeats, only ones with artwork. The shuffle changes once a day (Pacific), so
    /// the hero turns over daily by itself. Same as `heroSlides()` in tizen/js/screens.js.
    @MainActor
    static func slides(lists: ShowLists, day: String = WatchingHeroSlide.day()) -> [WatchingHeroSlide] {
        var slides: [WatchingHeroSlide] = []
        var seen = Set<String>()
        func add(_ show: Show, _ kicker: String, _ line: String?) {
            let key = ShowTitle.normalize(show.title)
            guard slides.count < 6, show.thumbnailURL != nil, !seen.contains(key) else { return }
            seen.insert(key)
            slides.append(WatchingHeroSlide(show: show, kicker: kicker, line: line))
        }
        func progressLine(_ show: Show) -> String? { show.displayProgress.map { "You\u{2019}re on \($0)" } }
        func shuffled(_ shows: [Show]) -> [Show] {
            shows.map { (show: $0, rank: rank(day: day, title: $0.title)) }
                .sorted { $0.rank < $1.rank }
                .map(\.show)
        }
        let resume = "Pick up where you left off", queued = "From your Up Next"
        let watching = shuffled(lists.watching), upNext = shuffled(lists.upNext)
        for show in lists.watching where show.hasNewEpisodes { add(show, "New episodes", progressLine(show)) }
        for show in watching.prefix(2) { add(show, resume, progressLine(show)) }
        for show in upNext.prefix(3) { add(show, queued, nil) }
        for show in watching { add(show, resume, progressLine(show)) }
        for show in upNext { add(show, queued, nil) }
        return slides
    }

    /// Today's date in Pacific time, yyyy-MM-dd (`WT.heroDay` on the TV).
    static func day(_ now: Date = .now) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles") ?? .current
        let c = calendar.dateComponents([.year, .month, .day], from: now)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Per-day shuffle key: FNV-1a (32-bit) over the UTF-16 units of "day|normalized title" (`WT.dailyRank`).
    static func rank(day: String, title: String) -> UInt32 {
        var hash: UInt32 = 0x811c9dc5
        for unit in "\(day)|\(ShowTitle.normalize(title))".utf16 {
            hash ^= UInt32(unit)
            hash = hash &* 0x01000193
        }
        return hash
    }
}

/// Watching hero (2026-12-29, after the Frame TV app): paged full-bleed slides of what to watch tonight, each with a
/// kicker, title, service and Rotten Tomatoes score, one line of why, then Watch on {app} and More (the show's detail).
/// Long press = the shared show menu.
struct WatchingHeroPager: View {
    let slides: [WatchingHeroSlide]
    /// Tonight's game on Alex's services (`SportsSchedule.heroGame`), shown before the shows (2026-12-31).
    var game: SportsGame? = nil
    var now: Date = .now
    let width: CGFloat
    var topInset: CGFloat = 0

    @State private var currentID: String?

    /// Artwork height: a roughly 4:3 crop of the 16:9 art, capped, plus the status-bar inset.
    static func height(width: CGFloat, topInset: CGFloat) -> CGFloat {
        min(max(width, 1) * 0.86, 440) + topInset
    }

    private var height: CGFloat { Self.height(width: width, topInset: topInset) }
    private var pageIDs: [String] { (game.map { ["game|\($0.id)"] } ?? []) + slides.map(\.id) }
    private var currentIndex: Int { pageIDs.firstIndex { $0 == currentID } ?? 0 }
    private var showSequence: [Show] {
        slides.map(\.show)
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                if let game {
                    GameHeroSlideView(game: game, now: now, height: height, reservesDotRow: pageIDs.count > 1)
                        .containerRelativeFrame(.horizontal)
                        .id("game|\(game.id)")
                }
                ForEach(slides) { slide in
                    WatchingHeroSlideView(slide: slide, sequence: showSequence, height: height, reservesDotRow: pageIDs.count > 1)
                        .containerRelativeFrame(.horizontal)
                        .id(slide.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: $currentID)
        .frame(height: height)
        .overlay(alignment: .bottom) {
            if pageIDs.count > 1 {
                HStack(spacing: WTSpacing.xs + 1) {
                    ForEach(pageIDs.indices, id: \.self) { index in
                        Capsule()
                            .fill(.white.opacity(index == currentIndex ? 1 : 0.35))
                            .frame(width: index == currentIndex ? 16 : 6, height: 6)
                    }
                }
                .padding(.bottom, WTSpacing.sm)
                .allowsHitTesting(false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Suggestion \(currentIndex + 1) of \(pageIDs.count)"))
                .animation(.default, value: currentIndex)
            }
        }
        .environment(\.colorScheme, .dark)
    }
}

private struct WatchingHeroSlideView: View {
    let slide: WatchingHeroSlide
    let sequence: [Show]
    let height: CGFloat
    var reservesDotRow = false

    @Environment(ShowStore.self) private var store
    @Environment(\.openDetail) private var openDetail
    @Environment(\.openURL) private var openURL
    @State private var launcher = DeepLinkLauncher()

    private var plan: DeepLinkPlan? { DeepLinkResolver.plan(for: slide.show) }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Button { more() } label: { artwork }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "\(slide.kicker), \(slide.title), \(slide.service.displayName)"))
                .accessibilityHint(Text("Shows more"))

            VStack(alignment: .leading, spacing: WTSpacing.sm) {
                Text(verbatim: slide.kicker)
                    .font(.caption.weight(.bold))
                    .textCase(.uppercase)
                    .kerning(0.6)
                    .foregroundStyle(.white.opacity(0.75))
                Text(verbatim: slide.title)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
                HStack(spacing: WTSpacing.sm) {
                    HStack(spacing: WTSpacing.xs + 1) {
                        ServiceDot(slide.service, size: 8)
                        Text(verbatim: slide.service.displayName)
                    }
                    if let rating = slide.rating {
                        Text(verbatim: "\u{1F345} \(rating)%")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                if let line = slide.line {
                    Text(verbatim: line)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: WTSpacing.sm) {
                    if let plan {
                        Button {
                            Task { await launcher.open(plan, openURL: openURL) }
                        } label: {
                            Label("Watch on \(plan.service.appName)", systemImage: "play.fill")
                                .font(.headline)
                                .foregroundStyle(.black)
                                .lineLimit(1)
                                .padding(.horizontal, WTSpacing.lg)
                                .padding(.vertical, WTSpacing.sm + WTSpacing.xxs)
                                .background(.white, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Button { more() } label: {
                        Text("More")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .padding(.horizontal, WTSpacing.lg)
                            .padding(.vertical, WTSpacing.sm + WTSpacing.xxs)
                            .background(.white.opacity(0.2), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, WTSpacing.xs)
            }
            .padding(.horizontal, WTSpacing.lg)
            .padding(.bottom, reservesDotRow ? WTSpacing.xl : WTSpacing.md)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
        .contextMenu { menu }
        .deepLinkFailureDialog(launcher)
        .environment(\.colorScheme, .dark)
    }

    private var menu: some View {
        ShowContextMenu(show: slide.show, sequence: sequence, launcher: launcher)
    }

    private var artwork: some View {
        ZStack {
            RemoteImage(url: slide.thumbnailURL, maxPixelSize: 1600, contentMode: .fill) {
                ArtworkPlaceholder()
            }
            .frame(height: height)
            .frame(maxWidth: .infinity)
            .clipped()

            LinearGradient(
                stops: [
                    .init(color: .black.opacity(0.4), location: 0),
                    .init(color: .clear, location: 0.2),
                    .init(color: .clear, location: 0.35),
                    .init(color: WTColor.background.opacity(0.85), location: 0.75),
                    .init(color: WTColor.background, location: 1),
                ],
                startPoint: .top, endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
        .frame(height: height)
        .contentShape(Rectangle())
    }

    private func more() {
        openDetail(slide.show, in: sequence)
    }
}

/// Tonight's game as the first hero page (2026-12-31, same as the Frame TV's game slide): both team logos on a dark
/// field, "On now" with a LIVE pill or "Starts in 20 min", the matchup, service, each team's record and conference
/// place, and a Watch button per service that carries it.
private struct GameHeroSlideView: View {
    let game: SportsGame
    let now: Date
    let height: CGFloat
    var reservesDotRow = false

    @Environment(\.openURL) private var openURL
    @State private var launcher = DeepLinkLauncher()

    private var isOn: Bool { SportsSchedule.isHeroOn(game, now: now) }

    private var kicker: String {
        if isOn { return "On now" }
        let minutes = max(1, Int((game.startDate.timeIntervalSince(now) / 60).rounded()))
        return minutes <= 60 ? "Starts in \(minutes) min" : "Tonight at \(game.startDate.formatted(date: .omitted, time: .shortened))"
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            backdrop
            VStack(alignment: .leading, spacing: WTSpacing.sm) {
                HStack(spacing: WTSpacing.sm) {
                    Text(verbatim: kicker)
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .kerning(0.6)
                        .foregroundStyle(.white.opacity(0.75))
                    if isOn {
                        Text("LIVE")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, WTSpacing.xs + 2)
                            .padding(.vertical, 2)
                            .background(.red, in: Capsule())
                    }
                }
                Text(verbatim: game.displayTitle)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                HStack(spacing: WTSpacing.sm) {
                    if let service = game.watch.first?.streamingService {
                        HStack(spacing: WTSpacing.xs + 1) {
                            ServiceDot(service, size: 8)
                            Text(verbatim: service.displayName)
                        }
                    }
                    Text(verbatim: game.leagueName)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.85))
                if let standings = game.standingsLine {
                    Text(verbatim: standings)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(2)
                }
                HStack(spacing: WTSpacing.sm) {
                    ForEach(game.watch, id: \.service) { option in
                        if let plan = DeepLinkResolver.plan(for: option, in: game) {
                            Button {
                                Task { await launcher.open(plan, openURL: openURL) }
                            } label: {
                                Label("Watch on \(plan.service.appName)", systemImage: "play.fill")
                                    .font(.headline)
                                    .foregroundStyle(.black)
                                    .lineLimit(1)
                                    .padding(.horizontal, WTSpacing.lg)
                                    .padding(.vertical, WTSpacing.sm + WTSpacing.xxs)
                                    .background(.white, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.top, WTSpacing.xs)
            }
            .padding(.horizontal, WTSpacing.lg)
            .padding(.bottom, reservesDotRow ? WTSpacing.xl : WTSpacing.md)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .deepLinkFailureDialog(launcher)
        .environment(\.colorScheme, .dark)
    }

    private var backdrop: some View {
        ZStack(alignment: .top) {
            RadialGradient(colors: [Color(red: 0.11, green: 0.16, blue: 0.27), WTColor.background],
                           center: UnitPoint(x: 0.5, y: 0.3), startRadius: 20, endRadius: height)
            if let teams = game.teamsInDisplayOrder {
                HStack(spacing: WTSpacing.lg) {
                    logo(teams.first)
                    Text(verbatim: teams.separator == "at" ? "@" : "vs")
                        .font(.title.weight(.heavy))
                        .foregroundStyle(.white.opacity(0.35))
                    logo(teams.second)
                }
                .padding(.top, height * 0.16)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    private func logo(_ team: SportsTeam) -> some View {
        RemoteImage(url: team.logoURL, maxPixelSize: 400, contentMode: .fit) { Color.clear }
            .frame(width: 110, height: 110)
            .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
    }
}
