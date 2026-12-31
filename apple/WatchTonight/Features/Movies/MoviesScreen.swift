import SwiftUI
import WatchTonightKit

/// Movies tab (added 2026-11-14): recent movies once their Apple TV rental drops from premium (~$19.99) to a
/// normal price (≤ $5.99), movies that just arrived on Alex's services, and what's still premium. Data comes
/// from Convex `GET /movies`, refreshed from JustWatch every 6 hours. Tap a poster to open Apple TV (or the
/// service carrying it); the context menu has "Not for me".
struct MoviesScreen: View {
    @Environment(MoviesStore.self) private var movies

    var body: some View {
        content
            .navigationTitle(AppTab.movies.title)
            .modifier(LibraryTitleMode())
            #if os(macOS)
            .toolbar {
                ToolbarItem {
                    Button("Refresh", systemImage: "arrow.clockwise") { Task { await movies.load() } }
                        .help(Text("Refresh movies"))
                }
            }
            #endif
            .task { await movies.loadIfNeeded() }
    }

    @ViewBuilder
    private var content: some View {
        switch movies.phase {
        case .idle, .loading:
            ProgressView("Loading movies…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            EmptyState(kind: .error(message: message), primary: { Task { await movies.load() } })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded:
            if let list = movies.list, !list.isEmpty {
                MoviesPage(list: list)
            } else {
                ContentUnavailableView {
                    Label("No movies yet", systemImage: "film")
                } description: {
                    Text("Movie prices are checked every few hours.")
                } actions: {
                    Button("Check again") { Task { await movies.load() } }
                }
            }
        }
    }
}

private struct MoviesPage: View {
    let list: MovieList
    @Environment(MoviesStore.self) private var movies
    @State private var launcher = DeepLinkLauncher()

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: WTSpacing.lg, alignment: .top)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WTSpacing.xxl) {
                section("Worth Renting Now",
                        blurb: "Recent movies that rent for \(Movie.price(list.fairRentMax)) or less on Apple TV.",
                        movies: list.worthRenting, mode: .rent)
                section("New on Your Services",
                        blurb: "Just arrived on a service you already pay for. No rental needed.",
                        movies: list.streaming, mode: .streaming)
                section("Still Premium",
                        blurb: "Still $6.99 or more to rent, or buy-only. They move up when the price drops.",
                        movies: list.premium, mode: .premium)
                Text(footer)
                    .font(WTFont.meta)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, WTSpacing.lg)
            .padding(.vertical, WTSpacing.md)
        }
        .refreshable { await movies.load() }
        .deepLinkFailureDialog(launcher)
        .alert("Couldn't hide movie", isPresented: Binding(
            get: { movies.errorMessage != nil }, set: { if !$0 { movies.clearError() } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(movies.errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func section(_ title: LocalizedStringKey, blurb: String, movies items: [Movie], mode: MoviePosterMode) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: WTSpacing.md) {
                VStack(alignment: .leading, spacing: WTSpacing.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: WTSpacing.sm) {
                        Text(title).font(WTFont.sectionHeader)
                        Text("\(items.count)").monospacedDigit().foregroundStyle(.tertiary)
                    }
                    .accessibilityAddTraits(.isHeader)
                    Text(verbatim: blurb).font(.subheadline).foregroundStyle(.secondary)
                }
                LazyVGrid(columns: columns, alignment: .leading, spacing: WTSpacing.xl) {
                    ForEach(items) { movie in
                        MoviePosterButton(movie: movie, mode: mode, open: open, dismiss: dismiss)
                    }
                }
            }
        }
    }

    private var footer: String {
        var text = "Apple TV prices via JustWatch."
        if let checked = list.checkedDate {
            text += " Checked \(checked.formatted(date: .abbreviated, time: .shortened))."
        }
        if list.syncStatus == "error", let error = list.syncError {
            text += " Last check failed: \(error)"
        }
        return text
    }

    private func open(_ plan: DeepLinkPlan) {
        Task { await launcher.open(plan, openURL: openURL) }
    }

    @Environment(\.openURL) private var openURL

    private func dismiss(_ movie: Movie) {
        Task { await movies.dismiss(movie) }
    }
}

