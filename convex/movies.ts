import {
  internalAction,
  internalMutation,
  internalQuery,
  type QueryCtx,
} from "./_generated/server";
import { internal } from "./_generated/api";
import { v } from "convex/values";
import type { Doc } from "./_generated/dataModel";

/** "The Bear!" and "the bear" match: lowercased, accents and a leading "the " dropped, & → and. */
export function normalizeTitle(title: string): string {
  return title
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/&/g, " and ")
    .replace(/^the\s+/, "")
    .replace(/[^a-z0-9]+/g, "");
}

// Movies tab. New releases hit the Apple TV store as premium VOD (~$19.99 to
// rent, or buy-only at $24.99) and drop to a normal rental ($3.99–$5.99) a few
// months later. Every 6 hours we pull the most popular recent movies from
// JustWatch's public GraphQL API (unofficial, no key) with their Apple TV store
// prices and any streaming offers on Alex's services, and remember what each
// one cost so the tab can say "dropped from $19.99".

/** A rental at or under this is a normal price: worth renting. */
export const FAIR_RENT_MAX = 5.99;
/** A rental at or over this (or buy-only) is premium VOD. */
export const PREMIUM_RENT_MIN = 14.99;

const JUSTWATCH = "https://apis.justwatch.com/graphql";
const APPLE_STORE_PACKAGE = "itu";

/** JustWatch package → SERVICE_META id for the services Alex pays for. */
const SERVICE_PACKAGES: Record<string, string> = {
  nfx: "netflix",
  nfa: "netflix",
  amp: "prime",
  atp: "appletv",
  dnp: "disney",
  hlu: "disney", // Hulu lives inside Disney+
  mxx: "max",
  pct: "peacock",
  pcp: "peacock",
  ppp: "paramount",
  ppe: "paramount",
  stz: "starz",
};

const DAY = 24 * 60 * 60 * 1000;
/** A drop we watched happen stays in "Worth renting" with its badge this long. */
const DROP_WINDOW_DAYS = 60;
/** Already fair when first seen: keep it while the movie is this recent. */
const RECENT_RELEASE_DAYS = 240;
/** "New on your services" covers arrivals this recent. */
const STREAMING_WINDOW_DAYS = 60;
/** Rows JustWatch stopped returning (fell out of the popular list) drop off after this. */
const STALE_DAYS = 3;
/** A top 10 that hasn't refreshed in this long is hidden rather than shown as current. */
const CHART_STALE_DAYS = 7;
const MIN_REFRESH_GAP_MS = 10 * 60 * 1000;

export type PriceState = "fair" | "dropping" | "premium" | "buy_only" | "none";

export function priceState(rentPrice?: number, buyPrice?: number): PriceState {
  if (typeof rentPrice === "number") {
    if (rentPrice <= FAIR_RENT_MAX) return "fair";
    if (rentPrice >= PREMIUM_RENT_MIN) return "premium";
    return "dropping";
  }
  return typeof buyPrice === "number" ? "buy_only" : "none";
}

function isPremium(rentPrice?: number, buyPrice?: number) {
  const state = priceState(rentPrice, buyPrice);
  return state === "premium" || (state === "buy_only" && (buyPrice ?? 0) >= 19.99);
}

/** JustWatch reports Apple's $19.99 as 19.98; show the price people actually see. */
function storePrice(value: number | null | undefined): number | undefined {
  if (typeof value !== "number" || !Number.isFinite(value) || value <= 0) return undefined;
  const cents = Math.round(value * 100);
  return (cents % 100 === 98 ? cents + 1 : cents) / 100;
}

// ---- JustWatch ---------------------------------------------------------------

const TITLES_QUERY = `
query Movies($country: Country!, $first: Int!, $after: String, $filter: TitleFilter, $packages: [String!]!) {
  popularTitles(country: $country, first: $first, after: $after, filter: $filter, sortBy: POPULAR) {
    pageInfo { hasNextPage endCursor }
    edges {
      node {
        id
        content(country: $country, language: "en") {
          title
          originalReleaseYear
          originalReleaseDate
          runtime
          shortDescription
          posterUrl
          backdrops { backdropUrl }
          scoring { imdbScore tomatoMeter }
        }
        offers(country: $country, platform: WEB, filter: { packages: $packages }) {
          monetizationType
          presentationType
          retailPriceValue
          dateCreated
          standardWebURL
          package { shortName }
        }
      }
    }
  }
}`;

