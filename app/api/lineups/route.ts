import { fetchLineups } from "@/lib/lineups";

// See app/api/sports/route.ts for why this isn't prerendered or ISR.
export const dynamic = "force-dynamic";

export async function GET() {
  const headers = { "Access-Control-Allow-Origin": "*" };
  try {
    return Response.json(await fetchLineups(), {
      // Lineups come out about half an hour before tip-off, so a copy is only good for a minute.
      headers: { ...headers, "Cache-Control": "public, max-age=0, s-maxage=60" },
    });
  } catch (e) {
    console.error("Lineups failed:", e);
    const error = e instanceof Error ? e.message : String(e);
    return Response.json({ error }, { status: 502, headers: { ...headers, "Cache-Control": "no-store" } });
  }
}
