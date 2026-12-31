import { httpRouter } from "convex/server";
import { httpAction, type ActionCtx } from "./_generated/server";
import { internal } from "./_generated/api";
import { ConvexError } from "convex/values";
import { mayUseApi } from "./access";

const http = httpRouter();

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization",
};

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json",
      ...corsHeaders,
    },
  });
}

// Surface validation errors (ineligible status, unknown show) as JSON so
// clients can show the real message instead of an opaque 500.
function errorMessage(e: unknown) {
  return e instanceof ConvexError
    ? String(e.data)
    : e instanceof Error
      ? e.message.replace(/^\[Request ID: [^\]]+\] Server Error\s*/i, "")
      : String(e);
}

function corsResponse() {
  return new Response(null, {
    status: 204,
    headers: corsHeaders,
  });
}

/** Every route needs the API key (convex/access.ts), except the two captions files, which a browser's
 *  <track> loads without headers. Use this instead of httpAction for a new route. */
function withKey(handler: (ctx: ActionCtx, req: Request) => Promise<Response>) {
  return httpAction(async (ctx, req) =>
    mayUseApi(req) ? await handler(ctx, req) : jsonResponse({ ok: false, error: "This needs the Watch Tonight API key" }, 401),
  );
}

http.route({ pathPrefix: "/", method: "OPTIONS", handler: httpAction(async () => corsResponse()) });

// GET /access — may this caller use the API? The chat routes (app/api) ask before they spend money.
http.route({ path: "/access", method: "GET", handler: withKey(async () => jsonResponse({ ok: true })) });

// GET /shows — list all shows, or filter by ?service=netflix
http.route({
  path: "/shows",
  method: "GET",
  handler: withKey(async (ctx, req) => {
    const url = new URL(req.url);
    const service = url.searchParams.get("service");
    const shows = service
      ? await ctx.runQuery(internal.shows.listByServiceForApi, { service })
      : await ctx.runQuery(internal.shows.listAllForApi);
    return jsonResponse(shows);
  }),
});

// GET /statuses — skills read show statuses to skip completed/not_interested
http.route({
  path: "/statuses",
  method: "GET",
  handler: withKey(async (ctx) => {
    const shows = await ctx.runQuery(internal.shows.listAllForApi);
    const statuses = shows
      .filter((s) => s.status)
      .map((s) => ({
        title: s.title,
        service: s.service,
        status: s.status,
      }));
    return jsonResponse(statuses);
  }),
});

// GET /service-meta — last scrape time + status per streaming service.
// Native apps use this for the "Last updated" footer.
http.route({
  path: "/service-meta",
  method: "GET",
  handler: withKey(async (ctx) => {
    const meta = await ctx.runQuery(internal.shows.listServiceMetaForApi);
    return jsonResponse(meta);
  }),
});

// POST /add-show — add a single show without affecting other shows on the service
http.route({
  path: "/add-show",
  method: "POST",
  handler: withKey(async (ctx, req) => {
    const body = await req.json();
    const id = await ctx.runMutation(internal.shows.addShowForApi, {
      title: body.title,
      service: body.service,
      thumbnailUrl: body.thumbnailUrl,
      progress: body.progress,
      hasNewEpisodes: body.hasNewEpisodes,
      status: body.status,
      trailerUrl: body.trailerUrl,
      appUrl: body.appUrl,
      watcher: body.watcher,
      isStarred: body.isStarred,
      nextEpisodeAirDate: body.nextEpisodeAirDate,
      nextEpisodeCode: body.nextEpisodeCode,
      rottenTomatoesScore: body.rottenTomatoesScore,
      metacriticScore: body.metacriticScore,
      ratingsCheckedAt: body.ratingsCheckedAt,
      replaceThumbnail: body.replaceThumbnail,
    });
    return jsonResponse({ ok: true, id });
  }),
});