type JwOffer = {
  monetizationType: string;
  presentationType: string;
  retailPriceValue: number | null;
  dateCreated: string | null;
  standardWebURL: string | null;
  package: { shortName: string };
};

export type JwNode = {
  id: string;
  content: {
    title: string;
    originalReleaseYear: number | null;
    originalReleaseDate: string | null;
    runtime: number | null;
    shortDescription: string | null;
    posterUrl: string | null;
    backdrops: { backdropUrl: string }[] | null;
    scoring: { imdbScore: number | null; tomatoMeter: number | null } | null;
  };
  offers: JwOffer[];
};

export async function fetchPopular(filter: Record<string, unknown>, pages: number, first = 100): Promise<JwNode[]> {
  const nodes: JwNode[] = [];
  let after: string | null = null;
  for (let page = 0; page < pages; page++) {
    const res = await fetch(JUSTWATCH, {
      method: "POST",
      headers: { "Content-Type": "application/json", Accept: "application/json" },
      body: JSON.stringify({
        query: TITLES_QUERY,
        variables: {
          country: "US",
          first,
          after,
          filter,
          packages: [APPLE_STORE_PACKAGE, ...Object.keys(SERVICE_PACKAGES)],
        },
      }),
    });
    if (!res.ok) throw new Error(`JustWatch HTTP ${res.status}`);
    const json = (await res.json()) as {
      data?: { popularTitles: { pageInfo: { hasNextPage: boolean; endCursor: string }; edges: { node: JwNode }[] } };
      errors?: { message: string }[];
    };
    if (json.errors?.length) throw new Error(`JustWatch: ${json.errors[0].message}`);
    const titles = json.data?.popularTitles;
    if (!titles) break;
    nodes.push(...titles.edges.map((e) => e.node));
    if (!titles.pageInfo.hasNextPage) break;
    after = titles.pageInfo.endCursor;
  }
  return nodes;
}

function imageUrl(path: string | null | undefined, profile: string) {
  if (!path) return undefined;
  return `https://images.justwatch.com${path.replace("{profile}", profile).replace("{format}", "jpg")}`;
}

/** HD price for a monetization type, else the cheapest of any quality. */
function applePrice(offers: JwOffer[], type: "RENT" | "BUY") {
  const matching = offers.filter(
    (o) => o.package.shortName === APPLE_STORE_PACKAGE && o.monetizationType === type && o.retailPriceValue
  );
  const hd = matching.find((o) => o.presentationType === "HD");
  const value = hd?.retailPriceValue ?? Math.min(...matching.map((o) => o.retailPriceValue ?? Infinity));
  return storePrice(Number.isFinite(value) ? value : undefined);
}

/** The earliest arrival on one of Alex's services (JustWatch dates some offers 2000-07-14; ignore those). */
function streamingOffer(offers: JwOffer[]) {
  let best: { service: string; url?: string; since?: string } | undefined;
  for (const offer of offers) {
    const service = SERVICE_PACKAGES[offer.package.shortName];
    if (!service || offer.monetizationType !== "FLATRATE") continue;
    const since = offer.dateCreated && offer.dateCreated >= "2005-01-01" ? offer.dateCreated : undefined;
    if (!best || (since && (!best.since || since < best.since))) {
      best = { service, url: offer.standardWebURL ?? undefined, since };
    }
  }
  return best;
}

const incomingMovie = v.object({
  jwId: v.string(),
  title: v.string(),
  year: v.optional(v.number()),
  releaseDate: v.optional(v.string()),
  runtime: v.optional(v.number()),
  synopsis: v.optional(v.string()),
  posterUrl: v.optional(v.string()),
  backdropUrl: v.optional(v.string()),
  imdbScore: v.optional(v.number()),
  rottenTomatoesScore: v.optional(v.number()),
  appleUrl: v.optional(v.string()),
  rentPrice: v.optional(v.number()),
  buyPrice: v.optional(v.number()),
  streamingService: v.optional(v.string()),
  streamingUrl: v.optional(v.string()),
  streamingSince: v.optional(v.string()),
  // Left out by the top-10 lookups, which must not move a movie's place in the other trays.
  popularityRank: v.optional(v.number()),
});

