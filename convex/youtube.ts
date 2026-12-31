// YouTube row for the Samsung TV app: the newest videos from the channels
// Alex subscribes to, and on Riley's view the ones Riley subscribes to. Every function here
// takes the account it is for (`YoutubeAccount`).
//
// Sign-in uses Google's OAuth device flow ("TVs and Limited Input devices"):
// the TV asks for a code, its owner enters it at google.com/device on a phone,
// and the refresh token is kept here. It never goes to the TV.
// Setup: a Google Cloud OAuth client of that type with the YouTube Data API v3
// enabled, its id and secret in the Convex env vars YOUTUBE_CLIENT_ID and
// YOUTUBE_CLIENT_SECRET. Publish the consent screen to "In production":
// apps left in "Testing" get refresh tokens that expire after 7 days.
//
// The Data API can list subscriptions (1 quota unit per 50). Uploads come from
// each channel's public RSS feed of its "UULF" playlist (long-form uploads
// only, so no Shorts), which costs no quota. Watch history, Watch Later and
// the personal home feed aren't available through the API at all, so a job on the
// Mac Mini reads each account's Watch Later page and posts it here for the Watch later
// tray (tizen/tools/watch_later.mjs).

import { v } from "convex/values";
import {
  internalAction,
  internalMutation,
  internalQuery,
  type ActionCtx,
} from "./_generated/server";
import { internal } from "./_generated/api";
import type { Doc } from "./_generated/dataModel";

const SCOPE = "https://www.googleapis.com/auth/youtube.readonly";
/** Whose YouTube. Alex's rows carry no `account` (they were here first), so `rowAccount` is what the indexes hold. */
export type YoutubeAccount = "alex" | "riley";
const ACCOUNTS: YoutubeAccount[] = ["alex", "riley"];
const accountArg = v.union(v.literal("alex"), v.literal("riley"));
const rowAccount = (account: YoutubeAccount): "riley" | undefined => (account === "riley" ? "riley" : undefined);

const SAVED_MAX = 50;
const KEEP_DAYS = 14;
const DAY = 24 * 3600 * 1000;

function clientConfig() {
  const id = process.env.YOUTUBE_CLIENT_ID;
  const secret = process.env.YOUTUBE_CLIENT_SECRET;
  return id && secret ? { id, secret } : null;
}

// ------------------------------------------------------------------ storage

export const getAuth = internalQuery({
  args: { account: accountArg },
  handler: async (ctx, { account }) =>
    await ctx.db.query("youtube_auth").withIndex("by_account", (q) => q.eq("account", rowAccount(account))).unique(),
});

const authPatch = v.object({
  refreshToken: v.optional(v.union(v.string(), v.null())),
  connectedAt: v.optional(v.union(v.number(), v.null())),
  pendingDeviceCode: v.optional(v.union(v.string(), v.null())),
  pendingUserCode: v.optional(v.union(v.string(), v.null())),
  pendingVerificationUrl: v.optional(v.union(v.string(), v.null())),
  pendingExpiresAt: v.optional(v.union(v.number(), v.null())),
  pendingInterval: v.optional(v.union(v.number(), v.null())),
  subscriptionsSyncedAt: v.optional(v.union(v.number(), v.null())),
  videosRefreshedAt: v.optional(v.union(v.number(), v.null())),
  lastError: v.optional(v.union(v.string(), v.null())),
});

/** Patches the account's auth row; `null` clears a field. */
export const patchAuth = internalMutation({
  args: { account: accountArg, patch: authPatch },
  handler: async (ctx, { account, patch }) => {
    const fields: Record<string, unknown> = {};
    for (const [key, value] of Object.entries(patch)) fields[key] = value === null ? undefined : value;
    const row = await ctx.db.query("youtube_auth").withIndex("by_account", (q) => q.eq("account", rowAccount(account))).unique();
    if (row) await ctx.db.patch("youtube_auth", row._id, fields);
    else await ctx.db.insert("youtube_auth", { ...fields, account: rowAccount(account) });
    return null;
  },
});

