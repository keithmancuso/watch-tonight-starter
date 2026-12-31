---
name: day-theme
description: Daily run - decide what today and the next two days are (a holiday, a season, something that happened on this date) and dress the Frame TV app for them
allowed-tools: Bash, Read, Write, Edit, WebSearch, WebFetch
---

# Day themes

Alex (2026-12-31): "whatever it happens to be that day, we theme it that day. I think it's sort of like the Google
Doodle. So every day there's like a custom thing based on whatever the national holiday is or some special fact in
history about that day, and we incorporate that into the look and feel." And: "Not over the top, but something nice."

The TV reads `public/day/days.json` from the website and shows the entry for today's Pacific date (`tizen/js/day.js`).
You write entries and their pictures. **No app code changes, no Convex, no TV install.**

## 1. What is missing

Pull main. Today, tomorrow and the day after (America/Los_Angeles) should each have an entry in `days.json`. Write only
the missing ones, so a missed run is never noticed. Leave existing entries alone unless one is wrong. Read
`docs/day-themes.md` first and don't repeat a fact, or a picture idea from the last 30 days.

## 2. Decide the day

- **`level: "theme"`**: the whole app picks up an accent color and a sprinkling along its top edge. For days people in
  Berkeley actually feel: national and widely kept holidays (New Year's, Lunar New Year, Valentine's, St. Patrick's,
  Pride, Juneteenth, July 4, Halloween, Diwali, Thanksgiving, Hanukkah, Christmas), the first day of a season, and
  the Christmas season (from the day after Thanksgiving to December 26: keep one look going, with a new slide each day).
  Outside a season, about one to four days a month. If you're unsure, it's a note.
- **`level: "note"`**: every other day. Only the mark by the date and the hero slide; the app's look stays its own.
  Pick one specific thing that happened on this exact date. Favor film, TV, music, sports, space, science, California
  and the Bay Area, inventions. Prefer round anniversaries. It should be something you'd tell someone on the sofa.

Skip tragedies as decoration: no accident, attack or death gets a doodle. On a solemn day (Memorial Day, September 11)
use a quiet note, plain and respectful, no motif. Never "National Donut Day" marketing days.

**Check every fact against two solid sources** with a search, the date included; the date is what is most often wrong. If
sources disagree on a number, leave the number out. No fact from memory alone.

## 3. Write the entry

```json
"2027-02-14": {
  "name": "Valentine's Day",
  "level": "theme",
  "accent": "#ffb3c1",
  "color": { "h": 345, "s": 0.4 },
  "band": ["/day/2027-02-14/band-1.svg", "/day/2027-02-14/band-2.svg", "/day/2027-02-14/band-3.svg"],
  "mark": "/day/2027-02-14/mark.svg",
  "slide": { "kicker": "February 14", "title": "Valentine’s Day", "line": "One sentence.", "art": "/day/2027-02-14/art.svg", "live": { … } },
  "story": "Two or three sentences for the full-screen page.",
  "source": "Outlet, Outlet"
}
```

- `accent` (theme only): light enough to read as small text on near-black. `color`: hue 0-360 and saturation up to 0.5,
  the wash behind the hero; match the art's dark side.
- `kicker`: the date or a few words ("On this day in 1969"). `title`: up to about 24 characters. `line`: one sentence that
  fits two lines, under 110 characters. `story`: under 260 characters. Plain and warm, curly apostrophes, no exclamation marks, no
  "Did you know".
- Optional `video`: `{ "videoId", "title", "thumbnailUrl" }` makes the button play a YouTube video in the app. Only when it
  is the thing itself (the launch, the speech, the title sequence), from an official or archive channel, and you
  confirmed the id with `https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=<id>&format=json`.
- **`slide.live`, every day**: the picture moves (section 5). Alex, 2026-12-31, on the New Year's Eve fireworks: "Looks
  great. Let's make these animated like this from now on". `art` is still needed: it is the still version, and the color
  behind the page comes from it.
- Optional `countdown`: `{ to, label, done, doneLine }`, for New Year's Eve and little else.

## 4. Draw it

Files go in `public/day/<date>/`. SVG only, drawn by you, no text in the pictures, no photos, no logos or characters that
belong to someone, no outside links.

- **`art.svg`**, 1920x1080. The hero crops 140 px off the top and bottom, words cover the left half, and the menu and
  clock cover the top. So: subject on the right (x 1050 to 1850, y 260 to 700), left half calm and dark, bottom fading
  dark. One clear idea in flat shapes, two or three hues, light with a source. `scripts/day-theme/new-year.mjs` made
  the first two; write a small generator like it rather than typing coordinates. Under 300 KB.
