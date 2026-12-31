---
name: weather-video
description: Daily Weather run - turn today's Berkeley forecast into a short narrated, animated 1080p video and publish it to the Weather tab
allowed-tools: Bash, Read, Write, Edit, WebFetch
---

# Weather: the daily Berkeley video

Alex (2026-12-30) wants the Weather tab on the Frame TV to open on a fresh video every day about what to expect
in the weather, "always fresh and interesting and a little bit more custom". **Berkeley only.** The tab plays it
muted beside the live numbers; OK plays it with sound.

The pictures are a fixed, data-driven template (`scripts/weather-video/build.mjs` + `client.js`), so every number
on screen comes straight from the forecast. Your job each day is the story: what matters about today, said
plainly, in a voice a person would use.

API: `scripts/wt-curl /path`, which adds the server's address and the API key (run from the repo root). Voice, render and fonts are shared with the News
video (`scripts/news-video/`).

## 1. Setup and data

```bash
cd scripts/news-video && ./setup.sh && cd ../weather-video   # Kokoro voice, fonts (~30 s, idempotent)
mkdir -p work && node fetch.mjs > work/wx.json               # today in America/Los_Angeles
scripts/wt-curl "/weather-video?limit=1" | jq '.latest | {date,title}'
```

If `/weather-video` already has today's date, stop: it's done.

`wx.json` has Open-Meteo's hours for today (0-23, then tomorrow to 6 AM), today's and yesterday's totals, the
day's max US AQI, the National Weather Service point forecast (`nws`) and the Bay Area office's Area Forecast
Discussion (`afd`). Read all of it, the AFD's KEY MESSAGES first: advisories, flooding, heat, wind, thunderstorm
chances and timing live there.

## 2. Script

Write `work/script.json` (see `examples/2026-12-31-showers-then-a-window.script.json`): `date`, `title`,
`voice` (`af_heart`), `scenes[]` each with `id`, `visual`, `lines[]` of `{ text, say }`, optional `callout`
(three to five words shown big), `range` ([h0, h1], curve only: the hours the cursor sweeps), `hour` (rain or
wind: the hour to point at), and `sources`. The last scene is `{ "id": "end", "visual": "end", "lines": [] }`.

Visuals: `title` (always first), `curve`, `rain`, `wind`, `sun`, `fog`, `compare`, `tonight`, `end`. Pick four
or five that fit the day; don't run the same lineup every day. A dry calm day might be title, compare, curve,
sun, tonight. A storm day leans on rain and wind. Use `fog` when the morning is grey or foggy, `compare` when
today is notably warmer or colder than yesterday.

- **30 to 40 seconds of narration**, about 70 to 100 words; the whole video under 45 seconds.
- Lead with what changes plans: rain timing, wind, heat, an advisory, a nice afternoon. Then temperatures. End
  with tonight and anything coming tomorrow morning.
- Numbers you say must match what's on screen, so take temperatures, rain chances, totals and wind from
  `wx.json` (Open-Meteo). Use the NWS text for the story: timing, hazards, advisories, thunderstorm chances,
  and say "the Weather Service" when it's theirs. When the two disagree on timing, hedge ("could").
- Open-Meteo's daily weather code can be a one-hour blip (snow at 46°); trust the hours and the NWS.
- Title: two to five words, specific to today ("Showers, Then a Window"), never "Today's Weather".
- `text` is the caption (numerals). `say` spells numbers the way they're spoken ("fifty-three").
- Plain, warm, a little wry is fine. No filler ("Good morning, Berkeley!"), no exclamation marks.

```bash
../news-video/.cache/venv/bin/python ../news-video/tts.py work/script.json work/audio
node build.mjs work/wx.json work/audio/timed.json "$PWD/work/video.html"
node ../news-video/shots.mjs work/video.html work/shots
```

Look at the frames. If the cursor reading, callouts or labels collide, adjust the script (range, hour, callout
length) before touching the template. Then render (about 40 s):

```bash
node ../news-video/render.mjs work/video.html work/out.mp4 30
```

## 3. Publish

Write `work/meta.json`: `{ date, title, summary, sources, hi, lo }` (`summary` is one plain sentence; `hi`/`lo`
rounded from `wx.json`).

```bash
./publish.sh work/out.mp4 work/meta.json
```

Confirm `GET /weather-video` returns today's date and the `videoUrl` answers 200.

## 4. Report

Finish with the title, runtime, the script's words, and anything the NWS and Open-Meteo disagreed on. Do not
change app code, open PRs, or touch show data.
