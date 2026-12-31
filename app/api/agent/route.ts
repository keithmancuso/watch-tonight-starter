import { anthropic } from "@ai-sdk/anthropic";
import { streamText, convertToModelMessages, tool, stepCountIs } from "ai";
import type { FunctionReturnType } from "convex/server";
import { z } from "zod";
import type { internal } from "@/convex/_generated/api";
import { convexAPI, refuseStrangers } from "@/lib/apiAccess";

export const maxDuration = 60;

const STATUS_VALUES = [
  "watching",
  "up_next",
  "completed",
  "waiting_for_next_season",
  "abandoned",
  "not_interested",
  "recommended",
] as const;

const WATCHER_VALUES = ["together", "alex", "riley"] as const;

type Shows = FunctionReturnType<typeof internal.shows.listAllForApi>;
type Movies = FunctionReturnType<typeof internal.movies.listForApi>;
type ServiceMeta = FunctionReturnType<typeof internal.shows.listServiceMetaForApi>;

// Sent by the Apple TV's Ask Claude bar: which screen it is on and which tile was highlighted when the bar
// opened, so "this one" resolves. Strings are trimmed and capped; anything else is ignored.
type TVContext = { screen?: string; kind?: "show" | "movie"; title?: string; service?: string; jwId?: string };

function parseTVContext(raw: unknown): TVContext | null {
  if (!raw || typeof raw !== "object") return null;
  const r = raw as Record<string, unknown>;
  const str = (x: unknown) => (typeof x === "string" && x.trim() ? x.trim().slice(0, 200) : undefined);
  const kind = r.kind === "show" || r.kind === "movie" ? r.kind : undefined;
  return { screen: str(r.screen), kind, title: str(r.title), service: str(r.service), jwId: str(r.jwId) };
}

function tvPrompt(tv: TVContext) {
  const focus =
    tv.kind && tv.title
      ? `The highlighted ${tv.kind} is "${tv.title}"${tv.service ? ` (service: ${tv.service})` : ""}${
          tv.jwId ? ` [movie jwId ${tv.jwId}]` : ""
        }. "This", "this one", "it" and "that show/movie" mean it unless the user names something else.`
      : "Nothing specific is highlighted.";
  return `

You are being used from the Apple TV app while the user browses with the Siri Remote and dictates. They are on the ${
    tv.screen ?? "unknown"
  } screen. ${focus}
Dictation can mishear titles: match to the closest show or movie on their lists before giving up.
Act right away without asking for confirmation, unless the request is truly ambiguous. Reply in one or two short plain sentences (no Markdown, no lists), because the reply appears in a small bar at the bottom of the TV.`;
}

