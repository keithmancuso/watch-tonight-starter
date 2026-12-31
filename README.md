# Watch Tonight

Streaming apps all have the same problem: each one only knows about itself. You're four episodes into something, but was
that on Max or Peacock? The new season came out, and the app you didn't open is the only one that knows. No service is
ever going to fix this, because each one wants to be the only one you open.

Watch Tonight puts everything you're watching, across every service, in one list. Pick a show and it opens in the app
it belongs to.

And it knows you don't always watch alone. **Together mode** is the other thing no streaming app gives you: a list for
the two of you, next to one for each of you. The show you're watching as a couple keeps its place on the Together list,
your own shows stay on yours, and "what are we watching tonight" has an answer. (It keeps track of what you watch
together. It doesn't sync two screens in two places.)

## How it works

1. **An agent checks your services.** You sign in to them in a browser, once. Every day an AI agent opens that browser,
   looks at Continue Watching and your saved list on each service, and notes what changed.
2. **It updates one shared list.** Shows, episodes, what's new, what's next, and who's watching live in one small
   database that you own.
3. **Your screens read that list.** Here that's a Samsung Frame TV, iPhone, iPad and Mac, but the list doesn't care.

The services have no public way to ask what you're watching. An agent that can use a browser doesn't need one: it reads
the page like you do, and when the page gets redesigned it usually copes.

**[The daily check](docs/daily-check.md)** is the part to read first. It has the agent's instructions and how to set
them up. With that and the database you have the core of this. The rest is how you like to look at it.

## What this is

A cleaned copy of an app built for one household, mostly by talking to Claude. It's a starting point, not a product. It
won't run as is, nobody is supporting it, and a lot of it is one person's taste. Take the parts you like, or point your
own coding agent at it and say what you want instead.

## What's in it

| Folder | What |
|---|---|
| `docs/daily-check.md` | What the agent does every day, and how to schedule it |
| `convex/` | The backend: shows, movie prices, news and weather videos, YouTube, and the HTTP API |
| `apple/` | SwiftUI apps for iPhone, iPad, Mac, Vision Pro and Apple TV |
| `tizen/` | The Samsung TV app: plain JavaScript, a remote-driven interface, a WebGL sky, day themes, Dog mode |
| `app/api/`, `lib/`, `public/` | A small Next.js server the apps load from: sports, top 10s, lineups, chat, day themes, the trailer player. There is no web version |
| `scripts/`, `.claude/skills/` | Daily jobs Claude runs: a narrated news video, a weather video, dressing the TV for the day |

## What's not in it

- The household's own version of the daily check, with its notes on each site and its sign-in helpers. The rules it
  follows are in [docs/daily-check.md](docs/daily-check.md).
- The house tab (locks, camera, heat) and other jobs tied to one house.
- The animal clips for Dog mode. `public/dog/README.md` says what to put there.

The two people in the watcher switch are called Alex and Riley here. The weather tab is about Berkeley, California:
change `PLACE` in `tizen/js/weather.js`, and the view in `tizen/js/bay.js`, which is drawn for that spot.

## Make it yours

The idea is the agent, the list and a screen. Every piece can be swapped.

**The database.** This one uses [Convex](https://convex.dev). The list is one table (`shows` in `convex/schema.ts`) and
three calls do nearly all the work: read the shows, add one, update some. Postgres, SQLite, a spreadsheet or a JSON
file would do. Keep those calls the same and the apps won't notice.

**The agent.** Anything that can use a signed-in browser and follow written instructions. You can also skip it and add
shows by hand or in the chat. It's just less fun.

**The people.** Two here, plus together. Roommates, kids or a different two are a change to the `watcher` values, which
the backend, both apps and the chat share.

**The TV.** The ideas move to any TV that lets you install your own app: Apple TV (there's a SwiftUI version in
`apple/`, no longer used here but it's all there), Google TV, Fire TV, LG. What changes most is how you open a show in
another app, and each platform has its own rules for that. On Samsung there are three ways to build it:

| | Good for | The catch |
|---|---|---|
| **Web** (what `tizen/` is) | Fastest to change, and you can work on it in a desktop browser. Coding agents know it well | Animation takes care: a TV's chip is slow, and big moves drop frames |
| **[Flutter](https://github.com/flutter-tizen/flutter-tizen)** | One codebase that can also go to phones and other TVs. In a quick test on one Frame it had shorter freezes | It didn't hold 60 frames a second there either, and web video such as YouTube's player needs a web view |
| **[NUI](https://docs.tizen.org/application/dotnet/)** (C#) | Samsung's own native toolkit, closest to the TV | Tizen only, with fewer examples to learn from. Not tried here |

Start with web unless you have a reason not to.

**Everything else.** Sports, movies, news, weather and Dog mode are there because this household wanted them. Delete
what you don't.

## Running it

You need Node 20 or newer, a free Convex account, and an Anthropic API key for the chat. First the two servers:

```bash
npm install
npx convex dev --once     # makes your own backend and writes its address to .env.local
mkdir -p ~/.watch-tonight && openssl rand -hex 32 > ~/.watch-tonight/api-key && chmod 600 ~/.watch-tonight/api-key
npx convex env set WT_API_KEY "$(cat ~/.watch-tonight/api-key)"
npm run dev               # http://localhost:3010
```

Add `ANTHROPIC_API_KEY` to `.env.local`. The backend answers only calls that carry the key:
[docs/api-key.md](docs/api-key.md) explains who can reach the backend and why.

Next, [the daily check](docs/daily-check.md), so there's something on the list.

Then the apps: replace `your-deployment.convex.site` and `tv.example.com` with your own addresses, and
`YOURTEAMID` and `com.example` in `apple/project.yml`. The TV app needs a Samsung developer certificate and a TV in
developer mode: `tizen/tools/build.sh`.

## Good to know

- Some data comes from public pages and unofficial APIs (JustWatch, ESPN, Rotten Tomatoes, YouTube channel pages).
  They change without notice, and their terms are between you and them.
- Service names and logos belong to their owners. This project has nothing to do with any of them.
- Parts adapted from others keep their own licenses next to the code. Everything else is [MIT](LICENSE).
