---
name: news-video
description: Daily News run - turn today's Top Story into a fact-checked, narrated, animated 1080p video, plus a visual front page of the day's other top stories, and publish both to the News tab
allowed-tools: Bash, Read, Write, Edit, WebSearch, WebFetch
---

# News: the daily Top Story video

Every morning the "Daily Top Story" task (another project) publishes a short, silent, portrait animation
about the day's biggest story to the public repo `your-name/top-story` (`latest.html`, archived in
`stories/<YYYY-MM-DD>-<slug>.html`). This run turns **that same story** into a fully produced 16:9 video
with narration for the Watch Tonight News tab, which plays it on web, iPhone, iPad, Mac, visionOS, Apple TV
and the Samsung Frame TV.

The bar: accurate first, then as visual and compelling as you can make it. It should feel like a good
broadcast explainer, not a slideshow.

API: `scripts/wt-curl /path`, which adds the server's address and the API key (run from the repo root). Tools live in `scripts/news-video/`.

## 1. Setup and the story

```bash
cd scripts/news-video && ./setup.sh           # map libs, Kokoro voice model, fonts (~30 s)
git clone -q --depth 1 https://github.com/your-name/top-story.git /tmp/ts
ls /tmp/ts/stories | tail -3
scripts/wt-curl "/news?limit=3" | jq -r '.videos[] | "\(.date) \(.title)"'
```

- Today's date is America/Los_Angeles. The newest file in `stories/` should be today's (Top Story lands
  around 4:10 AM PT). If it isn't there yet, wait in 5-minute steps for up to 45 minutes. If it never
  arrives, stop and say so; do not make a video about a different story.
- If `/news` already has a video for today's date with the same title, stop: it's done.
- Read the story HTML for its title, kicker, numbers, places, quotes and the sources line.

## 2. Fact sheet (the part that matters most)

The Top Story file is a starting point, not a source. Re-report the story:

- Read the outlets it cites plus at least two more major outlets (AP via PBS, Reuters via others, Al
  Jazeera, BBC, NPR, the Guardian, and specialist outlets for the beat). `apnews.com` can't be fetched;
  PBS NewsHour carries AP stories.
- Build a fact sheet in `work/facts.md`: every number, name, place, date and quote, with which article
  says it. Quotes verbatim. Flag disagreements between outlets.
