import { internalAction, internalMutation, internalQuery } from "./_generated/server";
import type { ActionCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { v } from "convex/values";
import { fetchPopular, normalizeTitle, toIncoming } from "./movies";
import type { IncomingMovie } from "./movies";

// The Movies tab's two top 10s. The order is Rotten
// Tomatoes' own: its "most popular" at-home list and its top-grossing in-theaters
// list, both read from the JSON-LD block in the page (no key; robots.txt allows
// /browse). JustWatch supplies everything else about each movie. The at-home list
// mixes in $20 rentals, so "streaming" keeps only what JustWatch says is included
// with one of Alex's services. When a run fails, the last good list stays.

const RT = "https://www.rottentomatoes.com/browse";
/** page=2 returns the first two pages together, about 50 movies. */
const STREAMING_PAGE = `${RT}/movies_at_home/sort:popular?page=2`;
const THEATERS_PAGE = `${RT}/movies_in_theaters/sort:top_box_office`;
/** A few past ten, so hiding one ("Not for me") still leaves ten. */
const KEEP = 15;

const DAY = 24 * 60 * 60 * 1000;
const TRAILER_LOOKUPS_PER_RUN = 40;
const TRAILER_RETRY_DAYS = 3;
const BROWSER = {
  "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
  "Accept-Language": "en-US,en;q=0.9",
};

type RtMovie = { title: string; year?: number; score?: number; posterUrl?: string; url?: string };

function decodeEntities(text: string) {
  return text
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
    .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    .replace(/&quot;/g, '"')
    .replace(/&apos;/g, "'")
    .replace(/&amp;/g, "&");
}

/** The ranked movies in a Rotten Tomatoes browse page. */
export function parseRottenTomatoes(html: string): RtMovie[] {
  for (const [, block] of html.matchAll(/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g)) {
    let data;
    try {
      data = JSON.parse(block);
    } catch {
      continue;
    }
    const list = Array.isArray(data?.itemListElement) ? data.itemListElement : data?.itemListElement?.itemListElement;
    if (!Array.isArray(list)) continue;
    return list
      .filter((item) => item?.["@type"] === "Movie" && typeof item.name === "string")
      .map((item) => {
        const year = Number(String(item.dateCreated ?? "").match(/\d{4}/)?.[0]);
        const score = item.aggregateRating?.ratingValue;
        return {
          title: decodeEntities(item.name),
          year: year || undefined,
          score: score === undefined || score === null || score === "" || Number.isNaN(Number(score)) ? undefined : Number(score),
          posterUrl: typeof item.image === "string" ? item.image : undefined,
          url: typeof item.url === "string" ? item.url : undefined,
        };
      });
  }
  return [];
}

async function readChart(url: string): Promise<RtMovie[]> {
  const res = await fetch(url, { headers: BROWSER });
  if (!res.ok) throw new Error(`Rotten Tomatoes HTTP ${res.status}`);
  const movies = parseRottenTomatoes(await res.text());
  if (movies.length < 10) throw new Error(`Rotten Tomatoes list has ${movies.length} movies; the page may have changed`);
  return movies;
}

/** The same movie on JustWatch: exactly this title, nearest year (a festival year can be one or two off). */
async function lookUp(movie: RtMovie): Promise<IncomingMovie | null> {
  const nodes = await fetchPopular({ objectTypes: ["MOVIE"], searchQuery: movie.title }, 1, 8);
  const wanted = normalizeTitle(movie.title);
  const off = (year: number | null) => (movie.year && year ? Math.abs(year - movie.year) : 0);
  const [best] = nodes
    .filter((n) => normalizeTitle(n.content.title) === wanted && off(n.content.originalReleaseYear) <= 2)
    .sort((a, b) => off(a.content.originalReleaseYear) - off(b.content.originalReleaseYear));
  if (!best) return null;
  const found = toIncoming(best);
  return movie.score === undefined ? found : { ...found, rottenTomatoesScore: movie.score };
}

/** Walks a chart in order, five lookups at a time, until KEEP movies pass. */
async function collect(chart: RtMovie[], pick: (movie: RtMovie, found: IncomingMovie | null) => IncomingMovie | null) {
  const kept: IncomingMovie[] = [];
  for (let i = 0; i < chart.length && kept.length < KEEP; i += 5) {
    const batch = chart.slice(i, i + 5);
    const found = await Promise.all(batch.map(lookUp));
    batch.forEach((movie, j) => {
      const picked = pick(movie, found[j]);
      if (picked && !kept.some((k) => k.jwId === picked.jwId)) kept.push(picked);
    });
  }
  return kept.slice(0, KEEP);
}

const CHARTS = {
  streaming: async () =>
    await collect(await readChart(STREAMING_PAGE), (_, found) => (found?.streamingService ? found : null)),
  // One JustWatch doesn't know keeps its place, with what Rotten Tomatoes has on it.
  theaters: async () =>
    await collect(await readChart(THEATERS_PAGE), (movie, found) =>
      found ?? {
        jwId: `rt:${movie.url?.split("/m/")[1] ?? normalizeTitle(movie.title)}`,
        title: movie.title,
        year: movie.year,
        posterUrl: movie.posterUrl,
        rottenTomatoesScore: movie.score,
      }
    ),
};

/** Both top 10s, then trailers for anything on the tab that has none. */
export const refresh = internalAction({
  args: {},
  handler: async (ctx) => {
    const result: Record<string, number | string> = {};
    for (const chart of ["streaming", "theaters"] as const) {
      try {
        const movies = await CHARTS[chart]();
        if (movies.length < 5) throw new Error(`only ${movies.length} movies matched`);
        const checkedAt = Date.now();
        await ctx.runMutation(internal.movies.upsertMovies, { movies, checkedAt });
        await ctx.runMutation(internal.movieCharts.saveChart, { chart, jwIds: movies.map((m) => m.jwId), checkedAt });
        result[chart] = movies.length;
      } catch (e) {
        result[chart] = e instanceof Error ? e.message : String(e);
        console.error(`Movie top 10 (${chart}) failed:`, result[chart]);
      }
    }
    result.trailers = await findTrailers(ctx);
    return result;
  },
});

export const saveChart = internalMutation({
  args: {
    chart: v.union(v.literal("streaming"), v.literal("theaters")),
    jwIds: v.array(v.string()),
    checkedAt: v.number(),
  },
  handler: async (ctx, args) => {
    const existing = await ctx.db
      .query("movie_charts")
      .withIndex("by_chart", (q) => q.eq("chart", args.chart))
      .unique();
    if (existing) await ctx.db.patch(existing._id, args);
    else await ctx.db.insert("movie_charts", args);
    return null;
  },
});

// ---- Trailers ----------------------------------------------------------------

async function cinemetaTrailers(title: string, year?: number): Promise<string[]> {
  const base = "https://v3-cinemeta.strem.io";
  const search = await fetch(`${base}/catalog/movie/top/search=${encodeURIComponent(title)}.json`);
  if (!search.ok) throw new Error(`Cinemeta HTTP ${search.status}`);
  const { metas = [] } = (await search.json()) as { metas?: { id: string; name: string; releaseInfo?: string }[] };
  const match = metas.find(
    (m) => normalizeTitle(m.name) === normalizeTitle(title) && (!year || Math.abs((parseInt(m.releaseInfo ?? "", 10) || 0) - year) <= 1)
  );
  if (!match) return [];
  const res = await fetch(`${base}/meta/movie/${match.id}.json`);
  if (!res.ok) throw new Error(`Cinemeta HTTP ${res.status}`);
  const { meta } = (await res.json()) as { meta?: { trailers?: { source: string }[] } };
  return (meta?.trailers ?? []).map((t) => t.source).filter((id) => /^[\w-]{11}$/.test(id));
}

/** Trailers in YouTube's own search order: the title has to name the movie. */
export function parseYouTubeResults(html: string, title: string): string[] {
  const ids: string[] = [];
  const wanted = normalizeTitle(title);
  const pattern = /"videoRenderer":\{"videoId":"([\w-]{11})"[\s\S]{0,3000}?"title":\{"runs":\[\{"text":"((?:[^"\\]|\\.)*)"/g;
  for (const [, id, name] of html.matchAll(pattern)) {
    if (/trailer|teaser/i.test(name) && normalizeTitle(name).includes(wanted)) ids.push(id);
  }
  return ids;
}

async function youtubeTrailers(title: string, year?: number): Promise<string[]> {
  const query = `${title} ${year ?? ""} official trailer`.replace(/\s+/g, " ");
  const res = await fetch(`https://www.youtube.com/results?hl=en&gl=US&search_query=${encodeURIComponent(query)}`, { headers: BROWSER });
  if (!res.ok) throw new Error(`YouTube HTTP ${res.status}`);
  return parseYouTubeResults(await res.text(), title);
}

/** YouTube's best match that Cinemeta also lists (the studio's own upload); failing that, whichever one answered. */
export async function findTrailer(title: string, year?: number): Promise<string | undefined> {
  const [listed, searched] = await Promise.allSettled([cinemetaTrailers(title, year), youtubeTrailers(title, year)]);
  if (listed.status === "rejected" && searched.status === "rejected") throw listed.reason;
  const known = listed.status === "fulfilled" ? listed.value : [];
  const ranked = searched.status === "fulfilled" ? searched.value : [];
  const id = ranked.find((r) => known.includes(r)) ?? known[0] ?? ranked[0];
  return id && `https://www.youtube.com/watch?v=${id}`;
}

export const needingTrailers = internalQuery({
  args: { retryBefore: v.number(), limit: v.number() },
  handler: async (ctx, { retryBefore, limit }) => {
    const charts = await ctx.db.query("movie_charts").take(5);
    // In theaters first (that tray is nothing but trailers), then streaming, then the rest by popularity.
    const order = [...charts].sort((a, b) => b.chart.localeCompare(a.chart)).flatMap((c) => c.jwIds);
    const place = (jwId: string) => (order.includes(jwId) ? order.indexOf(jwId) : order.length);
    const rows = await ctx.db.query("movies").withIndex("by_lastSeenAt").order("desc").take(600);
    return rows
      .filter((r) => !r.trailerUrl && r.dismissedAt === undefined && (r.trailerCheckedAt ?? 0) < retryBefore)
      .sort((a, b) => place(a.jwId) - place(b.jwId) || (a.popularityRank ?? 999) - (b.popularityRank ?? 999))
      .slice(0, limit)
      .map((r) => ({ id: r._id, title: r.title, year: r.releaseDate ? Number(r.releaseDate.slice(0, 4)) : r.year }));
  },
});

export const setTrailer = internalMutation({
  args: { id: v.id("movies"), trailerUrl: v.optional(v.string()) },
  handler: async (ctx, { id, trailerUrl }) => {
    await ctx.db.patch(id, { trailerCheckedAt: Date.now(), ...(trailerUrl ? { trailerUrl } : {}) });
    return null;
  },
});

async function findTrailers(ctx: ActionCtx): Promise<number> {
  const pending = await ctx.runQuery(internal.movieCharts.needingTrailers, {
    retryBefore: Date.now() - TRAILER_RETRY_DAYS * DAY,
    limit: TRAILER_LOOKUPS_PER_RUN,
  });
  let found = 0;
  let failures = 0;
  for (const movie of pending) {
    try {
      const trailerUrl = await findTrailer(movie.title, movie.year);
      await ctx.runMutation(internal.movieCharts.setTrailer, { id: movie.id, trailerUrl });
      if (trailerUrl) found++;
    } catch (e) {
      console.warn(`Trailer lookup failed for ${movie.title}:`, e instanceof Error ? e.message : e);
      if (++failures >= 3) break; // both sources are refusing us; try again next run
    }
    await new Promise((resolve) => setTimeout(resolve, 300));
  }
  return found;
}

