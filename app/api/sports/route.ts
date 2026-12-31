import { fetchSportsSchedule } from "@/lib/sports";

// Never prerender or use ISR (`revalidate`): both answer the first request after a quiet spell with whatever copy
// they have, however old. On 2026-12-19 that was the schedule from the last deploy, two weeks earlier, so every
// game in it was over and the tab looked empty.
export const dynamic = "force-dynamic";

export async function GET() {
  const schedule = await fetchSportsSchedule();
  return Response.json(schedule, {
    headers: {
      // The CDN keeps a copy for 15 minutes. No stale-while-revalidate: past that, wait for a fresh one.
      "Cache-Control": "public, max-age=0, s-maxage=900",
      // The native apps and any other origin may read the schedule; it is public data.
      "Access-Control-Allow-Origin": "*",
    },
  });
}
