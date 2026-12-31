// The TV tab's Top 10: the most popular shows on his streaming services, in Rotten Tomatoes'
// order, like the Movies tab's top 10s (convex/movieCharts.ts). The order comes from the JSON-LD block in RT's browse
// page (no key; robots.txt allows /browse). JustWatch says which of his services has each show and supplies the art,
// and RT's own page for the show says what language it was made in, since he only wants English ones.
//
// This returns a long ranked list, not ten: the TV app takes out what he's watching or done with (from GET /shows, so
// a status change shows at once) and draws the first ten left.

export type TopShow = {
  title: string;
  /** Rotten Tomatoes' title where it differs ("Harry Potter and the Philosopher's Stone"), for matching his lists. */
  otherTitle?: string;
  year?: number;
  service: string;
  appUrl?: string;
  thumbnailUrl?: string;
  synopsis?: string;
  rottenTomatoesScore?: number;
  /** YouTube, for the first season (he hasn't seen it): what a click on the tile plays. */
  trailerUrl?: string;
};

const RT_AFFILIATES = "apple-tv-plus,disney-plus,hulu,max,netflix,paramount-plus,peacock,prime-video";
/** page=2 returns the first two pages together, 50 shows. */
const CHART = `https://www.rottentomatoes.com/browse/tv_series_browse/affiliates:${RT_AFFILIATES}~sort:popular?page=2`;
const JUSTWATCH = "https://apis.justwatch.com/graphql";
const CINEMETA = "https://v3-cinemeta.strem.io";
const LOOKUPS_AT_ONCE = 8;
/** Fewer than this means a source changed or refused us: an error, not a short list. */
const FEWEST = 15;

const BROWSER = {
  "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
  "Accept-Language": "en-US,en;q=0.9",
};

/** JustWatch package → SERVICE_META id for the services Alex pays for (as in convex/movies.ts), in the order to
 *  prefer when a show is on several. Netflix and Prime Video license other services' shows, so they come late. */
const PACKAGES: [string, string][] = [
  ["ppp", "paramount"],
  ["ppe", "paramount"],
  ["dnp", "disney"],
  ["hlu", "disney"], // Hulu lives inside Disney+
  ["mxx", "max"],
  ["atp", "appletv"],
  ["pct", "peacock"],
  ["pcp", "peacock"],
  ["amp", "prime"],
  ["nfx", "netflix"],
  ["nfa", "netflix"],
  ["stz", "starz"],
];
const ENGLISH_COUNTRIES = ["US", "GB", "CA", "AU", "NZ", "IE"];

type RtShow = { title: string; date?: string; score?: number; url?: string };

export type JwNode = {
  id: string;
  content: {
    title: string;
    originalTitle: string | null;
    originalReleaseYear: number | null;
    originalReleaseDate: string | null;
    shortDescription: string | null;
    productionCountries: string[] | null;
    backdrops: { backdropUrl: string }[] | null;
    scoring: { tomatoMeter: number | null } | null;
  };
  offers: { monetizationType: string; standardWebURL: string | null; package: { shortName: string; clearName: string } }[];
};

export function normalize(title: string): string {
  return title
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/&/g, " and ")
    .replace(/^the\s+/, "")
    .replace(/[^a-z0-9]+/g, "");
}

function decodeEntities(text: string) {
  return text
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
    .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&amp;/g, "&");
}

export async function get(url: string): Promise<string> {
  const res = await fetch(url, { headers: BROWSER, cache: "no-store", signal: AbortSignal.timeout(10_000) });
  if (!res.ok) throw new Error(`${new URL(url).host} HTTP ${res.status}`);
  return await res.text();
}

/** The ranked shows in a Rotten Tomatoes browse page. */
function parseChart(html: string): RtShow[] {
  for (const [, block] of html.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)) {
    let data;
    try {
      data = JSON.parse(block);
    } catch {
      continue;
    }
    const list = data?.itemListElement?.itemListElement ?? data?.itemListElement;
    if (!Array.isArray(list)) continue;
    return list
      .filter((item) => item?.["@type"] === "TVSeries" && typeof item.name === "string")
      .map((item) => {
        const score = parseInt(item.aggregateRating?.ratingValue, 10);
        return {
          title: decodeEntities(item.name),
          date: typeof item.dateCreated === "string" ? item.dateCreated : undefined,
          score: Number.isNaN(score) ? undefined : score,
          url: typeof item.url === "string" ? item.url : undefined,
        };
      });
  }
  return [];
}

const SHOWS_QUERY = `
query Shows($title: String!) {
  popularTitles(country: US, first: 8, filter: { objectTypes: [SHOW], searchQuery: $title }, sortBy: POPULAR) {
    edges { node {
      id
      content(country: US, language: "en") {
        title originalTitle originalReleaseYear originalReleaseDate shortDescription productionCountries
        backdrops { backdropUrl }
        scoring { tomatoMeter }
      }
      offers(country: US, platform: WEB) { monetizationType standardWebURL package { shortName clearName } }
    } }
  }
}`;

