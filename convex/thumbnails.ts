import { internalAction, internalMutation, internalQuery, type ActionCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { v } from "convex/values";
import type { Doc, Id } from "./_generated/dataModel";
import { fetchImageSize, findWideArt, isWide } from "./artwork";

// Keeps show thumbnails wide enough for the 16:9 tiles every app draws.
// Portrait posters and thin banners get swapped for a TVMaze background.
//
// Runs for one show right after it is added or its thumbnail changes
// (scheduled from shows.ts), and as a daily sweep over the whole table that
// picks up anything unchecked and retries art that had no wide option a week ago.

const PAGE_SIZE = 80;
// TVMaze allows ~20 calls per 10s; a lookup costs two.
const TVMAZE_PAUSE_MS = 1100;
const RETRY_AFTER_MS = 7 * 24 * 60 * 60 * 1000;

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

function needsCheck(show: Doc<"shows">, now: number) {
  const check = show.thumbnailCheck;
  if (!check || check.url !== show.thumbnailUrl) return true;
  return !check.wide && now - check.at > RETRY_AFTER_MS;
}

export const getShow = internalQuery({
  args: { showId: v.id("shows") },
  handler: async (ctx, { showId }) => await ctx.db.get(showId),
});

export const pageOfShows = internalQuery({
  args: { cursor: v.union(v.string(), v.null()) },
  handler: async (ctx, { cursor }) => {
    const page = await ctx.db.query("shows").paginate({ numItems: PAGE_SIZE, cursor });
    const now = Date.now();
    return {
      shows: page.page
        .filter((s) => needsCheck(s, now))
        .map((s) => ({ _id: s._id, title: s.title, thumbnailUrl: s.thumbnailUrl })),
      isDone: page.isDone,
      continueCursor: page.continueCursor,
    };
  },
});

/** Records a check, and swaps the art only if nobody changed it meanwhile. */
export const recordCheck = internalMutation({
  args: {
    showId: v.id("shows"),
    checkedUrl: v.string(),
    wide: v.boolean(),
    replacement: v.optional(v.string()),
  },
  handler: async (ctx, { showId, checkedUrl, wide, replacement }) => {
    const show = await ctx.db.get(showId);
    if (!show || show.thumbnailUrl !== checkedUrl) return;
    const at = Date.now();
    if (replacement) {
      await ctx.db.patch(showId, {
        thumbnailUrl: replacement,
        thumbnailCheck: { url: replacement, wide: true, at },
      });
    } else {
      await ctx.db.patch(showId, { thumbnailCheck: { url: checkedUrl, wide, at } });
    }
  },
});

type ShowRef = { _id: Id<"shows">; title: string; thumbnailUrl: string };

/** Returns true when TVMaze was called (so the caller can pace itself). */
async function checkOne(ctx: ActionCtx, show: ShowRef): Promise<boolean> {
  const current = show.thumbnailUrl ?? "";
  if (current && isWide(await fetchImageSize(current))) {
    await ctx.runMutation(internal.thumbnails.recordCheck, { showId: show._id, checkedUrl: current, wide: true });
    return false;
  }
  const art = await findWideArt(show.title, current);
  const replacement = art && isWide(await fetchImageSize(art)) ? art : undefined;
  await ctx.runMutation(internal.thumbnails.recordCheck, {
    showId: show._id,
    checkedUrl: current,
    wide: false,
    replacement,
  });
  return true;
}

/** Checks one show (after an add or a new thumbnail). */
export const checkShow = internalAction({
  args: { showId: v.id("shows") },
  handler: async (ctx, { showId }) => {
    const show = await ctx.runQuery(internal.thumbnails.getShow, { showId });
    if (!show || !needsCheck(show, Date.now())) return null;
    await checkOne(ctx, show);
    return null;
  },
});

/** Daily sweep over every show, a page at a time; each page schedules the next. */
export const sweep = internalAction({
  args: { cursor: v.optional(v.union(v.string(), v.null())) },
  handler: async (ctx, { cursor }) => {
    const page: { shows: ShowRef[]; isDone: boolean; continueCursor: string } = await ctx.runQuery(
      internal.thumbnails.pageOfShows,
      { cursor: cursor ?? null }
    );
    for (const show of page.shows) {
      if (await checkOne(ctx, show)) await sleep(TVMAZE_PAUSE_MS);
    }
    if (!page.isDone) {
      await ctx.scheduler.runAfter(0, internal.thumbnails.sweep, { cursor: page.continueCursor });
    }
    return null;
  },
});