// POST /update-shows — update fields on existing shows (service, status, thumbnail, progress)
http.route({
  path: "/update-shows",
  method: "POST",
  handler: withKey(async (ctx, req) => {
    const body = await req.json();
    try {
      await ctx.runMutation(internal.shows.patchShowsForApi, {
        patches: body.patches,
      });
      return jsonResponse({ ok: true });
    } catch (e) {
      return jsonResponse({ ok: false, error: errorMessage(e) || "Couldn't save change" }, 409);
    }
  }),
});

// POST /delete-show — remove one show by { title, service } (native apps' detail menu)
http.route({
  path: "/delete-show",
  method: "POST",
  handler: withKey(async (ctx, req) => {
    const body = await req.json();
    try {
      await ctx.runMutation(internal.shows.removeShowForApi, {
        title: body.title,
        service: body.service,
      });
      return jsonResponse({ ok: true });
    } catch (e) {
      return jsonResponse({ ok: false, error: errorMessage(e) || "Couldn't delete show" }, 409);
    }
  }),
});

// ---- News ------------------------------------------------------------------

// GET /news?limit=14 — the daily narrated Top Story videos, newest first, with
// signed storage URLs for the MP4, poster and WebVTT captions.
http.route({
  path: "/news",
  method: "GET",
  handler: withKey(async (ctx, req) => {
    const limit = Number(new URL(req.url).searchParams.get("limit") ?? "14");
    const origin = new URL(req.url).origin;
    const rows = await ctx.runQuery(internal.news.recentForApi, { limit: Number.isFinite(limit) ? limit : 14 });
    // Captions go through /news/captions so browsers get CORS headers for <track>.
    const videos = rows.map((r) => ({
      ...r,
      captionsUrl: r.captionsUrl ? `${origin}/news/captions?date=${r.date}` : null,
    }));
    return jsonResponse({ latest: videos[0] ?? null, videos });
  }),
});

// GET /news/captions?date=YYYY-MM-DD — that day's WebVTT captions.
http.route({
  path: "/news/captions",
  method: "GET",
  handler: httpAction(async (ctx, req) => {
    const date = new URL(req.url).searchParams.get("date") ?? "";
    const id = await ctx.runQuery(internal.news.captionsId, { date });
    const blob = id ? await ctx.storage.get(id) : null;
    if (!blob) return new Response("WEBVTT\n", { status: 404, headers: { "Content-Type": "text/vtt", ...corsHeaders } });
    return new Response(blob, {
      headers: { "Content-Type": "text/vtt; charset=utf-8", "Cache-Control": "public, max-age=3600", ...corsHeaders },
    });
  }),
});

// POST /news/upload-url — a one-time Convex storage upload URL. The news-video
// run POSTs each file (Content-Type set) to it and gets back { storageId }.
http.route({
  path: "/news/upload-url",
  method: "POST",
  handler: withKey(async (ctx) => jsonResponse({ url: await ctx.runMutation(internal.news.generateUploadUrl, {}) })),
});

// POST /news — { date, title, kicker?, summary, durationSec, videoId, posterId?,
// captionsId?, sources: [{ name, url? }], topStoryUrl? } saves that day's video.
http.route({
  path: "/news",
  method: "POST",
  handler: withKey(async (ctx, req) => {
    try {
      const b = await req.json();
      const date = await ctx.runMutation(internal.news.saveVideo, {
        date: b.date,
        title: b.title,
        summary: b.summary,
        durationSec: b.durationSec,
        videoId: b.videoId,
        sources: b.sources,
        ...(b.kicker ? { kicker: b.kicker } : {}),
        ...(b.posterId ? { posterId: b.posterId } : {}),
        ...(b.captionsId ? { captionsId: b.captionsId } : {}),
        ...(b.topStoryUrl ? { topStoryUrl: b.topStoryUrl } : {}),
      });
      return jsonResponse({ ok: true, date });
    } catch (e) {
      return jsonResponse({ ok: false, error: errorMessage(e) }, 400);
    }
  }),
});