export type IncomingMovie = typeof incomingMovie.type;

export function toIncoming(node: JwNode, rank?: number): IncomingMovie {
  const c = node.content;
  const appleOffer = node.offers.find((o) => o.package.shortName === APPLE_STORE_PACKAGE && o.standardWebURL);
  const streaming = streamingOffer(node.offers);
  const opt = <T>(value: T | null | undefined) => (value === null || value === undefined ? undefined : value);
  return {
    jwId: node.id,
    title: c.title,
    year: opt(c.originalReleaseYear),
    releaseDate: opt(c.originalReleaseDate),
    runtime: opt(c.runtime),
    synopsis: opt(c.shortDescription),
    posterUrl: imageUrl(c.posterUrl, "s718"),
    backdropUrl: imageUrl(c.backdrops?.[0]?.backdropUrl, "s1440"),
    imdbScore: opt(c.scoring?.imdbScore),
    rottenTomatoesScore: opt(c.scoring?.tomatoMeter),
    appleUrl: opt(appleOffer?.standardWebURL),
    rentPrice: applePrice(node.offers, "RENT"),
    buyPrice: applePrice(node.offers, "BUY"),
    streamingService: streaming?.service,
    streamingUrl: streaming?.url,
    streamingSince: streaming?.since,
    ...(rank === undefined ? {} : { popularityRank: rank }),
  };
}

/** Pull popular recent movies (Apple TV store + Alex's services) and record prices. */
export const refreshMovies = internalAction({
  args: {},
  handler: async (ctx) => {
    const checkedAt = Date.now();
    try {
      const minYear = new Date().getUTCFullYear() - 1;
      const [store, streaming] = await Promise.all([
        fetchPopular(
          {
            objectTypes: ["MOVIE"],
            releaseYear: { min: minYear },
            packages: [APPLE_STORE_PACKAGE],
            monetizationTypes: ["RENT", "BUY"],
          },
          2
        ),
        fetchPopular(
          {
            objectTypes: ["MOVIE"],
            releaseYear: { min: minYear },
            packages: Object.keys(SERVICE_PACKAGES),
            monetizationTypes: ["FLATRATE"],
          },
          1
        ),
      ]);
      const byId = new Map<string, IncomingMovie>();
      store.forEach((node, i) => byId.set(node.id, toIncoming(node, i + 1)));
      streaming.forEach((node, i) => {
        if (!byId.has(node.id)) byId.set(node.id, toIncoming(node, 200 + i + 1));
      });
      const movies = [...byId.values()];
      await ctx.runMutation(internal.movies.upsertMovies, { movies, checkedAt });
      await ctx.runMutation(internal.movies.recordSync, { checkedAt, status: "success", count: movies.length });
      return { count: movies.length };
    } catch (e) {
      const error = e instanceof Error ? e.message : String(e);
      console.error("Movie refresh failed:", error);
      await ctx.runMutation(internal.movies.recordSync, { checkedAt, status: "error", error });
      return { count: 0, error };
    }
  },
});

