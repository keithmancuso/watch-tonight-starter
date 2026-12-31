# API key

The Convex server answers nobody it doesn't know. The way in, for the TV app, Apple apps, Mac scripts
and scheduled tasks, is the HTTP API in `convex/http.ts` with `Authorization: Bearer <WT_API_KEY>` (`convex/access.ts`).
Open without it: `/news/captions` and `/weather-video/captions`, because a browser's `<track>` can't send a header.

A new HTTP route uses `withKey`, not `httpAction`. Every other function is `internalQuery`,
`internalMutation` or `internalAction`: a plain `query` or `mutation` can be called by anyone who knows the server's
address.

## Where the key lives

| Place | How |
|---|---|
| Convex | `npx convex env set WT_API_KEY …` |
| Vercel | nowhere: the chat routes pass their caller's key on to Convex, which decides |
| Mac mini | `~/.watch-tonight/api-key`, one line, `chmod 600`. Read by `scripts/wt-curl`, `watch_later.mjs`, `tv-links.mjs`, `tizen/tools/build.sh` |
| TV app | written into the package by `tizen/tools/build.sh` (`js/key.js`, not in git) |
| Apple apps | `xcodebuild … WT_API_KEY="$(cat ~/.watch-tonight/api-key)"`; the app remembers it for later builds |
| Cloud sessions | a network secret for the Convex host that sends the header, so nothing in the session holds the key |

Make one with `openssl rand -hex 32`. To change it, set the new one in every place above. Anyone holding the TV's or
the phone's app package can read the key out of it, so don't hand those out.

## Changing over from no key

`WT_API_ALLOW_NO_KEY=true`, on Convex, lets calls without a key through and logs `no API key: <route>
(<client>)`. Set it with `WT_API_KEY` before the first deploy, move every client over, and remove it once
that line has stopped appearing for a day or two.