/** Every channel either account subscribes to, once each. */
export const listChannels = internalQuery({
  args: {},
  handler: async (ctx) => {
    const byId = new Map((await ctx.db.query("youtube_channels").take(4000)).map((row) => [row.channelId, row]));
    return [...byId.values()];
  },
});

/** Replaces the account's channel list with its current subscriptions and drops videos from channels nobody follows now. */
export const replaceChannels = internalMutation({
  args: {
    account: accountArg,
    channels: v.array(v.object({ channelId: v.string(), title: v.string(), thumbnailUrl: v.optional(v.string()) })),
  },
  handler: async (ctx, { account, channels }) => {
    const wanted = new Map(channels.map((c) => [c.channelId, c]));
    const mine = await ctx.db
      .query("youtube_channels")
      .withIndex("by_account", (q) => q.eq("account", rowAccount(account)))
      .take(2000);
    for (const row of mine) {
      const next = wanted.get(row.channelId);
      if (!next) {
        await ctx.db.delete("youtube_channels", row._id);
        const stillFollowed = await ctx.db
          .query("youtube_channels")
          .withIndex("by_channelId", (q) => q.eq("channelId", row.channelId))
          .first();
        if (stillFollowed) continue;
        const videos = await ctx.db
          .query("youtube_videos")
          .withIndex("by_channelId", (q) => q.eq("channelId", row.channelId))
          .take(200);
        for (const video of videos) await ctx.db.delete("youtube_videos", video._id);
        continue;
      }
      wanted.delete(row.channelId);
      if (row.title !== next.title || row.thumbnailUrl !== next.thumbnailUrl) {
        await ctx.db.patch("youtube_channels", row._id, { title: next.title, thumbnailUrl: next.thumbnailUrl });
      }
    }
    for (const channel of wanted.values()) await ctx.db.insert("youtube_channels", { ...channel, account: rowAccount(account) });
    return null;
  },
});

const videoFields = v.object({
  videoId: v.string(),
  channelId: v.string(),
  channelTitle: v.string(),
  title: v.string(),
  publishedAt: v.number(),
  thumbnailUrl: v.string(),
  views: v.optional(v.number()),
});

export const upsertVideos = internalMutation({
  args: { videos: v.array(videoFields) },
  handler: async (ctx, { videos }) => {
    for (const video of videos) {
      const row = await ctx.db
        .query("youtube_videos")
        .withIndex("by_videoId", (q) => q.eq("videoId", video.videoId))
        .unique();
      if (!row) await ctx.db.insert("youtube_videos", video);
      else if (row.title !== video.title || row.views !== video.views || row.channelTitle !== video.channelTitle) {
        await ctx.db.patch("youtube_videos", row._id, video);
      }
    }
    return null;
  },
});

export const pruneVideos = internalMutation({
  args: {},
  handler: async (ctx) => {
    const cutoff = Date.now() - KEEP_DAYS * DAY;
    const old = await ctx.db
      .query("youtube_videos")
      .withIndex("by_publishedAt", (q) => q.lt("publishedAt", cutoff))
      .take(500);
    for (const row of old) await ctx.db.delete("youtube_videos", row._id);
    return null;
  },
});

const savedVideo = v.object({
  videoId: v.string(),
  title: v.string(),
  channelTitle: v.string(),
  length: v.optional(v.string()),
  smallPicture: v.optional(v.boolean()),
});

/** `POST /youtube/saved`, from the Mac Mini: the newest Watch Later videos, or that YouTube signed it out (the last
 *  good list then stays). Pictures are always YouTube's own, so a caller can't point the TV anywhere else. */
