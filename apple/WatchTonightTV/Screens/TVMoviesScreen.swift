import SwiftUI
import WatchTonightKit

/// Movies (tvOS, added 2026-11-14): recent movies whose Apple TV rental has dropped from premium (~$19.99) to a
/// normal price, movies that just arrived on Alex's services, and what's still premium, as three poster shelves.
/// The focused poster's title, price and synopsis sit at the top over its backdrop. Select (or Play/Pause) opens
/// Apple TV, or the service carrying it; the long-press menu has every link plus "Not for Me".
struct TVMoviesScreen: View {
    @Environment(MoviesStore.self) private var movies

    var body: some View {
        Group {
            switch movies.phase {
            case .idle, .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                EmptyState(kind: .error(message: message), primary: { Task { await movies.load() } })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded:
                if let list = movies.list, !list.isEmpty {
                    TVMoviesPage(list: list)
                } else {
                    ContentUnavailableView(
                        "No movies yet",
                        systemImage: "film",
                        description: Text("Movie prices are checked every few hours.")
                    )
                }
            }
        }
        .task { await movies.loadIfNeeded() }
    }
}

private enum TVMovieShelf: String {
    case rent, streaming, premium
}

private struct TVMoviesPage: View {
    let list: MovieList
    @Environment(MoviesStore.self) private var movies
    @Environment(TVClaude.self) private var claude
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var deepLinks = TVDeepLinkOpener()
    @FocusState private var focusedID: String?

    private static let posterWidth: CGFloat = 250
    private static let posterHeight: CGFloat = 375

    private var allMovies: [Movie] { list.worthRenting + list.streaming + list.premium }

