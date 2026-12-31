/**
 * Tonight's NBA starting lineups, for the Sports tab.
 *
 * The NBA publishes one public JSON file per US Eastern day (the one behind nba.com/players/todays-lineups). Teams hand
 * in their starters about half an hour before tip-off; until then a team's five are the NBA's guess, and until the day's
 * file exists the address redirects to an error page. ESPN only marks starters once a game is under way, so it can't be
 * the source; it is read here just to give each game the same id as in `GET /api/sports`.
 *
 * NBA only. Tennis has no lineups, and another league would need its own source here.
 */
import { easternDay, fetchScoreboardDay } from "./sports";

export interface LineupPlayer {
  firstName: string;
  lastName: string;
  position: string; // "PG", "SG", "SF", "PF", "C"
  photo: string; // 260x190 PNG with a clear background
}

export interface TeamLineup {
  confirmed: boolean; // false: the NBA's guess, the team hasn't announced yet
  players: LineupPlayer[]; // five, point guard to center; empty when the NBA lists none
}

export interface GameLineup {
  away: TeamLineup;
  home: TeamLineup;
}

export interface Lineups {
  generatedAt: string;
  /** By game id ("nba-401910220"). Only games where at least one team has announced. */
  games: Record<string, GameLineup>;
}

interface NbaPlayer {
  personId?: number;
  firstName?: string;
  lastName?: string;
  position?: string;
  lineupStatus?: string;
}

interface NbaTeam {
  teamAbbreviation?: string;
  players?: NbaPlayer[];
}

interface NbaGame {
  homeTeam?: NbaTeam;
  awayTeam?: NbaTeam;
}

/** Where the NBA's abbreviation differs from ESPN's. */
const ESPN_ABBREVIATION: Record<string, string> = { GSW: "GS", NOP: "NO", NYK: "NY", SAS: "SA", UTA: "UTAH", WAS: "WSH" };
const POSITIONS = ["PG", "SG", "SF", "PF", "C"];

async function fetchNbaDay(day: string): Promise<NbaGame[]> {
  const url = `https://stats.nba.com/js/data/leaders/00_daily_lineups_${day}.json`;
  const response = await fetch(url, { redirect: "manual", cache: "no-store", signal: AbortSignal.timeout(8000) });
  if (response.status >= 300 && response.status < 400) return []; // no file for this day yet
  if (!response.ok) throw new Error(`NBA lineups ${day}: HTTP ${response.status}`);
  return ((await response.json()) as { games?: NbaGame[] }).games ?? [];
}

function toLineup(team: NbaTeam | undefined): TeamLineup {
  // Starters are the ones with a position; the bench has none.
  const starters = (team?.players ?? []).filter((p) => p.position && POSITIONS.includes(p.position));
  if (starters.length !== 5) return { confirmed: false, players: [] };
  return {
    confirmed: starters.every((p) => p.lineupStatus === "Confirmed"),
    players: starters
      .sort((a, b) => POSITIONS.indexOf(a.position!) - POSITIONS.indexOf(b.position!))
      .map((p) => ({
        firstName: p.firstName?.trim() ?? "",
        lastName: p.lastName?.trim() ?? "",
        position: p.position!,
        photo: `https://cdn.nba.com/headshots/nba/latest/260x190/${p.personId}.png`,
      })),
  };
}

export async function fetchLineups(now = new Date()): Promise<Lineups> {
  const day = easternDay(now);
  const [nbaGames, events] = await Promise.all([fetchNbaDay(day), fetchScoreboardDay("basketball/nba", day)]);
  const byTeams = new Map<string, NbaGame>();
  const espn = (team?: NbaTeam) => ESPN_ABBREVIATION[team?.teamAbbreviation ?? ""] ?? team?.teamAbbreviation ?? "";
  for (const game of nbaGames) byTeams.set(`${espn(game.awayTeam)}@${espn(game.homeTeam)}`, game);

  const games: Record<string, GameLineup> = {};
  for (const event of events) {
    const side = (homeAway: string) =>
      event.competitions?.[0]?.competitors?.find((c) => c.homeAway === homeAway)?.team?.abbreviation ?? "";
    const game = byTeams.get(`${side("away")}@${side("home")}`);
    if (!game) continue;
    const lineup = { away: toLineup(game.awayTeam), home: toLineup(game.homeTeam) };
    if (lineup.away.confirmed || lineup.home.confirmed) games[`nba-${event.id}`] = lineup;
  }
  return { generatedAt: now.toISOString(), games };
}