export const saveSaved = internalMutation({
  args: { account: accountArg, videos: v.optional(v.array(savedVideo)), needsSignIn: v.optional(v.boolean()) },
  handler: async (ctx, { account, videos, needsSignIn }) => {
    const row = await ctx.db.query("youtube_saved").withIndex("by_account", (q) => q.eq("account", rowAccount(account))).unique();
    const list = needsSignIn || !videos ? (row?.videos ?? []) : videos.slice(0, SAVED_MAX);
    if (list.some((video) => !/^[\w-]{11}$/.test(video.videoId) || video.title.length > 300 || video.channelTitle.length > 200)) {
      throw new Error("Not a list of YouTube videos");
    }
    const next = { account: rowAccount(account), syncedAt: Date.now(), needsSignIn: Boolean(needsSignIn), videos: list };
    if (row) await ctx.db.replace("youtube_saved", row._id, next);
    else await ctx.db.insert("youtube_saved", next);
    return list.length;
  },
});

// ------------------------------------------------------------------ read API

/** `GET /youtube`: whether the account is set up and signed in, and the newest videos of its channels (newest first).
 *  Internal, so that the HTTP route is the only way in. */
export const feed = internalQuery({
  args: { account: accountArg, limit: v.optional(v.number()) },
  handler: async (ctx, { account, limit }) => {
    const own = rowAccount(account);
    const auth = await ctx.db.query("youtube_auth").withIndex("by_account", (q) => q.eq("account", own)).unique();
    const saved = await ctx.db.query("youtube_saved").withIndex("by_account", (q) => q.eq("account", own)).unique();
    const channels = await ctx.db.query("youtube_channels").withIndex("by_account", (q) => q.eq("account", own)).take(2000);
    const follows = new Set(channels.map((channel) => channel.channelId));
    // At most two per channel, so one channel's upload burst doesn't fill the row.
    const max = Math.min(Math.max(limit ?? 30, 1), 100);
    const perChannel = new Map<string, number>();
    const rows: Doc<"youtube_videos">[] = [];
    let scanned = 0;
    for await (const row of ctx.db.query("youtube_videos").withIndex("by_publishedAt").order("desc")) {
      if (!follows.size || ++scanned > 5000) break;
      if (!follows.has(row.channelId)) continue;
      const seen = perChannel.get(row.channelId) ?? 0;
      if (seen >= 2) continue;
      perChannel.set(row.channelId, seen + 1);
      rows.push(row);
      if (rows.length >= max) break;
    }
    return {
      configured: clientConfig() !== null,
      connected: Boolean(auth?.refreshToken),
      subscriptionsSyncedAt: auth?.subscriptionsSyncedAt ?? null,
      videosRefreshedAt: auth?.videosRefreshedAt ?? null,
      error: auth?.lastError ?? null,
      videos: rows.map((row) => ({
        videoId: row.videoId,
        title: row.title,
        channelId: row.channelId,
        channelTitle: row.channelTitle,
        publishedAt: row.publishedAt,
        thumbnailUrl: row.thumbnailUrl,
        views: row.views ?? null,
        url: `https://www.youtube.com/watch?v=${row.videoId}`,
      })),
      saved: (saved?.videos ?? []).map((video) => ({
        ...video,
        thumbnailUrl: `https://i.ytimg.com/vi/${video.videoId}/${video.smallPicture ? "mqdefault" : "hq720"}.jpg`,
        url: `https://www.youtube.com/watch?v=${video.videoId}`,
      })),
      savedNeedsSignIn: saved?.needsSignIn ?? false,
    };
  },
});

// ------------------------------------------------------------------ Google sign-in (device flow)

type DeviceStart =
  | { status: "not_configured" }
  | { status: "pending"; userCode: string; verificationUrl: string; expiresAt: number; interval: number }
  | { status: "error"; error: string };

