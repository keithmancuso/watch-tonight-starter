// One YouTube channel's logo and recent videos, for the Frame TV tab's Your channels tray. Both come
// from the JSON inside the channel's public Videos page (no key, no sign-in), which leaves out Shorts and gives about 30
// videos with their lengths. YouTube's own feed for the channel is the fallback: 15 videos, no lengths, and it often
// answers 503. Which channels Alex follows, and in what order, is GET /youtube's (convex/youtube.ts).

export type ChannelVideo = {
  videoId: string;
  title: string;
  url: string;
  thumbnailUrl: string;
  /** "3 days ago", as of `checkedAt`. */
  age?: string;
  /** "41:23" */
  length?: string;
  /** "568K views" */
  views?: string;
};

export type YouTubeChannel = { channelId: string; title: string; logoUrl?: string; checkedAt: number; videos: ChannelVideo[] };

const BROWSER = {
  "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36",
  "Accept-Language": "en-US,en;q=0.9",
};

export const isChannelId = (id: string | null): id is string => /^UC[\w-]{22}$/.test(id ?? "");

/** Every value stored under `key`, however deep: YouTube moves its wrappers around, but keeps these names. */
function under(node: unknown, key: string, out: unknown[] = []): unknown[] {
  if (Array.isArray(node)) for (const item of node) under(item, key, out);
  else if (node && typeof node === "object") {
    for (const [k, value] of Object.entries(node)) {
      if (k === key) out.push(value);
      under(value, key, out);
    }
  }
  return out;
}

const first = (node: unknown, key: string) => under(node, key)[0];

const video = (videoId: string, title: string) => ({
  videoId,
  title,
  url: `https://www.youtube.com/watch?v=${videoId}`,
  thumbnailUrl: `https://i.ytimg.com/vi/${videoId}/hq720.jpg`,
});

function pageVideos(data: unknown): ChannelVideo[] {
  const videos: ChannelVideo[] = [];
  for (const card of under(data, "lockupViewModel") as Record<string, unknown>[]) {
    const videoId = card.contentId;
    const title = (first(card.metadata, "title") as { content?: string } | undefined)?.content;
    const length = (under(card.contentImage, "thumbnailBadgeViewModel") as { text?: string }[])
      .map((badge) => badge.text ?? "").find((text) => /^\d+(:\d\d)+$/.test(text));
    // No length means it hasn't aired yet; members-only videos won't play.
    if (typeof videoId !== "string" || !title || !length || /MEMBERS_ONLY/.test(JSON.stringify(card.metadata))) continue;
    // The page's own picture address, whole: some videos have no plain hq720.jpg, and the others' files need its signature.
    const picture = (first(card.contentImage, "sources") as { url: string }[] | undefined)?.at(-1)?.url;
    const parts = (under(card.metadata, "metadataParts") as { text?: { content?: string }; accessibilityLabel?: string }[][]).flat();
    const views = parts.find((part) => /\bviews?$/.test(part.accessibilityLabel ?? part.text?.content ?? ""))?.text?.content;
    videos.push({
      ...video(videoId, title),
      ...(picture && { thumbnailUrl: picture }),
      length,
      age: parts.map((part) => part.accessibilityLabel ?? part.text?.content ?? "").find((text) => / ago$/.test(text)),
      views: views && (/view/.test(views) ? views : `${views} views`),
    });
  }
  return videos;
}

const plain = (xml: string) =>
  xml.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&amp;/g, "&");

function ageOf(published: string) {
  const days = Math.floor((Date.now() - Date.parse(published)) / 86_400_000);
  const [n, unit] = days < 1 ? [0, ""] : days < 14 ? [days, "day"] : days < 60 ? [Math.floor(days / 7), "week"]
    : days < 365 ? [Math.floor(days / 30), "month"] : [Math.floor(days / 365), "year"];
  return n ? `${n} ${unit}${n === 1 ? "" : "s"} ago` : "Today";
}

async function feedVideos(id: string): Promise<ChannelVideo[]> {
  const res = await fetch(`https://www.youtube.com/feeds/videos.xml?playlist_id=UULF${id.slice(2)}`, { signal: AbortSignal.timeout(8000) });
  if (!res.ok) throw new Error(`YouTube's feed answered ${res.status}`);
  return (await res.text()).split("<entry>").slice(1).flatMap((entry) => {
    const get = (name: string) => new RegExp(`<${name}>([^<]*)</${name}>`).exec(entry)?.[1];
    const videoId = get("yt:videoId"), published = get("published");
    return videoId && published ? [{ ...video(videoId, plain(get("title") ?? "")), age: ageOf(published) }] : [];
  });
}

export async function fetchChannel(id: string): Promise<YouTubeChannel> {
  let title = "", logoUrl: string | undefined, videos: ChannelVideo[] = [];
  try {
    const res = await fetch(`https://www.youtube.com/channel/${id}/videos`, { headers: BROWSER, signal: AbortSignal.timeout(12_000) });
    const json = /var ytInitialData = (\{[\s\S]*?\});<\/script>/.exec(await res.text())?.[1];
    if (!json) throw new Error(`no data in the page (HTTP ${res.status})`);
    const data: unknown = JSON.parse(json);
    const about = first(data, "channelMetadataRenderer") as { title?: string; avatar?: { thumbnails?: { url: string }[] } } | undefined;
    title = about?.title ?? "";
    // The size is in the address: 900 px as given, 240 is plenty here.
    logoUrl = about?.avatar?.thumbnails?.[0]?.url.replace(/=s\d+-/, "=s240-");
    videos = pageVideos(data);
  } catch (e) {
    console.error("YouTube channel page failed:", id, e);
  }
  if (!videos.length) {
    try {
      videos = await feedVideos(id);
    } catch (e) {
      if (!logoUrl) throw e;       // the logo alone is still worth having
    }
  }
  return { channelId: id, title, logoUrl, checkedAt: Date.now(), videos };
}