    private var focused: Movie? {
        guard let focusedID else { return list.worthRenting.first ?? allMovies.first }
        let parts = focusedID.split(separator: "|", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        return allMovies.first { $0.jwId == parts[1] }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            backdrop
            VStack(alignment: .leading, spacing: WTSpacing.xl) {
                hero
                    .padding(.horizontal, TVLayout.safeHorizontal)
                    .padding(.top, TVLayout.contentTopClearance)
                ScrollView {
                    VStack(alignment: .leading, spacing: TVLayout.gridRowGap) {
                        shelf(.rent, title: "Worth Renting Now", systemImage: "tag",
                              subtitle: "Rents for \(Movie.price(list.fairRentMax)) or less on Apple TV", items: list.worthRenting)
                        shelf(.streaming, title: "New on Your Services", systemImage: "play.tv",
                              subtitle: "Just arrived on a service you already pay for", items: list.streaming)
                        shelf(.premium, title: "Still Premium", systemImage: "hourglass",
                              subtitle: "Still $6.99 or more to rent, or buy-only", items: list.premium)
                        Text(footer)
                            .font(WTFont.meta)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, TVLayout.safeHorizontal)
                    .padding(.top, 40)   // room for the focused poster's lift inside the clip
                    .padding(.bottom, TVLayout.safeVertical)
                }
                // Shelves scroll under a soft top edge and stop there, so they never slide over the hero
                //.
                .mask {
                    LinearGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .black, location: 0.05),
                    ], startPoint: .top, endPoint: .bottom)
                }
                .ignoresSafeArea(edges: .bottom)   // captions under the lowest row reach the screen edge, not the safe area
            }
        }
        // Always dark: in light mode the text went black over the backdrop and the
        // page below it turned white.
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: focused?.jwId)
        .tvDeepLinkFailureDialog(deepLinks)
    }

    // The focused movie's backdrop, washed out toward the bottom and left so the text stays readable.
    private var backdrop: some View {
        GeometryReader { proxy in
            if let movie = focused, let url = movie.backdropURL ?? movie.posterURL {
                RemoteImage(url: url, maxPixelSize: 1920) { Color.clear }
                    .frame(width: proxy.size.width, height: proxy.size.height * 0.75)
                    .clipped()
                    .overlay {
                        LinearGradient(stops: [
                            .init(color: .black.opacity(0.95), location: 0),
                            .init(color: .black.opacity(0.75), location: 0.6),
                            .init(color: .black.opacity(0.35), location: 1),
                        ], startPoint: .leading, endPoint: .trailing)
                    }
                    .overlay {
                        LinearGradient(stops: [
                            .init(color: .black.opacity(0.35), location: 0),
                            .init(color: .clear, location: 0.25),
                            .init(color: .black, location: 0.85),
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .id(movie.jwId)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var hero: some View {
        if let movie = focused {
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: movie.title)
                    .font(.system(size: 64, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                HStack(spacing: WTSpacing.lg) {
                    priceBadge(for: movie)
                    if !movie.metaLine.isEmpty {
                        Text(verbatim: movie.metaLine).foregroundStyle(.secondary)
                    }
                }
                .font(.callout.weight(.semibold))
                if let synopsis = movie.synopsis {
                    Text(verbatim: synopsis)
                        .font(.body)
                        .lineLimit(3)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: 1100, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 230, alignment: .bottomLeading)
            .id(movie.jwId)
            .transition(.opacity)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func priceBadge(for movie: Movie) -> some View {
        if let service = movie.service {
            HStack(spacing: WTSpacing.sm) {
                ServiceDot(service, size: 14)
                Text(verbatim: "Included with \(service.displayName)")
            }
        } else if let label = movie.priceLabel {
            HStack(spacing: WTSpacing.md) {
                Text(verbatim: label)
                    .foregroundStyle(movie.priceState == .fair ? Color.green : movie.priceState == .dropping ? Color.orange : Color.primary)
                if let was = movie.wasLabel {
                    Text(verbatim: was).strikethrough().foregroundStyle(.secondary)
                }
                if let since = movie.fairSinceDate, movie.droppedFrom != nil {
                    Text(verbatim: "dropped \(since.formatted(.relative(presentation: .named)))").foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder
    private func shelf(_ kind: TVMovieShelf, title: LocalizedStringKey, systemImage: String, subtitle: String, items: [Movie]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: WTSpacing.lg) {
                VStack(alignment: .leading, spacing: WTSpacing.xs) {
                    SectionHeader(title: title, systemImage: systemImage, count: items.count, showsDivider: false)
                    Text(verbatim: subtitle).font(WTFont.meta).foregroundStyle(.tertiary)
                }
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: TVLayout.gridGutter) {
                        ForEach(items) { movie in
                            poster(movie, kind: kind)
                        }
                    }
                    .padding(.vertical, WTSpacing.xl)
                }
                .scrollClipDisabled()
            }
            .focusSection()
        }
    }

    private func poster(_ movie: Movie, kind: TVMovieShelf) -> some View {
        let focusID = "\(kind.rawValue)|\(movie.jwId)"
        let primary = primaryPlan(for: movie, kind: kind)
        return VStack(alignment: .leading, spacing: WTSpacing.md) {
            Button {
                if let primary { deepLinks.open(primary, openURL: openURL) }
            } label: {
                RemoteImage(url: movie.posterURL, maxPixelSize: 500) { ArtworkPlaceholder() }
                    .frame(width: Self.posterWidth, height: Self.posterHeight)
                    .overlay(alignment: .topLeading) { badge(movie, kind: kind) }
            }
            .buttonStyle(.card)
            .focused($focusedID, equals: focusID)
            .onPlayPauseCommand { if let primary { deepLinks.open(primary, openURL: openURL) } }
            .claudeSubject(.movie(movie))
            .contextMenu {
                if let plan = streamingPlan(for: movie) {
                    Button(plan.label, systemImage: "play.fill") { deepLinks.open(plan, openURL: openURL) }
                }
                if let plan = applePlan(for: movie) {
                    Button(plan.label, systemImage: "appletv") { deepLinks.open(plan, openURL: openURL) }
                }
                Button("Not for Me", systemImage: "hand.thumbsdown") { Task { await movies.dismiss(movie) } }
                if claude.isAvailable {
                    Button("Ask Claude…", systemImage: "sparkles") { claude.open(subject: .movie(movie), screen: "movies") }
                }
            }
            .accessibilityLabel(Text(verbatim: accessibilityLabel(movie, kind: kind)))
            .accessibilityHint(primary.map { Text($0.label) } ?? Text(""))
            .accessibilityAction(named: Text("Not for me")) { Task { await movies.dismiss(movie) } }

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: movie.title).font(.caption.weight(.semibold)).lineLimit(1)
                Text(verbatim: shortPrice(movie, kind: kind))
                    .font(.caption2)
                    .foregroundStyle(movie.priceState == .fair && kind != .streaming ? Color.green : Color.secondary)
                    .lineLimit(1)
            }
            .frame(width: Self.posterWidth, alignment: .leading)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func badge(_ movie: Movie, kind: TVMovieShelf) -> some View {
        if kind == .rent, movie.droppedFrom != nil {
            badgeText("PRICE DROP", background: .green, foreground: .white)
        } else if kind == .streaming, let service = movie.service {
            badgeText(service.displayName.uppercased(), background: service.color, foreground: .black)
        }
    }

    private func badgeText(_ text: String, background: Color, foreground: Color) -> some View {
        Text(verbatim: text)
            .font(.caption2.weight(.heavy))
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(background, in: RoundedRectangle(cornerRadius: 6))
            .padding(WTSpacing.md)
    }

    private func shortPrice(_ movie: Movie, kind: TVMovieShelf) -> String {
        if kind == .streaming, let service = movie.service { return "On \(service.displayName)" }
        return movie.priceLabel ?? ""
    }

    private func accessibilityLabel(_ movie: Movie, kind: TVMovieShelf) -> String {
        [movie.title, shortPrice(movie, kind: kind), movie.wasLabel, movie.metaLine].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    private func applePlan(for movie: Movie) -> DeepLinkPlan? {
        guard movie.appleUrl != nil, var plan = DeepLinkResolver.plan(for: movie.appleTVStandIn, platform: .tvOS) else { return nil }
        plan.label = "Open in Apple TV"
        return plan
    }

    private func streamingPlan(for movie: Movie) -> DeepLinkPlan? {
        guard let standIn = movie.streamingStandIn, var plan = DeepLinkResolver.plan(for: standIn, platform: .tvOS) else { return nil }
        plan.label = "Watch on \(plan.service.appName)"
        return plan
    }

    private func primaryPlan(for movie: Movie, kind: TVMovieShelf) -> DeepLinkPlan? {
        kind == .streaming ? (streamingPlan(for: movie) ?? applePlan(for: movie)) : (applePlan(for: movie) ?? streamingPlan(for: movie))
    }

    private var footer: String {
        var text = "Apple TV prices via JustWatch."
        if let checked = list.checkedDate {
            text += " Checked \(checked.formatted(date: .abbreviated, time: .shortened))."
        }
        return text
    }
}