/** `POST /youtube/connect`: asks Google for a code to show on the TV. Reuses a live code instead of making a new one. */
export const startConnect = internalAction({
  args: { account: accountArg },
  handler: async (ctx, { account }): Promise<DeviceStart> => {
    const client = clientConfig();
    if (!client) return { status: "not_configured" };
    const auth = await ctx.runQuery(internal.youtube.getAuth, { account });
    if (auth?.pendingUserCode && auth.pendingExpiresAt && auth.pendingExpiresAt - Date.now() > 60_000) {
      return {
        status: "pending",
        userCode: auth.pendingUserCode,
        verificationUrl: auth.pendingVerificationUrl ?? "https://www.google.com/device",
        expiresAt: auth.pendingExpiresAt,
        interval: auth.pendingInterval ?? 5,
      };
    }
    const res = await fetch("https://oauth2.googleapis.com/device/code", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ client_id: client.id, scope: SCOPE }),
    });
    const body = (await res.json().catch(() => ({}))) as Record<string, unknown>;
    if (!res.ok || typeof body.device_code !== "string" || typeof body.user_code !== "string") {
      const error = `Google refused the sign-in request (${String(body.error ?? res.status)})`;
      await ctx.runMutation(internal.youtube.patchAuth, { account, patch: { lastError: error } });
      return { status: "error", error };
    }
    const expiresAt = Date.now() + Number(body.expires_in ?? 1800) * 1000;
    const interval = Number(body.interval ?? 5);
    const verificationUrl = String(body.verification_url ?? "https://www.google.com/device");
    await ctx.runMutation(internal.youtube.patchAuth, {
      account,
      patch: {
        pendingDeviceCode: body.device_code,
        pendingUserCode: body.user_code,
        pendingVerificationUrl: verificationUrl,
        pendingExpiresAt: expiresAt,
        pendingInterval: interval,
      },
    });
    return { status: "pending", userCode: body.user_code, verificationUrl, expiresAt, interval };
  },
});

type ConnectStatus = { status: "connected" | "pending" | "expired" | "denied" | "idle" | "not_configured" | "error"; error?: string };

/** `GET /youtube/connect`: the TV polls this while the code is on screen. Finishing sign-in syncs right away. */
export const pollConnect = internalAction({
  args: { account: accountArg },
  handler: async (ctx, { account }): Promise<ConnectStatus> => {
    const client = clientConfig();
    if (!client) return { status: "not_configured" };
    const auth = await ctx.runQuery(internal.youtube.getAuth, { account });
    if (!auth?.pendingDeviceCode) return { status: auth?.refreshToken ? "connected" : "idle" };
    const clearPending = {
      pendingDeviceCode: null,
      pendingUserCode: null,
      pendingVerificationUrl: null,
      pendingExpiresAt: null,
      pendingInterval: null,
    };
    if (auth.pendingExpiresAt && auth.pendingExpiresAt < Date.now()) {
      await ctx.runMutation(internal.youtube.patchAuth, { account, patch: clearPending });
      return { status: "expired" };
    }
    const res = await fetch("https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        client_id: client.id,
        client_secret: client.secret,
        device_code: auth.pendingDeviceCode,
        grant_type: "urn:ietf:params:oauth:grant-type:device_code",
      }),
    });
    const body = (await res.json().catch(() => ({}))) as Record<string, unknown>;
    if (res.ok && typeof body.refresh_token === "string") {
      await ctx.runMutation(internal.youtube.patchAuth, {
        account,
        patch: { ...clearPending, refreshToken: body.refresh_token, connectedAt: Date.now(), lastError: null },
      });
      await ctx.scheduler.runAfter(0, internal.youtube.syncSubscriptions, { account });
      return { status: "connected" };
    }
    const error = String(body.error ?? res.status);
    if (error === "authorization_pending" || error === "slow_down") return { status: "pending" };
    await ctx.runMutation(internal.youtube.patchAuth, { account, patch: { ...clearPending, lastError: `Sign-in failed: ${error}` } });
    if (error === "access_denied") return { status: "denied" };
    if (error === "expired_token" || error === "invalid_grant") return { status: "expired" };
    return { status: "error", error };
  },
});