export const upsertMovies = internalMutation({
  args: { movies: v.array(incomingMovie), checkedAt: v.number() },
  handler: async (ctx, { movies, checkedAt: now }) => {
    for (const m of movies) {
      const existing = await ctx.db
        .query("movies")
        .withIndex("by_jwId", (q) => q.eq("jwId", m.jwId))
        .unique();
      const premiumNow = isPremium(m.rentPrice, m.buyPrice);
      const fairNow = priceState(m.rentPrice, m.buyPrice) === "fair";
      const premiumPrice = premiumNow
        ? Math.max(existing?.premiumPrice ?? 0, m.rentPrice ?? m.buyPrice ?? 0)
        : existing?.premiumPrice;
      const premiumSeenAt = premiumNow ? now : existing?.premiumSeenAt;

      let fairSince = existing?.fairSince;
      let fairDropObserved = existing?.fairDropObserved;
      if (fairNow && fairSince === undefined) {
        fairSince = now;
        // We watched it come down only if we knew it at a higher price first.
        fairDropObserved = existing !== undefined && existing !== null && priceState(existing.rentPrice, existing.buyPrice) !== "fair";
      } else if (!fairNow && fairSince !== undefined) {
        fairSince = undefined;
        fairDropObserved = undefined;
      }

      const rentChanged = existing && existing.rentPrice !== m.rentPrice;
      const fields = {
        ...m,
        normalizedTitle: normalizeTitle(m.title),
        premiumPrice,
        premiumSeenAt,
        fairSince,
        fairDropObserved,
        previousRentPrice: rentChanged ? existing.rentPrice : existing?.previousRentPrice,
        priceChangedAt: rentChanged ? now : existing?.priceChangedAt,
        lastSeenAt: now,
      };
      if (existing) {
        await ctx.db.patch(existing._id, fields);
      } else {
        await ctx.db.insert("movies", { ...fields, firstSeenAt: now });
      }
    }
    return null;
  },
});

export const recordSync = internalMutation({
  args: {
    checkedAt: v.number(),
    status: v.union(v.literal("success"), v.literal("error")),
    error: v.optional(v.string()),
    count: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    const existing = await ctx.db.query("movie_sync").first();
    if (existing) await ctx.db.replace(existing._id, args);
    else await ctx.db.insert("movie_sync", args);
    return null;
  },
});

export const lastSync = internalQuery({
  args: {},
  handler: async (ctx) => await ctx.db.query("movie_sync").first(),
});

/** POST /movies/refresh: run now unless a refresh happened in the last 10 minutes. */
export const refreshIfIdle = internalAction({
  args: {},
  handler: async (ctx): Promise<{ ran: boolean; count?: number; error?: string }> => {
    const sync: Doc<"movie_sync"> | null = await ctx.runQuery(internal.movies.lastSync, {});
    if (sync && Date.now() - sync.checkedAt < MIN_REFRESH_GAP_MS && sync.status === "success") {
      return { ran: false };
    }
    const result: { count: number; error?: string } = await ctx.runAction(internal.movies.refreshMovies, {});
    return { ran: true, ...result };
  },
});

// ---- Reading -----------------------------------------------------------------

function movieEntry(row: Doc<"movies">) {
  const state = priceState(row.rentPrice, row.buyPrice);
  return {
    _id: row._id,
    jwId: row.jwId,
    title: row.title,
    year: row.year,
    releaseDate: row.releaseDate,
    runtime: row.runtime,
    synopsis: row.synopsis,
    posterUrl: row.posterUrl,
    backdropUrl: row.backdropUrl,
    imdbScore: row.imdbScore,
    rottenTomatoesScore: row.rottenTomatoesScore,
    appleUrl: row.appleUrl,
    rentPrice: row.rentPrice,
    buyPrice: row.buyPrice,
    priceState: state,
    // "Dropped from $19.99" — only when we saw the higher price ourselves.
    droppedFrom: state === "fair" && row.fairDropObserved ? (row.premiumPrice ?? row.previousRentPrice) : undefined,
    fairSince: row.fairSince,
    streamingService: row.streamingService,
    streamingUrl: row.streamingUrl,
    streamingSince: row.streamingSince,
    trailerUrl: row.trailerUrl,
  };
}

export type MovieEntry = ReturnType<typeof movieEntry>;

function daysAgo(now: number, days: number) {
  return now - days * DAY;
}

function isoDay(ms: number) {
  return new Date(ms).toISOString().slice(0, 10);
}

/**
 * The Movies tab, already sorted into sections (every app shares it):
 * - worthRenting: a normal rental now (≤ $5.99) and not on Alex's services.
 *   Drops we watched happen come first, newest drop first.
 * - streaming: arrived on one of Alex's services in the last 60 days.
 * - premium: still $6.99+ to rent or buy-only, most popular first.
 * - topStreaming / topTheaters: Rotten Tomatoes' top 10s (convex/movieCharts.ts), in rank order.
 */
export const listForApi = internalQuery({ args: {}, handler: async (ctx) => await listImpl(ctx) });