// GET /news/front — the newest front page: { date, stories: [{ headline, gist, section, color, source, imageUrl }] }.
// POST /news/front — { date, stories: [{ headline, gist?, section, color?, imageId, source? }] } (images uploaded
// through /news/upload-url first). Both made and read by the daily news-video run and the Frame's News tab.
http.route({
  path: "/news/front",
  method: "GET",
  handler: withKey(async (ctx) => jsonResponse({ front: await ctx.runQuery(internal.newsFront.latest, {}) })),
});
http.route({
  path: "/news/front",
  method: "POST",
  handler: withKey(async (ctx, req) => {
    try {
      const b = await req.json();
      const stories = (Array.isArray(b.stories) ? b.stories : []).map((s: Record<string, unknown>) => ({
        headline: String(s.headline ?? ""),
        section: String(s.section ?? "News"),
        imageId: s.imageId,
        ...(s.gist ? { gist: String(s.gist) } : {}),
        ...(s.color ? { color: String(s.color) } : {}),
        ...(s.source && typeof s.source === "object" ? { source: s.source } : {}),
      }));
      const date = await ctx.runMutation(internal.newsFront.save, { date: b.date, stories });
      return jsonResponse({ ok: true, date, count: stories.length });
    } catch (e) {
      return jsonResponse({ ok: false, error: errorMessage(e) }, 400);
    }
  }),
});

// ---- Weather video ---------------------------------------------------------

// GET /weather-video?limit=7 — the daily Berkeley weather videos, newest first (same shape as /news).
http.route({
  path: "/weather-video",
  method: "GET",
  handler: withKey(async (ctx, req) => {
    const limit = Number(new URL(req.url).searchParams.get("limit") ?? "7");
    const origin = new URL(req.url).origin;
    const rows = await ctx.runQuery(internal.weatherVideos.recent, { limit: Number.isFinite(limit) ? limit : 7 });
    const videos = rows.map((r) => ({
      ...r,
      captionsUrl: r.captionsUrl ? `${origin}/weather-video/captions?date=${r.date}` : null,
    }));
    return jsonResponse({ latest: videos[0] ?? null, videos });
  }),
});

// GET /weather-video/captions?date=YYYY-MM-DD — that day's WebVTT captions.
http.route({
  path: "/weather-video/captions",
  method: "GET",
  handler: httpAction(async (ctx, req) => {
    const date = new URL(req.url).searchParams.get("date") ?? "";
    const id = await ctx.runQuery(internal.weatherVideos.captionsId, { date });
    const blob = id ? await ctx.storage.get(id) : null;
    if (!blob) return new Response("WEBVTT\n", { status: 404, headers: { "Content-Type": "text/vtt", ...corsHeaders } });
    return new Response(blob, {
      headers: { "Content-Type": "text/vtt; charset=utf-8", "Cache-Control": "public, max-age=3600", ...corsHeaders },
    });
  }),
});

// POST /weather-video/upload-url — a one-time Convex storage upload URL for the weather-video run.
http.route({
  path: "/weather-video/upload-url",
  method: "POST",
  handler: withKey(async (ctx) => jsonResponse({ url: await ctx.runMutation(internal.weatherVideos.generateUploadUrl, {}) })),
});

// POST /weather-video — { date, title, kicker?, summary, durationSec, videoId, posterId?, captionsId?,
// sources: [{ name, url? }], hi?, lo? } saves that day's video.
http.route({
  path: "/weather-video",
  method: "POST",
  handler: withKey(async (ctx, req) => {
    try {
      const b = await req.json();
      const date = await ctx.runMutation(internal.weatherVideos.saveVideo, {
        date: b.date,
        title: b.title,
        summary: b.summary,
        durationSec: b.durationSec,
        videoId: b.videoId,
        sources: b.sources ?? [],
        ...(b.kicker ? { kicker: b.kicker } : {}),
        ...(b.posterId ? { posterId: b.posterId } : {}),
        ...(b.captionsId ? { captionsId: b.captionsId } : {}),
        ...(typeof b.hi === "number" ? { hi: b.hi } : {}),
        ...(typeof b.lo === "number" ? { lo: b.lo } : {}),
      });
      return jsonResponse({ ok: true, date });
    } catch (e) {
      return jsonResponse({ ok: false, error: errorMessage(e) }, 400);
    }
  }),
});

