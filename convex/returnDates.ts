import { internalAction, internalMutation, internalQuery } from "./_generated/server";
import { internal } from "./_generated/api";
import { v } from "convex/values";

// Fills `nextEpisodeAirDate` / `nextEpisodeCode` on Waiting for Next Season
// shows from TVMaze (free, no key). Only empty or already-past dates are
// filled, so a return date typed in by hand is never overwritten.

const TVMAZE = "https://api.tvmaze.com";
// TVMaze allows ~20 calls per 10s; each show costs up to two.
const MAX_SHOWS_PER_RUN = 40;
const PAUSE_MS = 1100;

function todayUTC() {
  return new Date().toISOString().slice(0, 10);
}

function needsReturnDate(show: { status?: string; nextEpisodeAirDate?: string }, today: string) {
  if (show.status !== "waiting_for_next_season") return false;
  return !show.nextEpisodeAirDate || show.nextEpisodeAirDate < today;
}

function normalize(title: string) {
  return title
    .toLowerCase()
    .replace(/&/g, "and")
    .replace(/\s*\((19|20)\d{2}\)\s*$/, "")
    .replace(/[^a-z0-9]/g, "");
}

type TvMazeShow = {
  id: number;
  name: string;
  status: string;
  _embedded?: {
    nextepisode?: { season: number; number: number | null; airdate: string };
    seasons?: { number: number; premiereDate: string | null }[];
  };
};

async function getJSON<T>(url: string): Promise<T | null> {
  const res = await fetch(url, { headers: { Accept: "application/json" } });
  if (!res.ok) return null;
  return (await res.json()) as T;
}

/** The earliest announced, not-yet-aired episode or season premiere, if any. */
async function lookupReturnDate(title: string, today: string) {
  const results = await getJSON<{ show: TvMazeShow }[]>(
    `${TVMAZE}/search/shows?q=${encodeURIComponent(title)}`
  );
  const wanted = normalize(title);
  const matches = (results ?? []).map((r) => r.show).filter((s) => normalize(s.name) === wanted);
  // Same-name remakes: prefer the one still in production.
  const match = matches.find((s) => s.status !== "Ended") ?? matches[0];
  if (!match || match.status === "Ended") return null;

  const show = await getJSON<TvMazeShow>(
    `${TVMAZE}/shows/${match.id}?embed[]=nextepisode&embed[]=seasons`
  );
  if (!show) return null;

  const candidates: { airDate: string; code: string }[] = [];
  const next = show._embedded?.nextepisode;
  if (next?.airdate && next.airdate >= today) {
    candidates.push({
      airDate: next.airdate,
      code: next.number ? `S${next.season} E${next.number}` : `S${next.season}`,
    });
  }
  for (const season of show._embedded?.seasons ?? []) {
    if (season.premiereDate && season.premiereDate >= today) {
      candidates.push({ airDate: season.premiereDate, code: `S${season.number} E1` });
    }
  }
  candidates.sort((a, b) => a.airDate.localeCompare(b.airDate));
  return candidates[0] ?? null;
}

export const listNeedingReturnDate = internalQuery({
  args: { showId: v.optional(v.id("shows")) },
  handler: async (ctx, { showId }) => {
    const today = todayUTC();
    const shows = showId
      ? [await ctx.db.get(showId)].filter((s) => s !== null)
      : await ctx.db
          .query("shows")
          .withIndex("by_status", (q) => q.eq("status", "waiting_for_next_season"))
          .collect();
    return shows
      .filter((s) => needsReturnDate(s, today))
      .map((s) => ({ _id: s._id, title: s.title }));
  },
});

export const applyReturnDate = internalMutation({
  args: { showId: v.id("shows"), airDate: v.string(), code: v.string() },
  handler: async (ctx, { showId, airDate, code }) => {
    const show = await ctx.db.get(showId);
    // Re-check: the show may have moved on, or been given a date by hand, since the lookup started.
    if (!show || !needsReturnDate(show, todayUTC())) return;
    await ctx.db.patch(showId, { nextEpisodeAirDate: airDate, nextEpisodeCode: code });
  },
});

export const refreshReturnDates = internalAction({
  args: { showId: v.optional(v.id("shows")) },
  handler: async (ctx, { showId }) => {
    const today = todayUTC();
    const shows = await ctx.runQuery(internal.returnDates.listNeedingReturnDate, { showId });
    let filled = 0;
    for (const [i, show] of shows.slice(0, MAX_SHOWS_PER_RUN).entries()) {
      if (i > 0) await new Promise((r) => setTimeout(r, PAUSE_MS));
      try {
        const found = await lookupReturnDate(show.title, today);
        if (!found) continue;
        await ctx.runMutation(internal.returnDates.applyReturnDate, { showId: show._id, ...found });
        filled++;
      } catch (err) {
        console.warn(`Return date lookup failed for ${show.title}:`, err);
      }
    }
    console.log(`Return dates: checked ${Math.min(shows.length, MAX_SHOWS_PER_RUN)}, filled ${filled}`);
    return null;
  },
});
