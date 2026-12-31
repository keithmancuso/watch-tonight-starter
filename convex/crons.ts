import { cronJobs } from "convex/server";
import { internal } from "./_generated/api";

const crons = cronJobs();

// Look up announced premiere dates for Waiting for Next Season shows.
crons.interval("refresh return dates", { hours: 12 }, internal.returnDates.refreshReturnDates, {});

// Apple TV store prices and streaming arrivals for the Movies tab.
crons.interval("refresh movie prices", { hours: 6 }, internal.movies.refreshMovies, {});

// Rotten Tomatoes' top 10s (streaming, in theaters) and YouTube trailers for the Movies tab.
crons.interval("refresh movie top 10s", { hours: 6 }, internal.movieCharts.refresh, {});

// Swap portrait/banner thumbnails for wide art (new ones are also checked on arrival).
crons.daily("fix show thumbnails", { hourUTC: 11, minuteUTC: 15 }, internal.thumbnails.sweep, {});

// YouTube row: subscriptions once a day, new uploads from their RSS feeds every hour.
crons.daily("sync youtube subscriptions", { hourUTC: 10, minuteUTC: 40 }, internal.youtube.syncSubscriptions, {});
crons.interval("refresh youtube videos", { hours: 1 }, internal.youtube.refreshVideos, {});

export default crons;
