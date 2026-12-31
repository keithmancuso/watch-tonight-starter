# Watch Tonight

One list of what you're watching across every streaming service, on a Samsung Frame TV, iPhone, iPad, Mac
and Apple TV. All of them read the same [Convex](https://convex.dev) backend.

This is a cleaned copy of an app built for one household, mostly by talking to Claude. It's here as a starting point,
not a product. It won't run as is, nobody is supporting it, and a lot of it is one person's taste. Take the parts you
like, or point your own coding agent at it and say what you want instead.

## What's in it

| Folder | What |
|---|---|
| `convex/` | The backend: shows, movie prices, news and weather videos, YouTube, and the HTTP API |
| `apple/` | SwiftUI apps for iPhone, iPad, Mac, Vision Pro and Apple TV |
| `tizen/` | The Samsung TV app: plain JavaScript, a remote-driven interface, a WebGL sky, day themes, Dog mode |
| `app/api/`, `lib/`, `public/` | A small Next.js server the apps load from: sports, top 10s, lineups, chat, day themes, the trailer player. There is no web version |
| `scripts/`, `.claude/skills/` | Daily jobs Claude runs: a narrated news video, a weather video, dressing the TV for the day |

## What's not in it

- The scraper that reads each service's Continue Watching row. Shows come in through `POST /add-show` and
  `POST /update-shows` in `convex/http.ts`, so anything can fill the list: by hand, the chat, or a scraper of your own.
- The house tab (locks, camera, heat) and other jobs tied to one house.
- The animal clips for Dog mode. `public/dog/README.md` says what to put there.

The two people in the watcher switch are called Alex and Riley here. The weather tab is about Berkeley, California:
change `PLACE` in `tizen/js/weather.js`, and the view in `tizen/js/bay.js`, which is drawn for that spot.

## Running it

You need Node 20 or newer, a free Convex account, and an Anthropic API key for the chat. First the two servers:

```bash
npm install
npx convex dev            # makes your own backend and writes its address to .env.local
npx convex env set WT_API_KEY "$(openssl rand -hex 32)"
npm run dev               # http://localhost:3010
```

Add `ANTHROPIC_API_KEY` to `.env.local`. The backend answers only calls that carry the key:
[docs/api-key.md](docs/api-key.md) explains who can reach the backend and why.

Then the apps: replace `your-deployment.convex.site` and `tv.example.com` with your own addresses, and
`YOURTEAMID` and `com.example` in `apple/project.yml`. The TV app needs a Samsung developer certificate and a TV in
developer mode: `tizen/tools/build.sh`.

## Good to know

- Some data comes from public pages and unofficial APIs (JustWatch, ESPN, Rotten Tomatoes, YouTube channel pages).
  They change without notice, and their terms are between you and them.
- Service names and logos belong to their owners. This project has nothing to do with any of them.
- Parts adapted from others keep their own licenses next to the code. Everything else is [MIT](LICENSE).
