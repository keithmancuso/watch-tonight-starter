// "Top 10 outside the US" in Riley's view of the TV tab: what the rest of the world is watching, best
// first. Counted straight, nine of the ten are American shows that the other Top 10 already has, so this keeps to shows
// made without a US producer. Any language: Alex's English-only rule is for his own picks.
//
// The order adds up two public sources, neither with a key: JustWatch's daily chart in each of the countries below
// (every service, but it counts what people look up, not what they watch), and Netflix's own weekly views worldwide.
// Like lib/topShows.ts it returns more than ten, and the TV app takes out what Riley has already decided on.

import { findTrailer, get, type JwNode, justWatch, lookUpAll, normalize, onHisServices, searchJustWatch, type TopShow, wideArt } from "./topShows";

export type AbroadShow = Omit<TopShow, "service"> & {
  /** Missing when none of their services has it in the US. */
  service?: string;
  /** Then: another service that does. Neither means it can't be streamed in the US at all. */
  elsewhere?: string;
  /** Where it was made: "Turkey", "Norway & Sweden". */
  from: string;
};

const COUNTRIES = (
  "GB IE FR DE AT CH ES PT IT BE NL SE DK NO FI PL CZ HU RO GR TR CA AU NZ IN JP KR TH ID PH MY SG TW BR MX AR CO CL PE ZA EG SA AE"
).split(" ");
const PER_COUNTRY = 20;
/** Netflix's #1 from outside the US (3 to 4 million views) then counts like a top 10 place in about ten countries. */
const POINTS_PER_MILLION_VIEWS = 30;
const NETFLIX = "https://www.netflix.com/tudum/top10/data/all-weeks-global.tsv";
const KEEP = 24;
/** Fewer than this means a source changed or refused us: an error, not a short list. */
const FEWEST = 10;
const FEWEST_COUNTRIES = 25;

const CHART_QUERY = `
query Chart($country: Country!, $first: Int!) {
  streamingCharts(country: $country, first: $first, filter: { objectType: SHOW, category: DAILY_POPULARITY_SAME_CONTENT_TYPE }) {
    edges {
      streamingChartInfo { rank }
      node {
        id
        ... on Show {
          content(country: US, language: "en") {
            title originalTitle originalReleaseYear originalReleaseDate shortDescription productionCountries
            backdrops { backdropUrl }
            scoring { tomatoMeter }
          }
          offers(country: US, platform: WEB) { monetizationType standardWebURL package { shortName clearName } }
        }
      }
    }
  }
}`;

type Chart = { streamingCharts: { edges: { streamingChartInfo: { rank: number }; node: JwNode }[] } };

function madeAbroad(node: JwNode) {
  const countries = node.content.productionCountries ?? [];
  return countries.length > 0 && !countries.includes("US");
}

/** Last week's twenty most watched series on Netflix, English and not, with their views in millions. */
async function netflixWeek(): Promise<{ title: string; views: number }[]> {
  const [head, ...rows] = (await get(NETFLIX)).trim().split(/\r?\n/).map((line) => line.split("\t"));
  const at = (name: string) => {
    const i = head.indexOf(name);
    if (i < 0) throw new Error(`Netflix's file has no ${name} column`);
    return i;
  };
  const [week, category, title, views] = ["week", "category", "show_title", "weekly_views"].map(at);
  const latest = rows.reduce((max, r) => (r[week] > max ? r[week] : max), "");
  return rows
    .filter((r) => r[week] === latest && r[category].startsWith("TV"))
    .map((r) => ({ title: r[title], views: Number(r[views]) / 1e6 }))
    .filter((s) => s.views > 0);
}

/** The Netflix show with this title: others share plain ones like "Gift". */
async function onNetflix(title: string): Promise<JwNode | null> {
  const nodes = await searchJustWatch(title);
  return (
    nodes.find((n) => normalize(n.content.title) === normalize(title) && n.offers.some((o) => /^nf/.test(o.package.shortName))) ?? null
  );
}

function elsewhere(node: JwNode): string | undefined {
  const offers = node.offers.filter((o) => ["FLATRATE", "ADS", "FREE"].includes(o.monetizationType));
  // The service itself before its channel inside another one ("BritBox Amazon Channel").
  const offer = offers.find((o) => !/channel/i.test(o.package.clearName)) ?? offers[0];
  return offer?.package.clearName.replace(/\s+(?:Amazon|Apple TV|Roku)\b.*channel$/i, "");
}

/** By the title it has here, then by its own ("Rauls" for "Grifters"), if that's in our alphabet. */
async function trailer({ content: c }: JwNode): Promise<string | undefined> {
  const year = c.originalReleaseYear ?? undefined;
  const own = c.originalTitle && normalize(c.originalTitle).length > 3 ? c.originalTitle : null;
  return (await findTrailer(c.title, year)) ?? (own && own !== c.title ? await findTrailer(own, year) : undefined);
}

async function details(node: JwNode): Promise<AbroadShow> {
  const c = node.content;
  const names = new Intl.DisplayNames("en", { type: "region" });
  const mine = onHisServices(node);
  return {
    title: c.title,
    year: c.originalReleaseYear ?? undefined,
    ...(mine ?? { elsewhere: elsewhere(node) }),
    from: (c.productionCountries ?? []).slice(0, 2).map((code) => (code === "TR" ? "Turkey" : code === "GB" ? "UK" : names.of(code))).join(" & "),
    thumbnailUrl: wideArt(node),
    synopsis: c.shortDescription ?? undefined,
    rottenTomatoesScore: c.scoring?.tomatoMeter ?? undefined,
    trailerUrl: await trailer(node),
  };
}

/** The whole list, best first. Throws when JustWatch is down, so a broken run is never cached as the list. */
export async function fetchTopAbroad(): Promise<{ checkedAt: number; shows: AbroadShow[] }> {
  const scores = new Map<string, { node: JwNode; points: number }>();
  const add = (node: JwNode, points: number) => {
    if (!madeAbroad(node)) return;
    const s = scores.get(node.id);
    if (s) s.points += points;
    else scores.set(node.id, { node, points });
  };

  const [charts, netflix] = await Promise.all([
    lookUpAll(COUNTRIES, (c) => c, (country) => justWatch<Chart>(CHART_QUERY, { country, first: PER_COUNTRY })),
    netflixWeek().catch((e) => {
      console.warn("Netflix's weekly list failed:", e instanceof Error ? e.message : e);
      return [];
    }),
  ]);
  const answered = charts.filter((c) => c?.streamingCharts.edges.length).length;
  if (answered < FEWEST_COUNTRIES) throw new Error(`Only ${answered} of ${COUNTRIES.length} countries' charts came back`);
  for (const chart of charts) {
    for (const { streamingChartInfo, node } of chart?.streamingCharts.edges ?? []) {
      add(node, PER_COUNTRY + 1 - streamingChartInfo.rank);
    }
  }
  const nodes = await lookUpAll(netflix, (s) => s.title, (s) => onNetflix(s.title));
  nodes.forEach((node, i) => node && add(node, netflix[i].views * POINTS_PER_MILLION_VIEWS));

  const best = [...scores.values()].sort((a, b) => b.points - a.points).slice(0, KEEP);
  const shows = (await lookUpAll(best, (s) => s.node.content.title, (s) => details(s.node))).filter((s) => s !== null);
  if (shows.length < FEWEST) throw new Error(`Only ${shows.length} shows from outside the US`);
  return { checkedAt: Date.now(), shows };
}