// ---- Movies ----------------------------------------------------------------

// GET /movies — the Movies tab: { checkedAt, worthRenting, streaming, premium, ... }.
http.route({
  path: "/movies",
  method: "GET",
  handler: withKey(async (ctx) => jsonResponse(await ctx.runQuery(internal.movies.listForApi))),
});

// POST /movies/dismiss — { jwId, dismissed? = true }: "Not for me" from the Apple apps.
http.route({
  path: "/movies/dismiss",
  method: "POST",
  handler: withKey(async (ctx, req) => {
    try {
      const body = await req.json();
      if (typeof body?.jwId !== "string") throw new Error("jwId is required");
      await ctx.runMutation(internal.movies.setDismissedFromApp, {
        jwId: body.jwId,
        dismissed: body.dismissed !== false,
      });
      return jsonResponse({ ok: true });
    } catch (e) {
      return jsonResponse({ ok: false, error: errorMessage(e) }, 400);
    }
  }),
});

// POST /movies/refresh — re-check prices now (skipped if checked in the last 10 minutes).
http.route({
  path: "/movies/refresh",
  method: "POST",
  handler: withKey(async (ctx) => jsonResponse(await ctx.runAction(internal.movies.refreshIfIdle))),
});

// Every /youtube route takes ?account=riley for Riley's YouTube; without it, it's Alex's (also what Together uses).
const youtubeAccount = (req: Request) =>
  new URL(req.url).searchParams.get("account") === "riley" ? ("riley" as const) : ("alex" as const);

// GET /youtube — { configured, connected, videos: [{ videoId, title, channelTitle, publishedAt, thumbnailUrl, url }] }
// newest first (?limit=, default 30). The Samsung TV app's "New on YouTube" row.
// Also `saved`: the newest of the account's Watch Later ({ videoId, title, channelTitle, length, thumbnailUrl, url }) and `savedNeedsSignIn`.
http.route({
  path: "/youtube",
  method: "GET",
  handler: withKey(async (ctx, req) => {
    const limit = Number(new URL(req.url).searchParams.get("limit"));
    return jsonResponse(await ctx.runQuery(internal.youtube.feed, { account: youtubeAccount(req), ...(Number.isFinite(limit) && limit > 0 ? { limit } : {}) }));
  }),
});

// POST /youtube/connect — start Google sign-in: { status: "pending", userCode, verificationUrl, expiresAt, interval }.
// GET /youtube/connect — poll it: { status: "pending" | "connected" | "expired" | "denied" | "idle" | ... }.
http.route({
  path: "/youtube/connect",
  method: "POST",
  handler: withKey(async (ctx, req) => jsonResponse(await ctx.runAction(internal.youtube.startConnect, { account: youtubeAccount(req) }))),
});
http.route({
  path: "/youtube/connect",
  method: "GET",
  handler: withKey(async (ctx, req) => jsonResponse(await ctx.runAction(internal.youtube.pollConnect, { account: youtubeAccount(req) }))),
});

// POST /youtube/refresh — re-read subscriptions and uploads now (skipped if done in the last 10 minutes).
http.route({
  path: "/youtube/refresh",
  method: "POST",
  handler: withKey(async (ctx, req) => jsonResponse(await ctx.runAction(internal.youtube.refreshIfIdle, { account: youtubeAccount(req) }))),
});

// POST /youtube/saved — from the Mac Mini (tizen/tools/watch_later.mjs): { videos: [{ videoId, title, channelTitle,
// length?, smallPicture? }] }, newest first, or { needsSignIn: true } when YouTube has signed it out.
http.route({
  path: "/youtube/saved",
  method: "POST",
  handler: withKey(async (ctx, req) => {
    try {
      const { videos, needsSignIn } = await req.json();
      const account = youtubeAccount(req);
      const count = await ctx.runMutation(internal.youtube.saveSaved, needsSignIn === true ? { account, needsSignIn } : { account, videos });
      return jsonResponse({ ok: true, count });
    } catch (e) {
      return jsonResponse({ ok: false, error: errorMessage(e) }, 400);
    }
  }),
});

export default http;