async function accessToken(ctx: ActionCtx, account: YoutubeAccount): Promise<string | null> {
  const client = clientConfig();
  const auth = await ctx.runQuery(internal.youtube.getAuth, { account });
  if (!client || !auth?.refreshToken) return null;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: client.id,
      client_secret: client.secret,
      refresh_token: auth.refreshToken,
      grant_type: "refresh_token",
    }),
  });
  const body = (await res.json().catch(() => ({}))) as Record<string, unknown>;
  if (res.ok && typeof body.access_token === "string") return body.access_token;
  // invalid_grant = the owner revoked access (or a Testing-mode token aged out): forget it so the TV offers sign-in again.
  const error = String(body.error ?? res.status);
  await ctx.runMutation(internal.youtube.patchAuth, {
    account,
    patch: error === "invalid_grant"
      ? { refreshToken: null, lastError: "YouTube sign-in expired. Connect again from the TV." }
      : { lastError: `Couldn't refresh the YouTube sign-in (${error})` },
  });
  return null;
}

// ------------------------------------------------------------------ sync

/** Reads one account's subscriptions into `youtube_channels`. False if it isn't signed in or YouTube refused. */
async function syncAccount(ctx: ActionCtx, account: YoutubeAccount): Promise<boolean> {
  const token = await accessToken(ctx, account);
  if (!token) return false;
  const channels: { channelId: string; title: string; thumbnailUrl?: string }[] = [];
  let pageToken: string | undefined;
  for (let page = 0; page < 40; page++) {
    const url = new URL("https://www.googleapis.com/youtube/v3/subscriptions");
    url.searchParams.set("part", "snippet");
    url.searchParams.set("mine", "true");
    url.searchParams.set("maxResults", "50");
    if (pageToken) url.searchParams.set("pageToken", pageToken);
    const res = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
    if (!res.ok) {
      const text = await res.text();
      await ctx.runMutation(internal.youtube.patchAuth, {
        account,
        patch: { lastError: `Couldn't read YouTube subscriptions (HTTP ${res.status}): ${text.slice(0, 200)}` },
      });
      return false;
    }
    const body = (await res.json()) as {
      nextPageToken?: string;
      items?: { snippet?: { title?: string; resourceId?: { channelId?: string }; thumbnails?: Record<string, { url?: string }> } }[];
    };
    for (const item of body.items ?? []) {
      const channelId = item.snippet?.resourceId?.channelId;
      if (!channelId) continue;
      const thumbs = item.snippet?.thumbnails ?? {};
      channels.push({
        channelId,
        title: item.snippet?.title ?? channelId,
        thumbnailUrl: thumbs.medium?.url ?? thumbs.default?.url,
      });
    }
    pageToken = body.nextPageToken;
    if (!pageToken) break;
  }
  await ctx.runMutation(internal.youtube.replaceChannels, { account, channels });
  await ctx.runMutation(internal.youtube.patchAuth, { account, patch: { subscriptionsSyncedAt: Date.now(), lastError: null } });
  return true;
}

/** Daily, for every account (or just the given one): subscriptions, then a video refresh. */
export const syncSubscriptions = internalAction({
  args: { account: v.optional(accountArg) },
  handler: async (ctx, { account }) => {
    let synced = false;
    for (const each of account ? [account] : ACCOUNTS) synced = (await syncAccount(ctx, each)) || synced;
    if (synced) await ctx.scheduler.runAfter(0, internal.youtube.refreshVideos, {});
    return null;
  },
});

function decodeXML(text: string) {
  return text
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(Number(n)))
    .replace(/&amp;/g, "&");
}

function tag(xml: string, name: string) {
  const m = new RegExp(`<${name}[^>]*>([\\s\\S]*?)</${name}>`).exec(xml);
  return m ? decodeXML(m[1].trim()) : null;
}

