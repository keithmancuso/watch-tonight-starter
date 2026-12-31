// Weather tab (2026-12-31): one narrated video a day about what to expect in Berkeley (made by the
// weather-video skill). Same shape as news.ts; files live in Convex storage and older days are pruned.
import { v } from "convex/values";
import { internalMutation, internalQuery } from "./_generated/server";
import type { Doc } from "./_generated/dataModel";
import type { QueryCtx, MutationCtx } from "./_generated/server";

// How many days of videos to keep in storage.
const KEEP_DAYS = 14;

const sourceV = v.object({ name: v.string(), url: v.optional(v.string()) });

async function withUrls(ctx: QueryCtx, row: Doc<"weather_videos">) {
  const [videoUrl, posterUrl, captionsUrl] = await Promise.all([
    ctx.storage.getUrl(row.videoId),
    row.posterId ? ctx.storage.getUrl(row.posterId) : null,
    row.captionsId ? ctx.storage.getUrl(row.captionsId) : null,
  ]);
  return {
    date: row.date,
    title: row.title,
    kicker: row.kicker ?? null,
    summary: row.summary,
    durationSec: row.durationSec,
    sources: row.sources,
    hi: row.hi ?? null,
    lo: row.lo ?? null,
    videoUrl,
    posterUrl,
    captionsUrl,
  };
}

/** Newest first: the latest video plus recent days for the archive row. */
export const recent = internalQuery({
  args: { limit: v.optional(v.number()) },
  handler: async (ctx, { limit }) => {
    const rows = await ctx.db
      .query("weather_videos")
      .withIndex("by_date")
      .order("desc")
      .take(Math.min(Math.max(limit ?? 14, 1), 30));
    return Promise.all(rows.map((r) => withUrls(ctx, r)));
  },
});

export const captionsId = internalQuery({
  args: { date: v.string() },
  handler: async (ctx, { date }) => {
    const row = await ctx.db
      .query("weather_videos")
      .withIndex("by_date", (q) => q.eq("date", date))
      .unique();
    return row?.captionsId ?? null;
  },
});

export const generateUploadUrl = internalMutation({
  args: {},
  handler: async (ctx) => ctx.storage.generateUploadUrl(),
});

/** Saves (or replaces) the video for a day, then prunes old days. */
export const saveVideo = internalMutation({
  args: {
    date: v.string(),
    title: v.string(),
    kicker: v.optional(v.string()),
    summary: v.string(),
    durationSec: v.number(),
    videoId: v.id("_storage"),
    posterId: v.optional(v.id("_storage")),
    captionsId: v.optional(v.id("_storage")),
    sources: v.array(sourceV),
    hi: v.optional(v.number()),
    lo: v.optional(v.number()),
  },
  handler: async (ctx, args) => {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(args.date)) throw new Error("date must be YYYY-MM-DD");
    const existing = await ctx.db
      .query("weather_videos")
      .withIndex("by_date", (q) => q.eq("date", args.date))
      .unique();
    if (existing) {
      for (const id of [existing.videoId, existing.posterId, existing.captionsId]) {
        if (id && id !== args.videoId && id !== args.posterId && id !== args.captionsId) await ctx.storage.delete(id);
      }
      await ctx.db.replace(existing._id, { ...args, createdAt: Date.now() });
    } else {
      await ctx.db.insert("weather_videos", { ...args, createdAt: Date.now() });
    }
    await pruneOld(ctx);
    return args.date;
  },
});

async function pruneOld(ctx: MutationCtx) {
  const cutoff = new Date(Date.now() - KEEP_DAYS * 86400_000).toISOString().slice(0, 10);
  const old = await ctx.db
    .query("weather_videos")
    .withIndex("by_date", (q) => q.lt("date", cutoff))
    .take(10);
  for (const row of old) {
    for (const id of [row.videoId, row.posterId, row.captionsId]) if (id) await ctx.storage.delete(id);
    await ctx.db.delete(row._id);
  }
}

/** Removes one day's video (used to pull a bad render). */
export const deleteVideo = internalMutation({
  args: { date: v.string() },
  handler: async (ctx, { date }) => {
    const row = await ctx.db
      .query("weather_videos")
      .withIndex("by_date", (q) => q.eq("date", date))
      .unique();
    if (!row) return false;
    for (const id of [row.videoId, row.posterId, row.captionsId]) if (id) await ctx.storage.delete(id);
    await ctx.db.delete(row._id);
    return true;
  },
});
