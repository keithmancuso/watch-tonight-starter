import type { MutationCtx } from "./_generated/server";
import type { Id } from "./_generated/dataModel";

// Watch history: one `watch_log` row per progress move (since 2026-11-15),
// with an episode estimate parsed from the progress strings ("S1 E3" → "S1 E5" = 2).
// The monthly services recap that read it was removed with What's New on
// 2026-12-29; the log keeps filling for future analytics (Roadmap Track 5).

const MAX_EPISODES_PER_MOVE = 10;

type Progress = { season: number; episode: number | null };

/** "S2 E5", "S2E5", "Season 2 Episode 5", "S4" → season/episode; anything else → null. */
export function parseProgress(progress: string | undefined): Progress | null {
  if (!progress) return null;
  const p = progress.trim();
  let m = p.match(/^S(?:eason)?\s*(\d+)\s*[,:·-]?\s*E(?:p(?:isode)?)?\.?\s*(\d+)/i);
  if (m) return { season: Number(m[1]), episode: Number(m[2]) };
  m = p.match(/^S(?:eason)?\s*(\d+)$/i);
  if (m) return { season: Number(m[1]), episode: null };
  m = p.match(/^E(?:p(?:isode)?)?\.?\s*(\d+)$/i);
  if (m) return { season: 1, episode: Number(m[1]) };
  return null;
}

/** Estimated episodes watched to get from one progress string to the next. */
export function episodesBetween(from: string | undefined, to: string | undefined): number {
  const next = parseProgress(to);
  if (!next) return 0;
  if (next.episode === 0) return 0;
  const prev = parseProgress(from);
  let episodes: number;
  if (!prev) {
    // First sighting ("Not started" → S1 E3): the episodes into this season.
    episodes = next.episode ?? 1;
  } else if (next.season === prev.season) {
    episodes = next.episode !== null && prev.episode !== null ? next.episode - prev.episode : 1;
  } else if (next.season > prev.season) {
    episodes = next.episode ?? 1;
  } else {
    episodes = 1; // went back a season: a rewatch, count one
  }
  return Math.min(MAX_EPISODES_PER_MOVE, Math.max(1, episodes));
}

/**
 * Record a progress move in `watch_log`. Called by every mutation that
 * changes `shows.progress`, including inserts that arrive mid-season.
 */
export async function logProgress(
  ctx: MutationCtx,
  show: { _id?: Id<"shows">; title: string; service: string; watcher?: string },
  from: string | undefined,
  to: string | undefined
) {
  if (to === undefined || to === from) return;
  const episodes = episodesBetween(from, to);
  if (episodes === 0) return;
  await ctx.db.insert("watch_log", {
    title: show.title,
    service: show.service,
    fromProgress: from ?? "",
    toProgress: to,
    timestamp: new Date().toISOString(),
    episodes,
    ...(show.watcher ? { watcher: show.watcher } : {}),
    ...(show._id ? { showId: show._id } : {}),
  });
}
