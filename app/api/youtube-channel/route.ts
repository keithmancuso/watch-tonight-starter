import { fetchChannel, isChannelId } from "@/lib/youtubeChannel";

// See app/api/sports/route.ts for why this isn't prerendered or ISR.
export const dynamic = "force-dynamic";
export const maxDuration = 30;

/** `?id=UC…`: the channel's recent videos. `?id=UC…&logo=1`: its picture, for an <img>. */
export async function GET(request: Request) {
  const headers = { "Access-Control-Allow-Origin": "*" };
  const params = new URL(request.url).searchParams;
  const id = params.get("id");
  const fail = (status: number, error: string) => Response.json({ error }, { status, headers: { ...headers, "Cache-Control": "no-store" } });
  if (!isChannelId(id)) return fail(400, "id must be a YouTube channel id (UC…)");
  try {
    const channel = await fetchChannel(id);
    if (params.has("logo")) {
      if (!channel.logoUrl) return fail(502, "YouTube didn't give this channel's logo.");
      // Logos hardly ever change, so the CDN keeps the answer for a week.
      return new Response(null, {
        status: 302,
        headers: { ...headers, Location: channel.logoUrl, "Cache-Control": "public, max-age=86400, s-maxage=604800, stale-while-revalidate=2592000" },
      });
    }
    if (!channel.videos.length) return fail(502, "YouTube didn't list this channel's videos.");
    return Response.json(channel, {
      headers: { ...headers, "Cache-Control": "public, max-age=0, s-maxage=1200, stale-while-revalidate=3600" },
    });
  } catch (e) {
    console.error("YouTube channel failed:", id, e);
    return fail(502, e instanceof Error ? e.message : String(e));
  }
}