enum MoviePosterMode { case rent, streaming, premium }

/// Poster, title, meta line and price (or "Included with …"). Tap opens it; long-press for both links and Not for me.
private struct MoviePosterButton: View {
    let movie: Movie
    let mode: MoviePosterMode
    let open: (DeepLinkPlan) -> Void
    let dismiss: (Movie) -> Void

    private var applePlan: DeepLinkPlan? {
        guard movie.appleUrl != nil else { return nil }
        guard var plan = DeepLinkResolver.plan(for: movie.appleTVStandIn) else { return nil }
        plan.label = "Open in Apple TV"
        return plan
    }

    private var streamingPlan: DeepLinkPlan? {
        movie.streamingStandIn.flatMap { DeepLinkResolver.plan(for: $0) }.map { plan in
            var plan = plan
            plan.label = "Watch on \(plan.service.appName)"
            return plan
        }
    }

    private var primaryPlan: DeepLinkPlan? { mode == .streaming ? (streamingPlan ?? applePlan) : (applePlan ?? streamingPlan) }

    var body: some View {
        Button {
            if let primaryPlan { open(primaryPlan) }
        } label: {
            VStack(alignment: .leading, spacing: WTSpacing.xs) {
                poster
                Text(verbatim: movie.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !movie.metaLine.isEmpty {
                    Text(verbatim: movie.metaLine).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                priceLine
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let plan = streamingPlan { Button(plan.label, systemImage: "play.fill") { open(plan) } }
            if let plan = applePlan { Button(plan.label, systemImage: "appletv") { open(plan) } }
            Divider()
            Button("Not for Me", systemImage: "hand.thumbsdown") { dismiss(movie) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Not for me")) { dismiss(movie) }
    }

    private var poster: some View {
        Color.clear
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay {
                RemoteImage(url: movie.posterURL, maxPixelSize: 600) { ArtworkPlaceholder() }
            }
            .overlay(alignment: .topLeading) { badge }
            .clipShape(RoundedRectangle(cornerRadius: WTRadius.card, style: .continuous))
    }

    @ViewBuilder
    private var badge: some View {
        if mode == .rent, movie.droppedFrom != nil {
            badgeText("PRICE DROP", background: .green, foreground: .white)
        } else if mode == .streaming, let service = movie.service {
            badgeText(service.displayName.uppercased(), background: service.color, foreground: .black)
        }
    }

    private func badgeText(_ text: String, background: Color, foreground: Color) -> some View {
        Text(verbatim: text)
            .font(.caption2.weight(.heavy))
            .tracking(0.5)
            .foregroundStyle(foreground)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(background, in: RoundedRectangle(cornerRadius: 4))
            .padding(WTSpacing.sm)
    }

    @ViewBuilder
    private var priceLine: some View {
        if mode == .streaming, let service = movie.service {
            HStack(spacing: WTSpacing.xs) {
                ServiceDot(service)
                Text(verbatim: "Included with \(service.displayName)")
                if let since = movie.streamingSinceDate {
                    Text(verbatim: "· \(since.formatted(.relative(presentation: .named)))").foregroundStyle(.secondary)
                }
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
        } else if let label = movie.priceLabel {
            HStack(spacing: WTSpacing.xs) {
                Text(verbatim: label)
                    .fontWeight(.semibold)
                    .foregroundStyle(movie.priceState == .fair ? Color.green : movie.priceState == .dropping ? Color.orange : Color.secondary)
                if let was = movie.wasLabel {
                    Text(verbatim: was).strikethrough().foregroundStyle(.secondary)
                }
            }
            .font(.caption)
            .lineLimit(1)
        }
    }
}