/** A JustWatch GraphQL query's data; throws on any error. */
export async function justWatch<T>(query: string, variables: Record<string, unknown>): Promise<T> {
  const res = await fetch(JUSTWATCH, {
    method: "POST",
    headers: { "Content-Type": "application/json", Accept: "application/json" },
    body: JSON.stringify({ query, variables }),
    cache: "no-store",
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) throw new Error(`JustWatch HTTP ${res.status}`);
  const json = (await res.json()) as { data?: T; errors?: { message: string }[] };
  if (json.errors?.length || !json.data) throw new Error(`JustWatch: ${json.errors?.[0]?.message ?? "no data"}`);
  return json.data;
}

/** JustWatch's shows for a title, the most popular first. */
export async function searchJustWatch(title: string): Promise<JwNode[]> {
  const data = await justWatch<{ popularTitles: { edges: { node: JwNode }[] } }>(SHOWS_QUERY, { title });
  return data.popularTitles.edges.map((e) => e.node);
}

/** Runs `look` over the list a few at a time. One that fails is logged and comes back null. */
export async function lookUpAll<A, B>(list: A[], name: (item: A) => string, look: (item: A) => Promise<B | null>): Promise<(B | null)[]> {
  const found: (B | null)[] = new Array(list.length).fill(null);
  let next = 0;
  await Promise.all(
    Array.from({ length: LOOKUPS_AT_ONCE }, async () => {
      while (next < list.length) {
        const i = next++;
        try {
          found[i] = await look(list[i]);
        } catch (e) {
          console.warn(`Lookup failed for ${name(list[i])}:`, e instanceof Error ? e.message : e);
        }
      }
    })
  );
  return found;
}

/** The same show on JustWatch: this title within two years, else one that premiered within a day of it and whose
 *  title starts the same ("Harry Potter" for "Harry Potter and the Philosopher's Stone"). */
async function onJustWatch(show: RtShow): Promise<JwNode | null> {
  const nodes = await searchJustWatch(show.title);
  const wanted = normalize(show.title);
  const year = show.date ? Number(show.date.slice(0, 4)) : null;
  const off = (n: JwNode) => (year && n.content.originalReleaseYear ? Math.abs(n.content.originalReleaseYear - year) : 0);
  const [exact] = nodes
    .filter((n) => normalize(n.content.title) === wanted && off(n) <= 2)
    .sort((a, b) => off(a) - off(b));
  if (exact) return exact;
  return (
    nodes.find((n) => {
      const title = normalize(n.content.title);
      const days = Math.abs(Date.parse(n.content.originalReleaseDate ?? "") - Date.parse(show.date ?? "")) / 86_400_000;
      return title.length > 3 && days <= 1 && (wanted.startsWith(title) || title.startsWith(wanted));
    }) ?? null
  );
}

export function onHisServices(node: JwNode) {
  for (const [shortName, service] of PACKAGES) {
    const offer = node.offers.find(
      (o) => o.package.shortName === shortName && (o.monetizationType === "FLATRATE" || o.monetizationType === "ADS")
    );
    if (!offer) continue;
    // Paramount+ links name one episode; the show's own page is what its TV app is known to open.
    const appUrl = offer.standardWebURL?.replace(/(paramountplus\.com\/shows\/[^/]+\/).*$/, "$1");
    return { service, appUrl };
  }
  return null;
}

/** By Rotten Tomatoes' "Original Language" for the show; where it lists none, by where it was made. */
async function isEnglish(show: RtShow, node: JwNode): Promise<boolean> {
  const page = show.url ? await get(show.url).catch(() => "") : "";
  const language = page.match(/>Original Language<\/rt-text>[\s\S]{0,400}?data-qa="item-value"[^>]*>\s*([^<]+)</)?.[1];
  if (language) return /^English/i.test(language.trim());
  return (node.content.productionCountries ?? []).some((c) => ENGLISH_COUNTRIES.includes(c));
}

/** A trailer that would show him later seasons of something he hasn't started. */
const LATER_SEASON = /\b(?:season|series|s)\s*0?(?:[2-9]|1\d)\b/i;
const NOT_THE_TRAILER = /\b(?:concept|fan[- ]?made|parody|reaction|review|breakdown|explained)\b/i;

/** The studio's own uploads for this show, as Cinemeta lists them (any season, in no useful order). */
async function cinemetaTrailers(title: string, year?: number): Promise<string[]> {
  const search = JSON.parse(await get(`${CINEMETA}/catalog/series/top/search=${encodeURIComponent(title)}.json`)) as {
    metas?: { id: string; name: string; releaseInfo?: string }[];
  };
  const match = search.metas?.find(
    (m) => normalize(m.name) === normalize(title) && (!year || Math.abs((parseInt(m.releaseInfo ?? "", 10) || 0) - year) <= 1)
  );
  if (!match) return [];
  const { meta } = JSON.parse(await get(`${CINEMETA}/meta/series/${match.id}.json`)) as {
    meta?: { trailers?: { source: string }[] };
  };
  return (meta?.trailers ?? []).map((t) => t.source).filter((id) => /^[\w-]{11}$/.test(id));
}

const startsWithThe = (text: string) => /^\s*the\s/i.test(text);

/** A video that names another year is for something else with the same title: "The Grifters trailer 1990". */
function otherYear(name: string, title: string, year?: number): boolean {
  const years = name.replace(title, "").match(/\b(?:19|20)\d\d\b/g) ?? [];
  return !!year && years.length > 0 && !years.some((y) => Math.abs(Number(y) - year) <= 1);
}

/** YouTube's own search, which starts refusing after a few dozen in a row, so only for shows Cinemeta can't help with. */
async function youtubeTrailers(title: string, year?: number): Promise<string[]> {
  const query = encodeURIComponent(`${title} ${year ?? ""} official trailer`);
  const html = await get(`https://www.youtube.com/results?hl=en&gl=US&search_query=${query}`);
  const pattern = /"videoRenderer":\{"videoId":"([\w-]{11})"[\s\S]{0,3000}?"title":\{"runs":\[\{"text":"((?:[^"\\]|\\.)*)"/g;
  return [...html.matchAll(pattern)]
    .filter(([, , name]) => /trailer/i.test(name) && normalize(name).startsWith(normalize(title)))
    .filter(([, , name]) => startsWithThe(name) === startsWithThe(title) && !otherYear(name, title, year))
    .map(([, id]) => id)
    .slice(0, 5);
}

/** The first of these that plays outside YouTube and isn't for a later season: "<Title> Official Trailer" (not a box set's,
 *  "Ted Lasso: The Richmond Way") before any other trailer, and those before a teaser or clip. */
async function playable(ids: string[], title: string): Promise<string | undefined> {
  const names = await Promise.all(
    ids.map(async (id) => {
      const url = encodeURIComponent(`https://www.youtube.com/watch?v=${id}`);
      const video = await get(`https://www.youtube.com/oembed?format=json&url=${url}`).catch(() => null); // 401/403: not embeddable
      return video ? String(JSON.parse(video).title) : null;
    })
  );
  const good = ids
    .map((id, i) => ({ id, name: names[i] }))
    .filter((v): v is { id: string; name: string } => !!v.name && !LATER_SEASON.test(v.name) && !NOT_THE_TRAILER.test(v.name));
  const plain = normalize(`${title} Official Trailer`);
  return (good.find((v) => normalize(v.name).startsWith(plain)) ?? good.find((v) => /trailer/i.test(v.name) && !/teaser/i.test(v.name)) ?? good[0])?.id;
}

export async function findTrailer(title: string, year?: number): Promise<string | undefined> {
  for (const source of [cinemetaTrailers, youtubeTrailers]) {
    try {
      const id = await playable(await source(title, year), title);
      if (id) return `https://www.youtube.com/watch?v=${id}`;
    } catch (e) {
      console.warn(`Trailer lookup failed for ${title}:`, e instanceof Error ? e.message : e);
    }
  }
}

export function wideArt(node: JwNode): string | undefined {
  const backdrop = node.content.backdrops?.[0]?.backdropUrl;
  return backdrop
    ? `https://images.justwatch.com${backdrop.replace("{profile}", "s1440").replace("{format}", "jpg")}`
    : undefined;
}

async function lookUp(show: RtShow): Promise<TopShow | null> {
  const node = await onJustWatch(show);
  const offer = node && onHisServices(node);
  if (!node || !offer || !(await isEnglish(show, node))) return null;
  const c = node.content;
  return {
    title: c.title,
    otherTitle: normalize(c.title) === normalize(show.title) ? undefined : show.title,
    year: c.originalReleaseYear ?? undefined,
    ...offer,
    thumbnailUrl: wideArt(node),
    synopsis: c.shortDescription ?? undefined,
    rottenTomatoesScore: show.score ?? c.scoring?.tomatoMeter ?? undefined,
    trailerUrl: await findTrailer(c.title, c.originalReleaseYear ?? undefined),
  };
}

/** The whole chart, best first. Throws when a source is down, so a broken run is never cached as the list. */
export async function fetchTopShows(): Promise<{ checkedAt: number; shows: TopShow[] }> {
  const chart = parseChart(await get(CHART));
  if (chart.length < FEWEST) throw new Error(`Rotten Tomatoes list has ${chart.length} shows; the page may have changed`);
  const found = await lookUpAll(chart, (show) => show.title, lookUp);
  const shows = found.filter((s): s is TopShow => s !== null);
  if (shows.length < FEWEST) throw new Error(`Only ${shows.length} of ${chart.length} shows matched`);
  return { checkedAt: Date.now(), shows };
}
