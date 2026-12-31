import type { NextConfig } from "next";

// Show and movie artwork comes from the streaming services and TVMaze, often as 4K originals of several MB.
// The Samsung TV app (tizen/js/util.js, WT.art) fetches it through /_next/image at the size it draws, which
// is what keeps the TV fast. Only these hosts are resized, so the optimizer isn't an open proxy; keep the list
// in step with WT.ART_HOSTS. Artwork URLs don't change in place (new art gets a new URL), so results are kept
// for 31 days to keep Vercel image transformations low.
const artHosts = [
  "static.tvmaze.com",
  "resizing.flixster.com",
  "images.cdn.prd.api.discomax.com",
  "wwwimage-us.pplusstatic.com",
  "image.tmdb.org",
  "media.themoviedb.org",
  "disney.images.edge.bamgrid.com",
  "*.mzstatic.com",
  "**.peacocktv.com",
  "**.nflxso.net",
  "*.nflximg.net",
  "m.media-amazon.com",
  "images-na.ssl-images-amazon.com",
  "i.ytimg.com",
  "*.hulu.com",
  "*.warnermediacdn.com",
  "images.justwatch.com",
  "cdn.nba.com",
];

const nextConfig: NextConfig = {
  // Dog mode on the Samsung TV app streams its footage and voice recordings from public/dog/.
  async headers() {
    const open = [{ key: "Access-Control-Allow-Origin", value: "*" }];
    // public/day/ holds each day's theme (tizen/js/day.js, .claude/skills/day-theme).
    return [{ source: "/dog/:path*", headers: open }, { source: "/day/:path*", headers: open }];
  },
  images: {
    remotePatterns: artHosts.map((hostname) => ({ protocol: "https", hostname })),
    minimumCacheTTL: 60 * 60 * 24 * 31,
    qualities: [75],
  },
};

export default nextConfig;
