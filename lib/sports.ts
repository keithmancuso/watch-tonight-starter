/**
 * Upcoming sports schedule from ESPN's public scoreboard API, normalized for the Sports tab.
 *
 * Only start times and broadcasters are used (no live scores). Each game lists the national broadcasters ESPN
 * reports, and `watch` holds the streaming services from SERVICE_META that carry it, each with a link that
 * opens that service. The Apple apps decode the same payload from `GET /api/sports`
 * (`WatchTonightKit/Models/SportsGame.swift`), so keep the two in sync.
 */

export interface SportsTeam {
  name: string; // "Indiana Pacers", "Carlos Alcaraz"
  shortName: string; // "Pacers", "C. Alcaraz"
  abbreviation: string; // "BAL"
  logo?: string;
  rank?: number; // college poll rank, when ranked
  record?: string; // season win-loss, "25-15" (NBA)
  standing?: SportsStanding; // place in the conference (NBA)
}

/** Where a team sits in its conference: rank 3, conference "West" reads "3rd in West". */
export interface SportsStanding {
  rank: number; // 1 = best record in the conference (ESPN's playoff seed)
  conference: string; // "East", "West"
}

export interface SportsWatchOption {
  service: string; // SERVICE_META key: "peacock", "prime", ...
  url: string; // opens the service (sports hub or a search for the game)
  query: string; // what to search for in the service's app ("Knicks Pacers", "NBA")
}

export interface SportsGame {
  id: string;
  league: string; // "nba", "tennis"
  leagueName: string; // "NBA"
  sport: string; // "basketball", "tennis"
  startTime: string; // ISO 8601, UTC
  timeTBD: boolean;
  title: string; // "Knicks at Pacers", "C. Alcaraz vs F. Cobolli"
  away?: SportsTeam;
  home?: SportsTeam;
  note?: string; // "NBA Cup - Group Play", "Nitto ATP Finals · Group Stage"
  venue?: string;
  broadcasts: string[]; // national broadcasters, e.g. ["NBC", "Peacock"]
  watch: SportsWatchOption[]; // services Alex has that carry the game; empty = not streamable
  isLive: boolean;
  /** Over. Finished games stay listed for the rest of the evening (same 6-hour window) so a night whose
   * games already ended doesn't look empty (2026-12-03). */
  isFinal: boolean;
}

export interface SportsLeague {
  id: string;
  name: string;
  sport: string;
}

export interface SportsSchedule {
  generatedAt: string;
  leagues: SportsLeague[];
  games: SportsGame[];
}

interface LeagueConfig extends SportsLeague {
  /** ESPN "{sport}/{league}" scoreboards merged into this league (tennis reads both tours). */
  paths: string[];
  /** What to type into a service's search box to find this league's games. */
  searchName: string;
  /** ESPN standings path ("basketball/nba"); fills each team's record and conference place. */
  standingsPath?: string;
}

/**
 * Only what Alex actually follows (2026-11-13: "just NBA and tennis"). Add a league here and it shows up
 * on every platform; team sports and tennis are the two shapes `normalize` understands.
 */
export const SPORTS_LEAGUES: LeagueConfig[] = [
  { id: "nba", name: "NBA", sport: "basketball", paths: ["basketball/nba"], searchName: "NBA", standingsPath: "basketball/nba" },
  { id: "tennis", name: "Tennis", sport: "tennis", paths: ["tennis/atp", "tennis/wta"], searchName: "Tennis" },
];

/**
 * National broadcaster name (lowercased) → the streaming service that carries it live.
 * NBC simulcasts on Peacock, CBS on Paramount+, TNT/TBS/truTV on HBO Max, Hulu lives inside Disney+,
 * and Apple TV carries MLS and F1. ESPN's networks and ABC map to Disney+: Alex watches ESPN inside the Disney+
 * app, not the ESPN app (2026-11-19). Fox, Tennis Channel and regional networks map to nothing.
 */
