import { fetchTopAbroad } from "@/lib/topAbroad";

// See app/api/sports/route.ts for why this isn't prerendered or ISR.
export const dynamic = "force-dynamic";
export const maxDuration = 60;

export async function GET() {
  const headers = { "Access-Control-Allow-Origin": "*" };
  try {
    return Response.json(await fetchTopAbroad(), {
      headers: {
        ...headers,
        // About a hundred lookups go into this, so the CDN keeps it for 6 hours, and for a day after that answers with
        // the old list while it fetches a new one: a chart that's a few hours behind is fine.
        "Cache-Control": "public, max-age=0, s-maxage=21600, stale-while-revalidate=86400",
      },
    });
  } catch (e) {
    console.error("Top abroad failed:", e);
    const error = e instanceof Error ? e.message : String(e);
    return Response.json({ error }, { status: 502, headers: { ...headers, "Cache-Control": "no-store" } });
  }
}