- **`mark.svg`**, 32x32, two colors, readable at 34 px: the day as a tiny icon.
- **Band** (theme only): `node scripts/day-theme/band.mjs <motif> public/day/<date> --colors '#..,#..' --seed <date> --count 70`.
  Motifs: confetti, lights, snow, stars, hearts, leaves, petals, bunting. Add a motif to the script if the day needs one.
  Keep it a sprinkling: if you notice it before the show art, lower the count.

## 5. Make it move

Decide what moves before you draw, and pick a day's idea partly for it. One main movement that tells the story and can be
seen from the sofa (the sun comes up, the comet streams, the train crosses), plus one or two small ones (water, birds,
stars). A picture that only fades or drifts a few pixels looks still. A slide is up for about nine seconds, so the main
movement has to show in the first two and finish by then. Calm, never flashing, nothing behind the words.

`slide.live` is `{ "layers": [ … ] }`, back to front, in pixels of the 1920x1080 picture (`tizen/js/motion.js` plays it).
The 2027-01-01 and 2027-01-02 entries are worked examples; `new-year.mjs` writes the first one's pieces.

- **A picture**: `{ "src", "box": [x, y, w, h], "frames": [ … ], "secs", "repeat" }`. Cut the art into one SVG per thing
  that moves, with a `viewBox` equal to its box, so it lands where it was in `art.svg`. The first layer is the whole
  background with no box, holding still. Give small things small boxes: all layers together stay under five full screens.
  - `frames`: two or more of `{ at, x, y, rotate, scale, opacity }`: pixels and degrees away from where it was drawn; `at`
    is 0 to 1 and may be left out.
  - `repeat`: `swing` (there and back, for bobbing, swaying, breathing), `loop` (starts over: a full 360 turn, or begin and
    end at opacity 0), `once` (plays each time the slide opens and stays at its last frame, which should be the art).
  - Optional `origin` [x, y] to turn or grow around, `ease`, and `start` (0 to 1) to begin partway through a loop.
  - Nothing inside an SVG animates; no SMIL or CSS in the files. It would be too slow on the TV.
- **Particles**, at most one such layer, at its place in the stack: `{ "sparks": [group, …] }`. They draw only on the right
  side (x 860 to 1920, y 140 to 940) and fade toward its edges; 240 at most in all. A group:
  `area` [x, y, w, h] where they are born, `count`, `angle` (0 right, 90 down, -90 up) and `spread` in degrees, `speed`
  [min, max] pixels a second, `life` [min, max] seconds, `size` [min, max], `colors`, `shape` (`dot`; `glow`, soft light;
  `dash`, a flat line like light on water; `streak`, a line along its path; `petal`, a tumbling oval), `length` for the
  lines, `sway`, `gravity`, `alpha`, and `twinkle` (swells and fades in place). Snow: a wide area at the top, angle 95,
  speed [40, 90], life [8, 12], sway 14. Embers: angle -90, small, gold, `glow`.
- **Fireworks** are ready made: `{ "motion": "fireworks", "back": "….svg", "front": "….svg" }` (July 4, Lunar New Year).
  `back` is the scene with a dark sky and no fireworks drawn in it, `front` (may be left out) is only what stands before
  them, on nothing. They burst at x 1010 to 1820, y 180 to 470, and light water below y 736.

On a solemn day keep it to something quiet, like light on water or a slow candle.

## 6. Look at it

```bash
node scripts/day-theme/check.mjs                      # shape, sizes, files
node scripts/day-theme/preview.cjs 2027-02-14 /tmp/day   # hero-1, -2, -3.png (0, 3 and 8 seconds in), full.png, movies.png
```

Open all five pictures. Does the slide clearly change from hero-1 to hero-2 to hero-3, and look good at each? Is every layer there? Is the subject clear of the words, the menu and the clock? Can you tell what it is from across a room? Does it
look made on purpose? Redraw it until yes.

## 7. Ship it

Add a row per new day to `docs/day-themes.md`. Remove `days.json` entries and folders older than 14 days (the log stays).
Only `public/day/`, `docs/day-themes.md` and, for a new motif, `scripts/day-theme/` may change. Commit on a new
branch, open a PR, and squash merge it once the Vercel check passes. Then confirm
`https://tv.example.com/day/days.json` has the new dates.

Report in under 60 words: what today is, whether the app is dressed up for it or only has the slide, and what's next.