const BROADCASTER_SERVICES: Record<string, string> = {
  nbc: "peacock",
  nbcsn: "peacock",
  peacock: "peacock",
  cbs: "paramount",
  "paramount+": "paramount",
  "paramount+ with showtime": "paramount",
  "prime video": "prime",
  "amazon prime video": "prime",
  "apple tv": "appletv",
  "apple tv+": "appletv",
  "mls season pass": "appletv",
  netflix: "netflix",
  tnt: "max",
  tbs: "max",
  trutv: "max",
  "hbo max": "max",
  max: "max",
  "disney+": "disney",
  hulu: "disney",
  espn: "disney",
  espn2: "disney",
  espnu: "disney",
  espnews: "disney",
  "espn+": "disney",
  "espn deportes": "disney",
  abc: "disney",
};

function ordinal(n: number): string {
  const tens = n % 100;
  const suffix = tens >= 11 && tens <= 13 ? "th" : ["th", "st", "nd", "rd"][n % 10] ?? "th";
  return `${n}${suffix}`;
}

/** "25-15 · 3rd in West", or whichever half is known. Every client shows the same words (2026-12-29). */
export function teamStandingText(team: Pick<SportsTeam, "record" | "standing">): string {
  const place = team.standing ? `${ordinal(team.standing.rank)} in ${team.standing.conference}` : "";
  return [team.record, place].filter(Boolean).join(" · ");
}

export function serviceForBroadcaster(name: string): string | undefined {
  return BROADCASTER_SERVICES[name.trim().toLowerCase()];
}

/**
 * Search text for the game in a service's app: the matchup where the service lists individual games
 * (Prime Video, Netflix, Disney+ for ESPN games), otherwise the league ("NHL" on HBO Max, "MLS" on Apple TV).
 */
export function watchQuery(service: string, game: { leagueSearch: string; matchup: string }): string {
  return service === "prime" || service === "netflix" || service === "disney" ? game.matchup : game.leagueSearch;
}

/** Opens the service where the game will be: its live sports page where one exists, otherwise a search. */
export function watchURL(service: string, game: { leagueSearch: string; matchup: string }): string {
  const q = encodeURIComponent(watchQuery(service, game));
  switch (service) {
    case "peacock":
      return "https://www.peacocktv.com/sports";
    case "paramount":
      return "https://www.paramountplus.com/live-tv/";
    case "prime":
      return `https://www.primevideo.com/search/ref=atv_nb_sr?phrase=${q}`;
    case "netflix":
      return `https://www.netflix.com/search?q=${q}`;
    case "appletv":
      return `https://tv.apple.com/us/search?term=${q}`;
    case "max":
      return `https://play.hbomax.com/search?q=${q}`;
    case "disney":
      return `https://www.disneyplus.com/search/${q}`;
    default:
      return "";
  }
}

// ---------------------------------------------------------------------------
// ESPN payload (only the fields used)

interface EspnTeam {
  displayName?: string;
  shortDisplayName?: string;
  name?: string;
  abbreviation?: string;
  logo?: string;
}

interface EspnAthlete {
  displayName?: string;
  shortName?: string;
  flag?: { href?: string };
}

interface EspnCompetitor {
  homeAway?: "home" | "away";
  records?: { type?: string; summary?: string }[];
  order?: number;
  team?: EspnTeam;
  athlete?: EspnAthlete;
  curatedRank?: { current?: number };
}

interface EspnStatus {
  type?: { state?: "pre" | "in" | "post"; completed?: boolean; name?: string };
}

interface EspnCompetition {
  id?: string;
  date?: string;
  timeValid?: boolean;
  competitors?: EspnCompetitor[];
  notes?: { headline?: string }[];
  venue?: { fullName?: string };
  round?: { displayName?: string };
  status?: EspnStatus;
  broadcasts?: { market?: string; names?: string[] }[];
  geoBroadcasts?: { type?: { shortName?: string }; market?: { type?: string }; media?: { shortName?: string } }[];
}