async function listImpl(ctx: QueryCtx) {
  const sync = await ctx.db.query("movie_sync").first();
  const now = Date.now();
  // Measure staleness from the last refresh, so a broken refresh doesn't empty the tab.
  const freshFrom = (sync?.checkedAt ?? now) - STALE_DAYS * DAY;
  const rows = (
    await ctx.db
      .query("movies")
      .withIndex("by_lastSeenAt", (q) => q.gte("lastSeenAt", freshFrom))
      .order("desc")
      .take(600)
  ).filter((row) => row.dismissedAt === undefined);
  rows.sort((a, b) => (a.popularityRank ?? 999) - (b.popularityRank ?? 999));

  const dropCutoff = daysAgo(now, DROP_WINDOW_DAYS);
  const releaseCutoff = isoDay(daysAgo(now, RECENT_RELEASE_DAYS));
  const streamingCutoff = isoDay(daysAgo(now, STREAMING_WINDOW_DAYS));

  const streaming = rows
    .filter((r) => r.streamingService && r.streamingSince && r.streamingSince >= streamingCutoff)
    .sort((a, b) => (b.streamingSince ?? "").localeCompare(a.streamingSince ?? ""))
    .slice(0, 30);

  const topTen = async (name: "streaming" | "theaters") => {
    const chart = await ctx.db
      .query("movie_charts")
      .withIndex("by_chart", (q) => q.eq("chart", name))
      .unique();
    if (!chart || chart.checkedAt < daysAgo(now, CHART_STALE_DAYS)) return [];
    const found = await Promise.all(
      chart.jwIds.map((jwId) =>
        ctx.db
          .query("movies")
          .withIndex("by_jwId", (q) => q.eq("jwId", jwId))
          .unique()
      )
    );
    return found.filter((r) => r !== null && r.dismissedAt === undefined).slice(0, 10) as Doc<"movies">[];
  };
  const [topStreaming, topTheaters] = [await topTen("streaming"), await topTen("theaters")];

  const notStreaming = rows.filter((r) => !r.streamingService);

  const worthRenting = notStreaming
    .filter((r) => {
      if (priceState(r.rentPrice, r.buyPrice) !== "fair" || r.fairSince === undefined) return false;
      if (r.fairDropObserved) return r.fairSince >= dropCutoff;
      return (r.releaseDate ?? "") >= releaseCutoff;
    })
    .sort((a, b) => {
      const aDrop = a.fairDropObserved ? (a.fairSince ?? 0) : 0;
      const bDrop = b.fairDropObserved ? (b.fairSince ?? 0) : 0;
      return bDrop - aDrop || (a.popularityRank ?? 999) - (b.popularityRank ?? 999);
    })
    .slice(0, 40);

  const premium = notStreaming
    .filter((r) => {
      const state = priceState(r.rentPrice, r.buyPrice);
      return state === "premium" || state === "dropping" || state === "buy_only";
    })
    .slice(0, 30);

  return {
    checkedAt: sync?.checkedAt ?? null,
    syncStatus: sync?.status ?? null,
    syncError: sync?.error ?? null,
    fairRentMax: FAIR_RENT_MAX,
    worthRenting: worthRenting.map(movieEntry),
    streaming: streaming.map(movieEntry),
    premium: premium.map(movieEntry),
    topStreaming: topStreaming.map(movieEntry),
    topTheaters: topTheaters.map(movieEntry),
  };
}

async function setDismissedImpl(
  ctx: { db: import("./_generated/server").MutationCtx["db"] },
  jwId: string,
  dismissed: boolean
) {
  const row = await ctx.db
    .query("movies")
    .withIndex("by_jwId", (q) => q.eq("jwId", jwId))
    .unique();
  if (!row) throw new Error("Unknown movie");
  await ctx.db.patch(row._id, { dismissedAt: dismissed ? Date.now() : undefined });
  return null;
}

/** "Not for me": hide a movie from the tab, through POST /movies/dismiss. */
export const setDismissedFromApp = internalMutation({
  args: { jwId: v.string(), dismissed: v.boolean() },
  handler: async (ctx, { jwId, dismissed }) => await setDismissedImpl(ctx, jwId, dismissed),
});
