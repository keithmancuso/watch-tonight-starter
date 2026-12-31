import { internalMutation, internalQuery, type MutationCtx, type QueryCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { ConvexError, v, type ObjectType } from "convex/values";
import { logProgress } from "./watchLog";

// All of these are called through the HTTP API (convex/http.ts), which checks the key.

async function listAllImpl(ctx: QueryCtx) {
  // No .take() cap: the table has outgrown 500 rows and the cap silently
  // dropped the newest shows from every list fetch (e.g. Crystal Lake).
  return await ctx.db.query("shows").collect();
}

export const listAllForApi = internalQuery({ args: {}, handler: listAllImpl });

export const listByServiceForApi = internalQuery({
  args: { service: v.string() },
  handler: async (ctx, { service }) => {
    return await ctx.db
      .query("shows")
      .withIndex("by_service", (q) => q.eq("service", service))
      .take(500);
  },
});

export const listServiceMetaForApi = internalQuery({
  args: {},
  handler: async (ctx) => await ctx.db.query("service_meta").take(20),
});

const watcherValidator = v.union(
  v.literal("together"),
  v.literal("alex"),
  v.literal("riley")
);

const statusValidator = v.union(
  v.literal("watching"),
  v.literal("up_next"),
  v.literal("completed"),
  v.literal("waiting_for_next_season"),
  v.literal("waiting_for_next_episode"),
  v.literal("abandoned"),
  v.literal("not_interested"),
  v.literal("recommended")
);

function effectiveStatus(show: { status?: "watching" | "up_next" | "completed" | "waiting_for_next_season" | "waiting_for_next_episode" | "abandoned" | "not_interested" | "recommended" }) {
  return show.status ?? "watching";
}

function isStarEligible(status: ReturnType<typeof effectiveStatus>) {
  return status === "watching" || status === "up_next" || status === "waiting_for_next_episode";
}

function shouldStoreThumbnail(
  current: string | undefined,
  next: string | undefined,
  replaceThumbnail?: boolean
) {
  return (
    next !== undefined &&
    next.trim() !== "" &&
    (replaceThumbnail === true || !current || current.trim() === "")
  );
}

// Keyed the same way as `patchShowsForApi`.
export const removeShowForApi = internalMutation({
  args: { title: v.string(), service: v.string() },
  handler: async (ctx, { title, service }) => {
    const show = await ctx.db
      .query("shows")
      .withIndex("by_title_and_service", (q) => q.eq("title", title).eq("service", service))
      .unique();
    if (!show) {
      throw new ConvexError(`Show not found: ${title} (${service})`);
    }
    await ctx.db.delete(show._id);
    return null;
  },
});

/** Critic scores are 0–100 integers; `null` clears a score (e.g. a show with no Tomatometer yet). */
function clampScore(score: number): number {
  return Math.max(0, Math.min(100, Math.round(score)));
}

function applyRatings(
  update: Record<string, unknown>,
  args: { rottenTomatoesScore?: number | null; metacriticScore?: number | null; ratingsCheckedAt?: number }
) {
  if (args.rottenTomatoesScore !== undefined) {
    update.rottenTomatoesScore = args.rottenTomatoesScore === null ? undefined : clampScore(args.rottenTomatoesScore);
  }
  if (args.metacriticScore !== undefined) {
    update.metacriticScore = args.metacriticScore === null ? undefined : clampScore(args.metacriticScore);
  }
  if (args.ratingsCheckedAt !== undefined) update.ratingsCheckedAt = args.ratingsCheckedAt;
}

const addShowArgs = {
  title: v.string(),
  service: v.string(),
  thumbnailUrl: v.optional(v.string()),
  progress: v.optional(v.string()),
  hasNewEpisodes: v.optional(v.boolean()),
  status: v.optional(statusValidator),
  trailerUrl: v.optional(v.string()),
  appUrl: v.optional(v.string()),
  watcher: v.optional(watcherValidator),
  isStarred: v.optional(v.boolean()),
  nextEpisodeAirDate: v.optional(v.string()),
  nextEpisodeCode: v.optional(v.string()),
  rottenTomatoesScore: v.optional(v.union(v.number(), v.null())),
  metacriticScore: v.optional(v.union(v.number(), v.null())),
  ratingsCheckedAt: v.optional(v.number()),
  replaceThumbnail: v.optional(v.boolean()),
};

async function addShowImpl(ctx: MutationCtx, args: ObjectType<typeof addShowArgs>) {
  // Check if the show already exists on this service
  const existing = await ctx.db
    .query("shows")
    .withIndex("by_title_and_service", (q) =>
      q.eq("title", args.title).eq("service", args.service)
    )
    .unique();

  if (existing) {
    // Update fields. Always store status explicitly (including "watching")
    // so manually added shows survive scrape cleanup, which deletes
    // shows with undefined status that aren't in the scrape results.
    const patch: Record<string, unknown> = {};
    if (args.status !== undefined && args.status !== existing.status) {
      patch.status = args.status;
      patch.statusChangedAt = Date.now();
      if (!isStarEligible(args.status)) {
        patch.isStarred = undefined;
        patch.starredAt = undefined;
      }
    }
    if (shouldStoreThumbnail(existing.thumbnailUrl, args.thumbnailUrl, args.replaceThumbnail)) {
      patch.thumbnailUrl = args.thumbnailUrl;
      await ctx.scheduler.runAfter(0, internal.thumbnails.checkShow, { showId: existing._id });
    }
    if (args.progress !== undefined && args.progress !== existing.progress) {
      patch.progress = args.progress;
      patch.lastProgressAt = Date.now();
    }
    if (patch.progress !== undefined) {
      await logProgress(ctx, { ...existing, watcher: args.watcher ?? existing.watcher }, existing.progress, args.progress);
    }
    if (args.hasNewEpisodes !== undefined) patch.hasNewEpisodes = args.hasNewEpisodes;
    if (args.trailerUrl !== undefined) patch.trailerUrl = args.trailerUrl;
    if (args.appUrl !== undefined) patch.appUrl = args.appUrl;
    if (args.nextEpisodeAirDate !== undefined) {
      patch.nextEpisodeAirDate = args.nextEpisodeAirDate === "" ? undefined : args.nextEpisodeAirDate;
    }
    if (args.nextEpisodeCode !== undefined) {
      patch.nextEpisodeCode = args.nextEpisodeCode === "" ? undefined : args.nextEpisodeCode;
    }
    applyRatings(patch, args);
    if (args.watcher !== undefined) {
      patch.watcher = args.watcher === "together" ? undefined : args.watcher;
    }
    if (args.isStarred !== undefined) {
      if (args.isStarred) {
        const nextStatus = args.status ?? effectiveStatus(existing);
        if (!isStarEligible(nextStatus)) {
          throw new ConvexError("Only Watching, Up Next, or Waiting for Next Episode shows can be starred.");
        }
        patch.isStarred = true;
        patch.starredAt = Date.now();
      } else {
        patch.isStarred = undefined;
        patch.starredAt = undefined;
      }
    }
    if (Object.keys(patch).length > 0) {
      await ctx.db.patch(existing._id, patch);
    }
    return existing._id;
  }

  // Insert new show. Always store an explicit status (default "watching")
  // so it survives scrape cleanup, which only deletes shows with undefined status.
  const status = args.status ?? "watching";
  const now = Date.now();
  if (args.isStarred) {
    if (!isStarEligible(status)) {
      throw new ConvexError("Only Watching, Up Next, or Waiting for Next Episode shows can be starred.");
    }
  }
  const showId = await ctx.db.insert("shows", {
    title: args.title,
    service: args.service,
    thumbnailUrl: args.thumbnailUrl ?? "",
    progress: args.progress ?? "Not started",
    hasNewEpisodes: args.hasNewEpisodes ?? false,
    status,
    statusChangedAt: now,
    lastProgressAt: now,
    ...(args.trailerUrl ? { trailerUrl: args.trailerUrl } : {}),
    ...(args.appUrl ? { appUrl: args.appUrl } : {}),
    ...(args.watcher && args.watcher !== "together" ? { watcher: args.watcher } : {}),
    ...(args.isStarred ? { isStarred: true, starredAt: now } : {}),
    ...(args.nextEpisodeAirDate ? { nextEpisodeAirDate: args.nextEpisodeAirDate } : {}),
    ...(args.nextEpisodeCode ? { nextEpisodeCode: args.nextEpisodeCode } : {}),
    ...(typeof args.rottenTomatoesScore === "number" ? { rottenTomatoesScore: clampScore(args.rottenTomatoesScore) } : {}),
    ...(typeof args.metacriticScore === "number" ? { metacriticScore: clampScore(args.metacriticScore) } : {}),
    ...(args.ratingsCheckedAt !== undefined ? { ratingsCheckedAt: args.ratingsCheckedAt } : {}),
  });
  // Portrait posters and banners crop badly in 16:9 tiles; swap for wide art.
  await ctx.scheduler.runAfter(0, internal.thumbnails.checkShow, { showId });
  // A show that first appears mid-season ("S1 E3") was watched somewhere.
  await logProgress(ctx, { _id: showId, title: args.title, service: args.service, watcher: args.watcher }, undefined, args.progress);
  return showId;
}

export const addShowForApi = internalMutation({ args: addShowArgs, handler: addShowImpl });

export const patchShowsForApi = internalMutation({
  args: {
    patches: v.array(
      v.object({
        title: v.string(),
        service: v.string(),
        newService: v.optional(v.string()),
        status: v.optional(statusValidator),
        thumbnailUrl: v.optional(v.string()),
        progress: v.optional(v.string()),
        trailerUrl: v.optional(v.string()),
        appUrl: v.optional(v.string()),
        hasNewEpisodes: v.optional(v.boolean()),
        watcher: v.optional(watcherValidator),
        isStarred: v.optional(v.boolean()),
        nextEpisodeAirDate: v.optional(v.string()),
        nextEpisodeCode: v.optional(v.string()),
        rottenTomatoesScore: v.optional(v.union(v.number(), v.null())),
        metacriticScore: v.optional(v.union(v.number(), v.null())),
        ratingsCheckedAt: v.optional(v.number()),
        replaceThumbnail: v.optional(v.boolean()),
      })
    ),
  },
  handler: async (ctx, { patches }) => {
    for (const patch of patches) {
      // Use the compound index and tolerate duplicate title+service rows
      // (e.g. two "The Boroughs" entries) instead of throwing on .unique().
      const matches = await ctx.db
        .query("shows")
        .withIndex("by_title_and_service", (q) =>
          q.eq("title", patch.title).eq("service", patch.service)
        )
        .collect();
      for (const show of matches) {
        const update: Record<string, unknown> = {};
        if (patch.newService !== undefined) update.service = patch.newService;
        // Protect starred shows from being silently wiped by scraper status changes
        // (e.g. when a show falls off Continue Watching and would auto-mark abandoned).
        // The scraper can still change status if it explicitly opts to unstar via isStarred=false.
        const wouldClearStar =
          patch.status !== undefined &&
          !isStarEligible(patch.status) &&
          show.isStarred === true &&
          patch.isStarred !== false;
        if (patch.status !== undefined && !wouldClearStar) {
          const nextStatus = patch.status === "watching" ? undefined : patch.status;
          if (nextStatus !== show.status) {
            update.status = nextStatus;
            update.statusChangedAt = Date.now();
            update.sortOrder = undefined;
            if (nextStatus === "waiting_for_next_season") {
              await ctx.scheduler.runAfter(0, internal.returnDates.refreshReturnDates, { showId: show._id });
            }
          }
          if (!isStarEligible(patch.status)) {
            update.isStarred = undefined;
            update.starredAt = undefined;
          }
        }
        if (shouldStoreThumbnail(show.thumbnailUrl, patch.thumbnailUrl, patch.replaceThumbnail)) {
          update.thumbnailUrl = patch.thumbnailUrl;
          await ctx.scheduler.runAfter(0, internal.thumbnails.checkShow, { showId: show._id });
        }
        if (patch.progress !== undefined && patch.progress !== show.progress) {
          update.progress = patch.progress;
          update.lastProgressAt = Date.now();
        }
        if (update.progress !== undefined) {
          await logProgress(ctx, { ...show, watcher: patch.watcher ?? show.watcher }, show.progress, patch.progress);
        }
        if (patch.trailerUrl !== undefined) update.trailerUrl = patch.trailerUrl;
        if (patch.appUrl !== undefined) update.appUrl = patch.appUrl;
        if (patch.hasNewEpisodes !== undefined) update.hasNewEpisodes = patch.hasNewEpisodes;
        if (patch.nextEpisodeAirDate !== undefined) {
          update.nextEpisodeAirDate = patch.nextEpisodeAirDate === "" ? undefined : patch.nextEpisodeAirDate;
        }
        if (patch.nextEpisodeCode !== undefined) {
          update.nextEpisodeCode = patch.nextEpisodeCode === "" ? undefined : patch.nextEpisodeCode;
        }
        applyRatings(update, patch);
        if (patch.watcher !== undefined) {
          update.watcher = patch.watcher === "together" ? undefined : patch.watcher;
        }
        if (patch.isStarred !== undefined) {
          if (patch.isStarred) {
            const nextStatus = patch.status ?? effectiveStatus(show);
            if (!isStarEligible(nextStatus)) {
              throw new ConvexError("Only Watching, Up Next, or Waiting for Next Episode shows can be starred.");
            }
            update.isStarred = true;
            update.starredAt = Date.now();
          } else {
            update.isStarred = undefined;
            update.starredAt = undefined;
          }
        }
        if (Object.keys(update).length > 0) {
          await ctx.db.patch(show._id, update);
        }
      }
    }
  },
});