interface EspnEvent {
  id: string;
  name?: string;
  shortName?: string;
  date: string;
  status?: EspnStatus;
  competitions?: EspnCompetition[];
  /** Tennis: a tournament holds its matches in groupings ("Men's Singles", "Women's Doubles", ...). */
  groupings?: { grouping?: { displayName?: string }; competitions?: EspnCompetition[] }[];
}

const DAY_MS = 24 * 60 * 60 * 1000;
/** How far ahead the tab looks. */
export const SPORTS_WINDOW_DAYS = 7;

/** ESPN's `dates=` days are US Eastern calendar days. */
export function easternDay(date: Date): string {
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone: "America/New_York",
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
  }).formatToParts(date);
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? "";
  return `${get("year")}${get("month")}${get("day")}`;
}

export async function fetchScoreboardDay(path: string, day: string): Promise<EspnEvent[]> {
  const url = `https://site.api.espn.com/apis/site/v2/sports/${path}/scoreboard?dates=${day}&limit=300`;
  const response = await fetch(url, { signal: AbortSignal.timeout(8000) });
  if (!response.ok) throw new Error(`ESPN ${path} ${day}: HTTP ${response.status}`);
  const body = (await response.json()) as { events?: EspnEvent[] };
  return body.events ?? [];
}

function nationalBroadcasts(competition: EspnCompetition): string[] {
  const names: string[] = [];
  for (const geo of competition.geoBroadcasts ?? []) {
    if (geo.market?.type?.toLowerCase() !== "national") continue;
    if (geo.type?.shortName?.toLowerCase() === "radio") continue;
    const name = geo.media?.shortName?.trim();
    if (name) names.push(name);
  }
  for (const broadcast of competition.broadcasts ?? []) {
    if (broadcast.market?.toLowerCase() !== "national") continue;
    for (const name of broadcast.names ?? []) if (name.trim()) names.push(name.trim());
  }
  // De-duplicate case-insensitively, keeping the first spelling.
  const seen = new Set<string>();
  return names.filter((name) => {
    const key = name.toLowerCase();
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

function toTeam(competitor: EspnCompetitor | undefined): SportsTeam | undefined {
  const team = competitor?.team;
  if (!team) return undefined;
  const rank = competitor?.curatedRank?.current;
  return {
    name: team.displayName ?? team.name ?? "",
    shortName: team.shortDisplayName ?? team.name ?? team.displayName ?? "",
    abbreviation: team.abbreviation ?? "",
    logo: team.logo || undefined,
    rank: typeof rank === "number" && rank >= 1 && rank <= 25 ? rank : undefined,
    // Standings replace this when they load; the scoreboard's copy is the fallback.
    record: competitor?.records?.find((r) => r.type === "total")?.summary || undefined,
  };
}

function toPlayer(competitor: EspnCompetitor | undefined): SportsTeam | undefined {
  const athlete = competitor?.athlete;
  const name = athlete?.displayName?.trim();
  if (!name || name === "TBD") return undefined;
  return {
    name,
    shortName: athlete?.shortName?.trim() || name,
    abbreviation: "",
    logo: athlete?.flag?.href || undefined, // country flag
  };
}

/** Inside the window (started at most 6 hours ago, or within the next week; finished games included), not
 * postponed or cancelled. Returns the start in ms. */
function upcomingStart(competition: EspnCompetition, event: EspnEvent, now: number): number | undefined {
  const status = competition.status?.type?.name ?? event.status?.type?.name ?? "";
  if (status === "STATUS_POSTPONED" || status === "STATUS_CANCELED") return undefined;
  const start = Date.parse(competition.date ?? event.date);
  if (Number.isNaN(start)) return undefined;
  // Drop anything that should be long over (ESPN sometimes leaves stale "pre" rows) or too far out.
  if (start < now - 6 * 60 * 60 * 1000 || start > now + SPORTS_WINDOW_DAYS * DAY_MS) return undefined;
  return start;
}

function gameState(competition: EspnCompetition, event?: EspnEvent): string {
  return competition.status?.type?.state ?? event?.status?.type?.state ?? "pre";
}

function makeGame(
  league: LeagueConfig,
  id: string,
  competition: EspnCompetition,
  start: number,
  fields: { title: string; matchup: string; away?: SportsTeam; home?: SportsTeam; note?: string; venue?: string }
): SportsGame {
  const broadcasts = nationalBroadcasts(competition);
  const services: string[] = [];
  for (const broadcaster of broadcasts) {
    const service = serviceForBroadcaster(broadcaster);
    if (service && !services.includes(service)) services.push(service);
  }
  const target = { leagueSearch: league.searchName, matchup: fields.matchup };
  return {
    id,
    league: league.id,
    leagueName: league.name,
    sport: league.sport,
    startTime: new Date(start).toISOString(),
    timeTBD: competition.timeValid === false,
    title: fields.title,
    away: fields.away,
    home: fields.home,
    note: fields.note,
    venue: fields.venue,
    broadcasts,
    watch: services.map((service) => ({ service, url: watchURL(service, target), query: watchQuery(service, target) })),
    isLive: gameState(competition) === "in",
    isFinal: gameState(competition) === "post",
  };
}

/** Team sports: one competition per event, "Knicks at Pacers". */
function normalizeTeamGame(league: LeagueConfig, event: EspnEvent, now: number): SportsGame[] {
  const competition = event.competitions?.[0];
  if (!competition) return [];
  const start = upcomingStart(competition, event, now);
  if (start === undefined) return [];
  const away = toTeam(competition.competitors?.find((c) => c.homeAway === "away"));
  const home = toTeam(competition.competitors?.find((c) => c.homeAway === "home"));
  const title = away && home ? `${away.shortName} at ${home.shortName}` : event.name ?? event.shortName ?? "";
  const matchup = away && home ? `${away.shortName} ${home.shortName}` : title;
  return [
    makeGame(league, `${league.id}-${event.id}`, competition, start, {
      title,
      matchup,
      away,
      home,
      note: competition.notes?.find((n) => n.headline)?.headline,
      venue: competition.venue?.fullName,
    }),
  ];
}

/**
 * Tennis: an event is a tournament; list its singles matches once both players are known
 * ("Alcaraz vs Cobolli", note "Nitto ATP Finals · Group Stage"). Order of play is only set a day or so
 * ahead, so later matches carry `timeTBD` and sit under their scheduled day.
 */
function normalizeTennis(league: LeagueConfig, event: EspnEvent, now: number): SportsGame[] {
  const games: SportsGame[] = [];
  const tournament = (event.shortName ?? event.name ?? "").trim();
  for (const grouping of event.groupings ?? []) {
    if (!/singles/i.test(grouping.grouping?.displayName ?? "")) continue;
    for (const competition of grouping.competitions ?? []) {
      const start = upcomingStart(competition, event, now);
      if (start === undefined) continue;
      const players = [...(competition.competitors ?? [])].sort((a, b) => (a.order ?? 0) - (b.order ?? 0));
      const first = toPlayer(players[0]);
      const second = toPlayer(players[1]);
      if (!first || !second) continue;
      const round = competition.round?.displayName?.trim();
      games.push(
        makeGame(league, `${league.id}-${competition.id ?? `${event.id}-${first.name}-${second.name}`}`, competition, start, {
          title: `${first.shortName} vs ${second.shortName}`,
          matchup: `${first.name} ${second.name}`,
          // Clients list `home` first with "vs" for tennis, so the first-listed player goes there.
          home: first,
          away: second,
          note: [tournament, round].filter(Boolean).join(" · ") || undefined,
          venue: competition.venue?.fullName,
        })
      );
    }
  }
  return games;
}

function normalize(league: LeagueConfig, event: EspnEvent, now: number): SportsGame[] {
  return league.sport === "tennis" ? normalizeTennis(league, event, now) : normalizeTeamGame(league, event, now);
}

interface EspnStandings {
  children?: {
    name?: string; // "Eastern Conference"
    abbreviation?: string; // "East"
    standings?: {
      entries?: { team?: { abbreviation?: string }; stats?: { name?: string; value?: number; displayValue?: string }[] }[];
    };
  }[];
}

/** Team abbreviation → current record and conference place, from ESPN's standings. */
async function fetchStandings(path: string): Promise<Map<string, { record?: string; standing?: SportsStanding }>> {
  const url = `https://site.api.espn.com/apis/v2/sports/${path}/standings`;
  const response = await fetch(url, { signal: AbortSignal.timeout(8000) });
  if (!response.ok) throw new Error(`ESPN standings ${path}: HTTP ${response.status}`);
  const body = (await response.json()) as EspnStandings;
  const teams = new Map<string, { record?: string; standing?: SportsStanding }>();
  for (const group of body.children ?? []) {
    const conference = group.abbreviation?.trim() || group.name?.replace(/ Conference$/, "").trim() || "";
    for (const entry of group.standings?.entries ?? []) {
      const abbreviation = entry.team?.abbreviation;
      if (!abbreviation) continue;
      const stat = (name: string) => entry.stats?.find((s) => s.name === name);
      const seed = stat("playoffSeed")?.value;
      const wins = stat("wins")?.value;
      const losses = stat("losses")?.value;
      teams.set(abbreviation, {
        record: typeof wins === "number" && typeof losses === "number" ? `${wins}-${losses}` : stat("overall")?.displayValue,
        standing: typeof seed === "number" && seed >= 1 && conference ? { rank: seed, conference } : undefined,
      });
    }
  }
  return teams;
}

/** Every league's games from now (plus anything live) through the next week, soonest first. */
export async function fetchSportsSchedule(nowDate = new Date()): Promise<SportsSchedule> {
  const now = nowDate.getTime();
  // Yesterday (ET) catches late games still running after midnight; +7 covers the window.
  const days: string[] = [];
  for (let offset = -1; offset <= SPORTS_WINDOW_DAYS; offset++) {
    days.push(easternDay(new Date(now + offset * DAY_MS)));
  }

  // Standings load alongside the scoreboards; a failure only drops records and places.
  const standingsByLeague = new Map(
    SPORTS_LEAGUES.filter((league) => league.standingsPath).map((league) => [
      league.id,
      fetchStandings(league.standingsPath!).catch((error) => {
        console.warn("[sports]", error);
        return undefined;
      }),
    ])
  );

  const results = await Promise.allSettled(
    SPORTS_LEAGUES.flatMap((league) =>
      league.paths.flatMap((path) => days.map(async (day) => ({ league, events: await fetchScoreboardDay(path, day) })))
    )
  );

  const byID = new Map<string, SportsGame>();
  for (const result of results) {
    if (result.status === "rejected") {
      console.warn("[sports]", result.reason);
      continue;
    }
    for (const event of result.value.events) {
      for (const game of normalize(result.value.league, event, now)) byID.set(game.id, game);
    }
  }

  for (const [leagueID, pending] of standingsByLeague) {
    const standings = await pending;
    if (!standings) continue;
    for (const game of byID.values()) {
      if (game.league !== leagueID) continue;
      for (const team of [game.away, game.home]) {
        const entry = team && standings.get(team.abbreviation);
        if (!team || !entry) continue;
        team.record = entry.record ?? team.record;
        team.standing = entry.standing;
      }
    }
  }

  const games = [...byID.values()].sort(
    (a, b) => a.startTime.localeCompare(b.startTime) || a.leagueName.localeCompare(b.leagueName) || a.title.localeCompare(b.title)
  );

  return {
    generatedAt: new Date(now).toISOString(),
    leagues: SPORTS_LEAGUES.map(({ id, name, sport }) => ({ id, name, sport })),
    games,
  };
}
