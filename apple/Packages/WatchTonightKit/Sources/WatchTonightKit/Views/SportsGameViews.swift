import SwiftUI

/// "8:15 PM" / "TBD". A game under way also gets a red LIVE pill above its start time (the time always shows,
/// 2026-11-19: Alex lost track of when live games had started).
public struct SportsStartLabel: View {
    private let game: SportsGame
    private let now: Date

    public init(game: SportsGame, now: Date) {
        self.game = game
        self.now = now
    }

    public var body: some View {
        let live = game.isOnNow(at: now)
        VStack(alignment: .leading, spacing: 3) {
            if live {
                Text("LIVE")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .accessibilityLabel(Text("Live now"))
            } else if game.isFinal {
                Text("FINAL")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .accessibilityLabel(Text("Final"))
            }
            time
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(live || game.isFinal ? .secondary : .primary)
        }
    }

    @ViewBuilder
    private var time: some View {
        if game.timeTBD {
            Text("TBD")
        } else {
            Text(game.startDate, format: .dateTime.hour().minute())
        }
    }
}

/// Team logos and names on one line ("[logo] Knicks at [logo] Pacers") over the league · note · broadcasters
/// line. Falls back to the plain title for events without two teams (F1 sessions).
public struct SportsGameSummary: View {
    private let game: SportsGame
    private let logoSize: CGFloat

    public init(game: SportsGame, logoSize: CGFloat = 20) {
        self.game = game
        self.logoSize = logoSize
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: WTSpacing.xxs) {
            if let teams = game.teamsInDisplayOrder {
                HStack(spacing: WTSpacing.sm) {
                    team(teams.first)
                    Text(teams.separator).font(.caption).foregroundStyle(.secondary)
                    team(teams.second)
                }
                .lineLimit(1)
            } else {
                Text(game.title).lineLimit(1)
            }
            if let standings = game.standingsLine {
                Text(verbatim: standings)
                    .font(WTFont.meta)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Text(game.detailLine)
                .font(WTFont.meta)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: game.displayTitle))
        .accessibilityValue(Text(verbatim: [game.standingsLine, game.detailLine].compactMap { $0 }.joined(separator: ", ")))
    }

    private func team(_ team: SportsTeam) -> some View {
        HStack(spacing: WTSpacing.xs) {
            RemoteImage(url: team.logoURL, maxPixelSize: Int(logoSize * 3), contentMode: .fit) { Color.clear }
                .frame(width: logoSize, height: logoSize)
            Text(verbatim: team.displayName)
        }
    }
}
