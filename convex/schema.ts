import { defineSchema, defineTable } from "convex/server";
import { v } from "convex/values";

export default defineSchema({
  shows: defineTable({
    title: v.string(),
    service: v.string(),
    thumbnailUrl: v.string(),
    progress: v.string(),
    hasNewEpisodes: v.boolean(),
    status: v.optional(
      v.union(
        v.literal("watching"),
        v.literal("up_next"),
        v.literal("completed"),
        v.literal("waiting_for_next_season"),
        v.literal("waiting_for_next_episode"),
        v.literal("abandoned"),
        v.literal("not_interested"),
        v.literal("recommended")
      )
    ),
    trailerUrl: v.optional(v.string()),
    appUrl: v.optional(v.string()),
    sortOrder: v.optional(v.number()),
    statusChangedAt: v.optional(v.number()),
    lastProgressAt: v.optional(v.number()),
    nextEpisodeAirDate: v.optional(v.string()),
    nextEpisodeCode: v.optional(v.string()),
    isStarred: v.optional(v.boolean()),
    starredAt: v.optional(v.number()),
    // Critic scores, 0–100: Rotten Tomatoes Tomatometer and Metacritic Metascore.
    // ratingsCheckedAt = last lookup (ms), set even when a score wasn't found.
    rottenTomatoesScore: v.optional(v.number()),
    metacriticScore: v.optional(v.number()),
    ratingsCheckedAt: v.optional(v.number()),
    // Last artwork check by `thumbnails.ts`: the thumbnailUrl it looked at,
    // whether that art is wide enough for a 16:9 tile, and when (ms).
    thumbnailCheck: v.optional(
      v.object({ url: v.string(), wide: v.boolean(), at: v.number() })
    ),
    watcher: v.optional(
      v.union(
        v.literal("together"),
        v.literal("alex"),
        v.literal("riley")
      )
    ),
  })
    .index("by_service", ["service"])
    .index("by_title_and_service", ["title", "service"])
    .index("by_status", ["status"]),

  // One row each time a show's progress moves (scraper or app), written by
  // `watchLog.logProgress` since 2026-11-15 (the services recap that read it
  // was removed on 2026-12-29; the log stays for future analytics).
  // `timestamp` is ISO 8601 so the index sorts by time; `episodes` is the
  // estimated number of episodes the move represents (S1 E3 → S1 E5 = 2).
  watch_log: defineTable({
    title: v.string(),
    service: v.string(),
    fromProgress: v.string(),
    toProgress: v.string(),
    timestamp: v.string(),
    episodes: v.optional(v.number()),
    watcher: v.optional(v.string()),
    showId: v.optional(v.id("shows")),
  })
    .index("by_service", ["service"])
    .index("by_timestamp", ["timestamp"]),

  service_meta: defineTable({
    service: v.string(),
    lastScraped: v.string(),
    status: v.union(v.literal("success"), v.literal("error")),
    error: v.optional(v.string()),
  }).index("by_service", ["service"]),

  // Retired 2026-12-29 with What's New: nothing reads or writes `new_shows` or
  // `pitches` anymore. The tables stay so the stored rows aren't deleted.
  //
  // What's New: raw pool of series seen on Alex's services that aren't on any
  // of his lists. Fed by the Mac Mini scraper (POST /new-shows) and topped up by
  // the daily pitch run. Anything whose title is already in `shows` is hidden at
  // read time, so passing on or queueing a show removes it from the pool.
  new_shows: defineTable({
    title: v.string(),
    normalizedTitle: v.string(),
    service: v.string(),
    thumbnailUrl: v.optional(v.string()),
    appUrl: v.optional(v.string()),
    trailerUrl: v.optional(v.string()),
    synopsis: v.optional(v.string()),
    genres: v.optional(v.array(v.string())),
    year: v.optional(v.number()),
    // Where it was seen, e.g. "netflix: New on Netflix" or "web: Vulture".
    source: v.optional(v.string()),
    rottenTomatoesScore: v.optional(v.number()),
    firstSeenAt: v.number(),
    lastSeenAt: v.number(),
    lastPitchedAt: v.optional(v.number()),
  })
    .index("by_normalizedTitle_and_service", ["normalizedTitle", "service"])
    .index("by_lastSeenAt", ["lastSeenAt"]),

  // What's New: one freshly designed pitch page per day (America/Los_Angeles
  // date). `html` is a self-contained page rendered in a sandboxed frame on
  // web / iOS / Mac / visionOS; tvOS renders `picks` natively with `palette`.
  // Every app shows `picks` as a billboard and `trays` as rows of tiles.
  pitches: defineTable({
    date: v.string(),
    concept: v.string(),
    headline: v.string(),
    html: v.string(),
    palette: v.object({
      background: v.string(),
      foreground: v.string(),
      accent: v.string(),
    }),
    picks: v.array(
      v.object({
        title: v.string(),
        service: v.string(),
        tagline: v.string(),
        pitch: v.string(),
        whyYou: v.string(),
        thumbnailUrl: v.string(),
        appUrl: v.optional(v.string()),
        trailerUrl: v.optional(v.string()),
        details: v.optional(v.string()),
        rottenTomatoesScore: v.optional(v.number()),
      })
    ),
    // Editorial trays under the billboard, Netflix / Apple TV style: themed
    // rows of tiles mixing new shows and the Next list, written by the daily run.
    trays: v.optional(
      v.array(
        v.object({
          title: v.string(),
          blurb: v.optional(v.string()),
          items: v.array(
            v.object({
              title: v.string(),
              service: v.string(),
              thumbnailUrl: v.optional(v.string()),
              appUrl: v.optional(v.string()),
              trailerUrl: v.optional(v.string()),
              note: v.optional(v.string()),
              rottenTomatoesScore: v.optional(v.number()),
            })
          ),
        })
      )
    ),
    createdAt: v.number(),
  }).index("by_date", ["date"]),
  // Movies tab: recent movies tracked from JustWatch (unofficial GraphQL, no
  // key) every 6 hours by `movies.refreshMovies`. The point is the Apple TV
  // rental price: new releases rent for ~$20 (premium VOD) and later drop to
  // $3.99–$5.99. A row remembers whether it was ever seen at a premium price
  // so the tab can say "dropped from $19.99" when it falls to a fair price.
  movies: defineTable({
    jwId: v.string(),
    title: v.string(),
    normalizedTitle: v.string(),
    year: v.optional(v.number()),
    // Theatrical (original) release date, YYYY-MM-DD.
    releaseDate: v.optional(v.string()),
    runtime: v.optional(v.number()),
    synopsis: v.optional(v.string()),
    posterUrl: v.optional(v.string()),
    backdropUrl: v.optional(v.string()),
    imdbScore: v.optional(v.number()),
    rottenTomatoesScore: v.optional(v.number()),
    // Apple TV store (tv.apple.com) page and current HD prices in USD.
    appleUrl: v.optional(v.string()),
    rentPrice: v.optional(v.number()),
    buyPrice: v.optional(v.number()),
    previousRentPrice: v.optional(v.number()),
    priceChangedAt: v.optional(v.number()),
    // Highest premium price seen (rent ≥ $14.99, or buy price while buy-only).
    premiumPrice: v.optional(v.number()),
    premiumSeenAt: v.optional(v.number()),
    // When the rental first reached a fair price; fairDropObserved = we saw it
    // at premium before that (vs. already cheap the first time we looked).
    fairSince: v.optional(v.number()),
    fairDropObserved: v.optional(v.boolean()),
    // Streaming on one of Alex's services (SERVICE_META id), and since when.
    streamingService: v.optional(v.string()),
    streamingUrl: v.optional(v.string()),
    streamingSince: v.optional(v.string()),
    popularityRank: v.optional(v.number()),
    firstSeenAt: v.number(),
    lastSeenAt: v.number(),
    dismissedAt: v.optional(v.number()),
    // YouTube trailer (watch URL), and when we last looked for one.
    trailerUrl: v.optional(v.string()),
    trailerCheckedAt: v.optional(v.number()),
  })
    .index("by_jwId", ["jwId"])
    .index("by_lastSeenAt", ["lastSeenAt"]),

  // Rotten Tomatoes' top 10s for the Movies tab (convex/movieCharts.ts): one row
  // per list, the `movies` rows in rank order, a few spare for hidden ones.
  movie_charts: defineTable({
    chart: v.union(v.literal("streaming"), v.literal("theaters")),
    jwIds: v.array(v.string()),
    checkedAt: v.number(),
  }).index("by_chart", ["chart"]),

  // One row: when the movie prices were last refreshed and whether it worked.
  movie_sync: defineTable({
    checkedAt: v.number(),
    status: v.union(v.literal("success"), v.literal("error")),
    error: v.optional(v.string()),
    count: v.optional(v.number()),
  }),

  // News tab: one narrated video a day about the Daily Top Story (made by the
  // news-video skill). Files live in Convex storage; older days are pruned.
  news_videos: defineTable({
    date: v.string(), // YYYY-MM-DD, America/Los_Angeles
    title: v.string(),
    kicker: v.optional(v.string()),
    summary: v.string(),
    durationSec: v.number(),
    videoId: v.id("_storage"),
    posterId: v.optional(v.id("_storage")),
    captionsId: v.optional(v.id("_storage")),
    sources: v.array(v.object({ name: v.string(), url: v.optional(v.string()) })),
    topStoryUrl: v.optional(v.string()),
    createdAt: v.number(),
  }).index("by_date", ["date"]),

  // News front page (2026-12-31): the day's other top stories under the Top Story video, each a headline,
  // a one-line gist and a designed graphic (rendered by the news-video run; no press photos).
  news_front: defineTable({
    date: v.string(), // YYYY-MM-DD, America/Los_Angeles
    stories: v.array(
      v.object({
        headline: v.string(),
        gist: v.optional(v.string()),
        section: v.string(),
        color: v.optional(v.string()),
        imageId: v.id("_storage"),
        source: v.optional(v.object({ name: v.string(), url: v.optional(v.string()) })),
      }),
    ),
    createdAt: v.number(),
  }).index("by_date", ["date"]),

  // Weather tab: one narrated video a day about Berkeley's weather (weather-video skill).
  weather_videos: defineTable({
    date: v.string(), // YYYY-MM-DD, America/Los_Angeles
    title: v.string(),
    kicker: v.optional(v.string()),
    summary: v.string(),
    durationSec: v.number(),
    videoId: v.id("_storage"),
    posterId: v.optional(v.id("_storage")),
    captionsId: v.optional(v.id("_storage")),
    sources: v.array(v.object({ name: v.string(), url: v.optional(v.string()) })),
    hi: v.optional(v.number()),
    lo: v.optional(v.number()),
    createdAt: v.number(),
  }).index("by_date", ["date"]),

  // YouTube rows on the Samsung TV app. Alex's account is used for his view and
  // Together, Riley's for hers; a row without `account` is Alex's (YoutubeAccount in
  // youtube.ts). Per account: one auth row (Google device sign-in,
  // the refresh token never leaves Convex), the channels it subscribes to
  // (synced daily from the Data API), and their recent long-form uploads
  // (read hourly from each channel's public RSS feed, no API quota).
  youtube_auth: defineTable({
    account: v.optional(v.literal("riley")),
    refreshToken: v.optional(v.string()),
    connectedAt: v.optional(v.number()),
    pendingDeviceCode: v.optional(v.string()),
    pendingUserCode: v.optional(v.string()),
    pendingVerificationUrl: v.optional(v.string()),
    pendingExpiresAt: v.optional(v.number()),
    pendingInterval: v.optional(v.number()),
    subscriptionsSyncedAt: v.optional(v.number()),
    videosRefreshedAt: v.optional(v.number()),
    lastError: v.optional(v.string()),
  }).index("by_account", ["account"]),
  youtube_channels: defineTable({
    account: v.optional(v.literal("riley")),
    channelId: v.string(),
    title: v.string(),
    thumbnailUrl: v.optional(v.string()),
  })
    .index("by_channelId", ["channelId"])
    .index("by_account", ["account"]),
  // Shared by both accounts: a channel both follow is stored once.
  youtube_videos: defineTable({
    videoId: v.string(),
    channelId: v.string(),
    channelTitle: v.string(),
    title: v.string(),
    publishedAt: v.number(),
    thumbnailUrl: v.string(),
    views: v.optional(v.number()),
  })
    .index("by_videoId", ["videoId"])
    .index("by_publishedAt", ["publishedAt"])
    .index("by_channelId", ["channelId"]),
  // The newest of each account's YouTube Watch Later, posted by the Mac Mini (tizen/tools/watch_later.mjs), since
  // YouTube hides that list from every app. One row per account, at most 50 videos, in the page's order (newest first).
  youtube_saved: defineTable({
    account: v.optional(v.literal("riley")),
    syncedAt: v.number(),
    needsSignIn: v.boolean(),
    videos: v.array(
      v.object({
        videoId: v.string(),
        title: v.string(),
        channelTitle: v.string(),
        length: v.optional(v.string()),
        smallPicture: v.optional(v.boolean()),
      }),
    ),
  }).index("by_account", ["account"]),
});
