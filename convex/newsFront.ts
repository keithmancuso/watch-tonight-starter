// News front page (2026-12-31): the day's top stories after the Top Story, shown under the News video on the
// Frame TV like a newspaper front page. Made by the same daily news-video run; graphics live in Convex storage.
import { v } from "convex/values";
import { internalMutation, internalQuery } from "./_generated/server";
import type { MutationCtx } from "./_generated/server";

const KEEP_DAYS = 7;
const MAX_STORIES = 12;

const storyV = v.object({
  headline: v.string(),
  gist: v.optional(v.string()),
  section: v.string(),
  color: v.optional(v.string()),
  imageId: v.id("_storage"),
  source: v.optional(v.object({ name: v.string(), url: v.optional(v.string()) })),
});

/** The newest front page, with image URLs. */
export const latest = internalQuery({
  args: {},
  handler: async (ctx) => {
    const row = await ctx.db.query("news_front").withIndex("by_date").order("desc").first();
    if (!row) return null;
    const stories = await Promise.all(
      row.stories.map(async (s) => ({
        headline: s.headline,
        gist: s.gist ?? null,
        section: s.section,
        color: s.color ?? null,
        source: s.source ?? null,
        imageUrl: await ctx.storage.getUrl(s.imageId),
      })),
    );
    return { date: row.date, stories };
  },
});

/** Saves (or replaces) a day's front page, then prunes old days. */
export const save = internalMutation({
  args: { date: v.string(), stories: v.array(storyV) },
  handler: async (ctx, { date, stories }) => {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) throw new Error("date must be YYYY-MM-DD");
    if (!stories.length || stories.length > MAX_STORIES) throw new Error(`need 1 to ${MAX_STORIES} stories`);
    const keep = new Set(stories.map((s) => s.imageId));
    const existing = await ctx.db
      .query("news_front")
      .withIndex("by_date", (q) => q.eq("date", date))
      .unique();
    if (existing) {
      for (const s of existing.stories) if (!keep.has(s.imageId)) await ctx.storage.delete(s.imageId);
      await ctx.db.replace(existing._id, { date, stories, createdAt: Date.now() });
    } else {
      await ctx.db.insert("news_front", { date, stories, createdAt: Date.now() });
    }
    await pruneOld(ctx);
    return date;
  },
});

async function pruneOld(ctx: MutationCtx) {
  const cutoff = new Date(Date.now() - KEEP_DAYS * 86400_000).toISOString().slice(0, 10);
  const old = await ctx.db
    .query("news_front")
    .withIndex("by_date", (q) => q.lt("date", cutoff))
    .take(10);
  for (const row of old) {
    for (const s of row.stories) await ctx.storage.delete(s.imageId);
    await ctx.db.delete(row._id);
  }
}