export async function POST(req: Request) {
  const refused = await refuseStrangers(req);
  if (refused) return refused;
  const body = await req.json();
  const { messages } = body;
  const tv = parseTVContext(body.tvContext);

  const systemPrompt = `You are the Watch Tonight assistant — a helpful, concise companion for managing a personal TV show watchlist.

You have full access to the user's show database via tools. You can:
- list every show, search by title, and inspect any show's status, progress, service, and watcher assignment
- change a show's status (watching, up_next, completed, waiting_for_next_season, abandoned, not_interested, recommended)
- change who is watching a show (together, alex, riley)
- star up to 2 Watching or Up Next shows per watcher so they stay at the top
- add new shows the user wants to track or that you want to recommend
- update a show's progress text and "new episodes" flag
- set or clear the return date of a show that is waiting for its next season
- check when each streaming service was last scraped

Status meanings:
- watching: currently being watched
- up_next: queued, will start soon
- waiting_for_next_season: finished current season, waiting for the next
- completed: finished the entire series
- abandoned: started but stopped, won't return
- not_interested: declined, don't show again
- recommended: new suggestion the user has not yet triaged

Watcher meanings:
- together: Alex and Riley watch this one together
- alex: Alex watches alone
- riley: Riley watches alone

Be conversational and concise. Before making changes, briefly explain what you're going to do. After making changes, confirm what changed in one short sentence. When the user asks an open question ("what should I watch?"), use list_shows to look at their actual watchlist before answering. Use web_search for facts about shows, cast, episodes, or recommendations from outside the database.

The current date is ${new Date().toISOString().split("T")[0]}.${tv ? tvPrompt(tv) : ""}`;

  const tools = {
    list_shows: tool({
      description:
        "List shows from the database, optionally filtered by status, service, or watcher. Returns title, service, status, progress, watcher, isStarred, hasNewEpisodes, and nextEpisodeAirDate (next episode or, for waiting_for_next_season, the return date) for each show. Use this before answering questions about what's on the user's list.",
      inputSchema: z.object({
        status: z
          .enum(STATUS_VALUES)
          .optional()
          .describe("Filter to one status. Omit to include all statuses."),
        service: z
          .string()
          .optional()
          .describe(
            "Filter to one service id (netflix, max, disney, peacock, paramount, prime, appletv, starz). Omit for all services."
          ),
        watcher: z
          .enum(WATCHER_VALUES)
          .optional()
          .describe("Filter to one watcher. Omit for all."),
      }),
      execute: async ({ status, service, watcher }) => {
        const all = await convexAPI<Shows>(req, "/shows");
        const filtered = all.filter((s) => {
          if (status && (s.status ?? "watching") !== status) return false;
          if (service && s.service !== service) return false;
          if (watcher && (s.watcher ?? "together") !== watcher) return false;
          return true;
        });
        return filtered.map((s) => ({
          title: s.title,
          service: s.service,
          status: s.status ?? "watching",
          progress: s.progress,
          watcher: s.watcher ?? "together",
          isStarred: s.isStarred === true,
          hasNewEpisodes: s.hasNewEpisodes,
          nextEpisodeAirDate: s.nextEpisodeAirDate,
        }));
      },
    }),

    search_shows: tool({
      description:
        "Find shows whose title contains the given query (case-insensitive). Use this to locate a show before updating it.",
      inputSchema: z.object({
        query: z.string().describe("Substring to match against show titles"),
      }),
      execute: async ({ query }) => {
        const all = await convexAPI<Shows>(req, "/shows");
        const q = query.toLowerCase();
        return all
          .filter((s) => s.title.toLowerCase().includes(q))
          .map((s) => ({
            title: s.title,
            service: s.service,
            status: s.status ?? "watching",
            progress: s.progress,
            watcher: s.watcher ?? "together",
            isStarred: s.isStarred === true,
          }));
      },
    }),

    set_show_status: tool({
      description:
        "Change a show's status. Identified by exact title and service. Use search_shows first if unsure.",
      inputSchema: z.object({
        title: z.string(),
        service: z.string().describe("Service id (e.g., netflix, max)"),
        status: z.enum(STATUS_VALUES),
      }),
      execute: async ({ title, service, status }) => {
        await convexAPI(req, "/update-shows", {
          patches: [{ title, service, status }],
        });
        return { ok: true, title, service, status };
      },
    }),

    set_show_watcher: tool({
      description:
        "Change who is watching a show. Identified by exact title and service.",
      inputSchema: z.object({
        title: z.string(),
        service: z.string(),
        watcher: z.enum(WATCHER_VALUES),
      }),
      execute: async ({ title, service, watcher }) => {
        await convexAPI(req, "/update-shows", {
          patches: [{ title, service, watcher }],
        });
        return { ok: true, title, service, watcher };
      },
    }),

    set_show_starred: tool({
      description:
        "Star or unstar a Watching or Up Next show. Starred shows sort to the top. Each watcher can have at most 2 starred shows.",
      inputSchema: z.object({
        title: z.string(),
        service: z.string(),
        isStarred: z.boolean(),
      }),
      execute: async ({ title, service, isStarred }) => {
        await convexAPI(req, "/update-shows", {
          patches: [{ title, service, isStarred }],
        });
        return { ok: true, title, service, isStarred };
      },
    }),

    update_show_progress: tool({
      description:
        "Update the progress text and/or hasNewEpisodes flag on an existing show.",
      inputSchema: z.object({
        title: z.string(),
        service: z.string(),
        progress: z.string().optional(),
        hasNewEpisodes: z.boolean().optional(),
      }),
      execute: async ({ title, service, progress, hasNewEpisodes }) => {
        await convexAPI(req, "/update-shows", {
          patches: [{ title, service, progress, hasNewEpisodes }],
        });
        return { ok: true, title, service, progress, hasNewEpisodes };
      },
    }),

    set_return_date: tool({
      description:
        "Set or clear the date a waiting_for_next_season show returns (its next season premiere). The Next tab sorts waiting shows soonest first. Only set a date that has been announced; use web_search to confirm it first if the user did not give one.",
      inputSchema: z.object({
        title: z.string(),
        service: z.string(),
        returnDate: z
          .string()
          .regex(/^\d{4}-\d{2}-\d{2}$/)
          .nullable()
          .describe("Premiere date as YYYY-MM-DD, or null to clear it"),
        episodeCode: z.string().optional().describe('Premiere episode, e.g. "S3 E1"'),
      }),
      execute: async ({ title, service, returnDate, episodeCode }) => {
        await convexAPI(req, "/update-shows", {
          patches: [
            {
              title,
              service,
              nextEpisodeAirDate: returnDate ?? "",
              nextEpisodeCode: returnDate ? episodeCode ?? "" : "",
            },
          ],
        });
        return { ok: true, title, service, returnDate };
      },
    }),

    add_show: tool({
      description:
        "Add a new show to the database. If a show with the same title and service already exists, its fields are updated instead. Use status 'recommended' for suggestions the user hasn't triaged yet.",
      inputSchema: z.object({
        title: z.string(),
        service: z
          .string()
          .describe(
            "Service id where the show streams (netflix, max, disney, peacock, paramount, prime, appletv, starz, recommendations)"
          ),
        status: z.enum(STATUS_VALUES).optional(),
        watcher: z.enum(WATCHER_VALUES).optional(),
        progress: z.string().optional(),
        thumbnailUrl: z.string().optional(),
        trailerUrl: z.string().optional(),
        appUrl: z.string().optional(),
      }),
      execute: async (args) => {
        const { id } = await convexAPI<{ id: string }>(req, "/add-show", args);
        return { ok: true, id, title: args.title, service: args.service };
      },
    }),

    list_movies: tool({
      description:
        "List the movies on the Movies tab (Worth renting, New on your services, Still premium) with jwId, title, year, price state and streaming service. Use it to find a movie before hiding it.",
      inputSchema: z.object({}),
      execute: async () => {
        const data = await convexAPI<Movies>(req, "/movies");
        const pick = (section: string, rows: typeof data.worthRenting) =>
          rows.map((m) => ({
            section,
            jwId: m.jwId,
            title: m.title,
            year: m.year,
            rentPrice: m.rentPrice,
            priceState: m.priceState,
            streamingService: m.streamingService,
          }));
        return [
          ...pick("worth_renting", data.worthRenting),
          ...pick("new_on_services", data.streaming),
          ...pick("still_premium", data.premium),
        ];
      },
    }),

    hide_movie: tool({
      description:
        "Hide a movie from the Movies tab (\"Not for me\"), or bring it back with hidden=false. Needs the movie's jwId from list_movies or the TV's highlighted movie.",
      inputSchema: z.object({
        jwId: z.string(),
        title: z.string().describe("The movie's title, for the confirmation"),
        hidden: z.boolean().optional().describe("false un-hides it. Defaults to true."),
      }),
      execute: async ({ jwId, title, hidden }) => {
        await convexAPI(req, "/movies/dismiss", { jwId, dismissed: hidden !== false });
        return { ok: true, title, hidden: hidden !== false };
      },
    }),

    get_service_meta: tool({
      description:
        "Get the last scrape timestamp and status for each streaming service. Useful when the user asks why a show hasn't updated.",
      inputSchema: z.object({}),
      execute: async () => {
        return await convexAPI<ServiceMeta>(req, "/service-meta");
      },
    }),
  };

  const result = streamText({
    model: anthropic("claude-opus-5"),
    system: systemPrompt,
    messages: await convertToModelMessages(messages),
    tools: {
      ...tools,
      web_search: anthropic.tools.webSearch_20250305(),
    },
    stopWhen: stepCountIs(10),
  });

  return result.toUIMessageStreamResponse({
    sendSources: true,
  });
}