/** Entries of a YouTube Atom feed. Shorts are skipped (their link is /shorts/ in the channel feed). */
export function parseFeed(xml: string, channelId: string, fallbackTitle: string) {
  const channelTitle = tag(xml.split("<entry>")[0], "name") ?? fallbackTitle;
  const out: {
    videoId: string;
    channelId: string;
    channelTitle: string;
    title: string;
    publishedAt: number;
    thumbnailUrl: string;
    views?: number;
  }[] = [];
  for (const entry of xml.split("<entry>").slice(1)) {
    const videoId = tag(entry, "yt:videoId");
    const published = tag(entry, "published");
    if (!videoId || !published) continue;
    if (/href="https?:\/\/(www\.)?youtube\.com\/shorts\//.test(entry)) continue;
    const views = /<media:statistics views="(\d+)"/.exec(entry);
    out.push({
      videoId,
      channelId,
      channelTitle,
      title: tag(entry, "title") ?? "",
      publishedAt: Date.parse(published),
      // hq720 is 1280x720 (16:9). hqdefault would be 4:3 with black bars.
      thumbnailUrl: `https://i.ytimg.com/vi/${videoId}/hq720.jpg`,
      views: views ? Number(views[1]) : undefined,
    });
  }
  return out;
}

async function channelUploads(channel: { channelId: string; title: string }) {
  const urls = [
    `https://www.youtube.com/feeds/videos.xml?playlist_id=UULF${channel.channelId.slice(2)}`,
    `https://www.youtube.com/feeds/videos.xml?channel_id=${channel.channelId}`,
  ];
  for (const url of urls) {
    try {
      const res = await fetch(url);
      if (!res.ok) continue;
      return parseFeed(await res.text(), channel.channelId, channel.title);
    } catch {
      // try the next feed
    }
  }
  return [];
}

/** Hourly: the newest uploads of every subscribed channel from their RSS feeds. */
export const refreshVideos = internalAction({
  args: {},
  handler: async (ctx) => {
    const channels = await ctx.runQuery(internal.youtube.listChannels, {});
    if (!channels.length) return null;
    const cutoff = Date.now() - KEEP_DAYS * DAY;
    const fresh: Awaited<ReturnType<typeof channelUploads>> = [];
    const queue = channels.slice();
    await Promise.all(
      Array.from({ length: 8 }, async () => {
        for (let next = queue.shift(); next; next = queue.shift()) {
          for (const video of await channelUploads(next)) if (video.publishedAt >= cutoff) fresh.push(video);
        }
      }),
    );
    for (let i = 0; i < fresh.length; i += 100) {
      await ctx.runMutation(internal.youtube.upsertVideos, { videos: fresh.slice(i, i + 100) });
    }
    await ctx.runMutation(internal.youtube.pruneVideos, {});
    for (const account of ACCOUNTS) {
      const auth = await ctx.runQuery(internal.youtube.getAuth, { account });
      if (auth) await ctx.runMutation(internal.youtube.patchAuth, { account, patch: { videosRefreshedAt: Date.now() } });
    }
    return null;
  },
});

/** `POST /youtube/refresh`: re-read subscriptions and videos now (skipped if done in the last 10 minutes). */
export const refreshIfIdle = internalAction({
  args: { account: accountArg },
  handler: async (ctx, { account }): Promise<{ ok: boolean; skipped?: boolean }> => {
    const auth = await ctx.runQuery(internal.youtube.getAuth, { account });
    if (!auth?.refreshToken) return { ok: false };
    if (auth.videosRefreshedAt && Date.now() - auth.videosRefreshedAt < 10 * 60_000) return { ok: true, skipped: true };
    await ctx.scheduler.runAfter(0, internal.youtube.syncSubscriptions, { account });
    return { ok: true };
  },
});