- Rules: only state what at least one solid outlet reports, and attribute anything contested ("Ukraine's
  president says..."). When outlets disagree on a number, use the more conservative one or attribute both.
  Never invent a quote, a figure, a location or a motive. Prefer facts confirmed by two outlets. Things
  that are still unknown are said as unknown ("Moscow had no immediate comment").
- Get coordinates for every place you put on a map (Nominatim:
  `curl -s -A news-video "https://nominatim.openstreetmap.org/search?format=json&limit=1&q=<place>"`).

## 3. Script

Write `work/script.json` (see `examples/2026-11-20-over-the-line.script.json`): `date`, `title` (the Top
Story's title), `kicker`, `voice` (`am_michael` default), `scenes[]` each with `id` and `lines[]` of
`{ text, say }`, plus `sources`. Last scene is `{ "id": "end", "lines": [] }`.

- **Under a minute, total**: 45 to 55 seconds of narration, about 110 to 140 words,
  so the finished video including the end card stays at 60 seconds or less. Four or five scenes: cold
  open, the core event, the one piece of context that matters, reactions or what's next. One idea per
  line. Cut detail before you speed up the voice; check `timed.json` and trim lines until it fits.
- `text` is the caption (correct spelling, numerals). `say` is what the voice reads: spell numbers and
  acronyms the way they should sound ("K H one-oh-one", "twenty twenty-five") and respell hard names
  phonetically ("Novy Lipovyets", "Mowoditch"). Check: transcribe a couple of tricky lines (below).
- Plain broadcast English, active voice, no adjectives the facts don't earn, no editorializing.

```bash
.cache/venv/bin/python tts.py work/script.json work/audio      # writes work/audio/timed.json
```

## 4. Composition

Copy `examples/2026-11-20-over-the-line.mjs` to `work/build.mjs` and rebuild its scenes for today's
story. Keep the machinery (timeline from `timed.json`, `window.__video = { duration, seek }`, camera,
inline fonts, end card with sources and "Written, animated and narrated by Claude · synthetic voice"),
and design everything else for this story:

- Every narrated line gets a visual beat that lands on its words (use `L(scene, i).start`).
- Real geography whenever place matters (`buildGeo` projects Natural Earth countries; pick `fit`,
  `rotateLon` and camera boxes for the region). Numbers become counters, dot grids or bars at true
  proportion; quotes become cards with the speaker and role; timelines become stamps or calendars.
- Motion all the time: camera drift and moves between scenes, staggered reveals, nothing static for
  more than about three seconds. Words on screen stay short; the voice carries the sentences.
- Keep the top 120px free of text: no "The Top Story" label or date up there. On the Frame the video plays full screen
  behind the TV's menu, which sits there under a light fade, so any words show through between the icons.
- 1920x1080, safe margins 72px. Labels readable on a TV at 10 feet (22px minimum, most 28px+).
- Set `window.__video.poster` to a strong frame time (title + map).

```bash
node work/build.mjs work/audio/timed.json "$PWD/work/video.html"
node shots.mjs work/video.html work/shots          # 11 frames across the timeline (or pass times)
```

Look at the frames. Fix overlaps, empty frames, unreadable labels and anything that drifts off screen
before rendering. Then render (about 7 minutes on 4 cores):

```bash
node render.mjs work/video.html work/out.mp4 30
```

It writes `work/out.mp4` (H.264 + AAC + English mov_text subtitles), `work/out.poster.jpg` and
`work/out.vtt`. Pull 6 frames with ffmpeg and look at them once more.

## 5. Publish

Write `work/meta.json`: `{ date, title, kicker, summary, sources: [{ name, url }], topStoryUrl }`.
`summary` is two plain sentences. `topStoryUrl` is the raw GitHub URL of the story file.

```bash
./publish.sh work/out.mp4 work/meta.json
```

Then confirm `GET /news` returns today's date and the `videoUrl` answers `curl -sI` with 200.

## 6. Front page (the day's other top stories)

Under the video, the Frame's News tab shows a newspaper-style front page: twelve more of the day's top stories, each a
designed graphic, a section label, a short headline and a one-line gist. Alex watches this from the couch and will
not read articles on the TV (2026-12-31), so it is pictures first and as few words as possible. Same run, no
separate schedule; do it after the video is published so a slow step here never holds up the video.

```bash
node front/headlines.mjs 30 > work/headlines.json     # newest items from BBC, Guardian, PBS, CBS, Al Jazeera, NYT, WaPo
```

- **Pick nine** stories from the candidates, not counting today's Top Story (the video already covers it). Lead
  with the biggest news, then mix: world, US, business, tech/AI, science or climate, one sports or culture story
  when there is a good one. English-language stories. Prefer stories carried by two or more outlets; skip
  live-blogs, opinion, explainers, quizzes, "best of 2026" lists, local UK/Australian items and crime stories with
  no wider stakes. Story 1 is the lead (big card), 2 and 3 sit beside it.
- **Then add at least three international stories**, as stories 4 to 6, so they fill the row under
  the lead: section `World`, set outside the US and not mainly about something the US did. They are on top of whatever
  world news made the nine, so the page has twelve (the most the server takes). Spread them over different regions.
- **Words:** `headline` 4 to 9 words, plain and factual, sentence case, no clickbait (it is your own headline, not
  the outlet's). `gist` is one sentence of at most 12 words that adds the one fact the headline lacks. Every
  number, name and claim must be in the outlet's text; read the article (or the RSS summary plus one more outlet)
  before you put a number on a card. When outlets disagree, leave the number out or attribute it.
- `section`: one of World, US, Politics, Business, Tech, Science, Climate, Weather, Health, Sports, Culture, Space,
  Crime, Media (each has its own colour). `source`: `{ name, url }` of the article you used.
- **Visual** (`front/cards.mjs` draws it; no photos, the TV sets the headline itself, so graphics carry almost no text):
  - `globe` when place matters: `{ type: "globe", lon, lat, highlight: ["Ukraine"], label: "Kyiv", zoom }` (Natural
    Earth country names; zoom 2.6 default for a mid-size country, 1 for a whole hemisphere, 5+ for a small one).
  - `stat` when one number is the story: `{ type: "stat", value: "75,000", label: "killed in Gaza", trend }`.
  - `bars` for a comparison or score at true proportion: `{ type: "bars", items: [{ label, value, display }], unit }`.
  - `icon` otherwise: `{ type: "icon", icon: "<lucide name>", second: "<lucide name>" }` (names from
    `node_modules/lucide-static/icons/`, e.g. cloud-rain-wind, shield-alert, landmark, gavel, rocket, trending-up).
  Vary them: no more than five icons on a page, and not the same icon twice.
- Write `work/front.json` (`{ date, stories: [{ section, headline, gist, visual, source }] }`, see
  `examples/2026-12-30.front.json`), then render, look at the contact sheet, fix anything that reads badly
  (a tiny highlighted country, a number that overflows), and publish:

```bash
node front/cards.mjs work/front.json work/front      # work/front/01.jpg ... and work/front/sheet.jpg
front/publish.sh work/front.json work/front
```

## 7. Report

Finish with: the title, runtime, the two-sentence summary, the sources, anything you left out because
outlets disagreed, the frame you'd show as a thumbnail, and the twelve front-page headlines (attach `work/front/sheet.jpg`). If the render ran over 60 seconds, cut and re-render before publishing. Do not change app code, open PRs, or touch
show data.

## Checking the voice

```bash
.cache/venv/bin/pip install -q faster-whisper
.cache/venv/bin/python - <<'EOF'
from faster_whisper import WhisperModel; import soundfile as sf, numpy as np
m = WhisperModel("base.en", device="cpu", compute_type="int8")
for f in ["s2_1", "s2_2"]:
    a, sr = sf.read(f"work/audio/{f}.wav", dtype="float32")
    a = np.interp(np.arange(0, len(a), sr / 16000), np.arange(len(a)), a).astype("float32")
    print(f, " ".join(s.text for s in m.transcribe(a)[0]))
EOF
```
