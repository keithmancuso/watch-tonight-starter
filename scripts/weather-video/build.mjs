// Builds the daily Berkeley weather video composition (1920x1080, seekable) from the day's data and the voiced script.
// Usage: node build.mjs work/wx.json work/audio/timed.json "$PWD/work/video.html"
//
// Each script scene names a `visual` from the menu below; the pictures come from the data, so the numbers on
// screen are always the forecast's. Optional per scene: `callout` (a few words shown big), `range` ([h0, h1] for
// curve: the hours the cursor sweeps), `hour` (for rain/wind: the hour to point at).
//   title   date, "Berkeley", the headline, the day's picture, high and low
//   curve   the day's temperature line drawing itself, a cursor reading the temperature as it sweeps
//   rain    rain chance by hour as bars, falling rain, the day's total
//   wind    compass arrow, speed and gusts, streaks blowing across
//   sun     sunrise to sunset arc with the sun moving, daylight, UV
//   fog     drifting fog banks, cloud cover
//   compare yesterday's high against today's
//   tonight night sky, the low, overnight rain chance
//   end     sources and credit (always last, no lines)
import { readFileSync, writeFileSync } from "node:fs";

const [, , wxPath, timedPath, outPath] = process.argv;
const wx = JSON.parse(readFileSync(wxPath, "utf8"));
const spec = JSON.parse(readFileSync(timedPath, "utf8"));
const fontsCss = readFileSync(new URL("../news-video/.cache/fonts.css", import.meta.url), "utf8");
const clientJs = readFileSync(new URL("./client.js", import.meta.url), "utf8");

// ---- timeline: lines back to back, a beat between scenes (keep the whole video ≤ 50 s) ----
const LEAD = 0.9, LINE_GAP = 0.24, SCENE_GAP = 0.55, END_HOLD = 4.2;
let t = LEAD; const TL = { scenes: [], lines: [] };
for (const sc of spec.scenes) {
  const s = { id: sc.id, visual: sc.visual || sc.id, callout: sc.callout || null, range: sc.range || null, hour: sc.hour ?? null,
    start: t === LEAD ? 0 : t - 0.45, lines: [] };
  for (const l of sc.lines) {
    s.lines.push({ start: +t.toFixed(3), end: +(t + l.dur).toFixed(3) });
    TL.lines.push({ start: +t.toFixed(3), dur: l.dur, text: l.text, audio: l.audio });
    t += l.dur + LINE_GAP;
  }
  if (sc.lines.length) t += SCENE_GAP - LINE_GAP;
  s.end = sc.lines.length ? +(t - 0.45).toFixed(3) : +(t + END_HOLD).toFixed(3);
  s.start = +s.start.toFixed(3);
  TL.scenes.push(s);
}
TL.duration = TL.scenes[TL.scenes.length - 1].end;

// The day's picture: the most common daytime condition, weighted toward the worst (the daily code can be a
// one-hour blip, like snow at 46°).
const dayHours = wx.hours.filter(h => h.date === wx.date && h.h >= 7 && h.h <= 19);
const rank = c => (c >= 95 ? 6 : c >= 61 ? 5 : c >= 51 ? 4 : c === 45 || c === 48 ? 3 : c === 3 ? 2 : c === 2 ? 1 : 0);
const counts = {}; dayHours.forEach(h => { const r = rank(h.code); counts[r] = (counts[r] || 0) + 1; });
const wet = dayHours.filter(h => h.pop >= 50).length;
let dayRank = +Object.keys(counts).sort((a, b) => counts[b] - counts[a] || b - a)[0];
if (wet >= 3 && dayRank < 4) dayRank = 5;
const DAY_CODE = [0, 2, 3, 45, 53, 63, 95][dayRank];

const data = { TL, wx, dayCode: DAY_CODE, title: spec.title, kicker: spec.kicker || "", sources: spec.sources || [] };
const timeline = { duration: TL.duration, lines: TL.lines };
writeFileSync(outPath.replace(/\.html$/, ".timeline.json"), JSON.stringify(timeline, null, 1));

const html = `<!doctype html><html lang="en"><head><meta charset="utf-8"><title>${spec.title}</title>
<style>${fontsCss}
:root{--serif:"Source Serif 4",Georgia,serif;--sans:Inter,system-ui,sans-serif;--mono:"IBM Plex Mono",monospace;--warm:#ffbe7a;--cool:#9fd0ff;--sun:#ffc93c;--rain:#4aa8ff}
html,body{margin:0;background:#000;overflow:hidden}
#stage{position:relative;width:1920px;height:1080px;overflow:hidden;font-family:var(--sans);color:#fff}
#sky{position:absolute;inset:0}
#glow{position:absolute;width:1400px;height:1100px;left:-260px;top:-380px;border-radius:50%;background:radial-gradient(closest-side,rgba(255,214,120,.35),transparent)}
#stars,#fx{position:absolute;inset:0}
#hills{position:absolute;left:0;bottom:0;width:1920px;height:330px}
#cam{position:absolute;inset:0;transform-origin:50% 60%}
.scene{position:absolute;inset:0;opacity:0}
.kicker{font:600 30px var(--mono);letter-spacing:.2em;text-transform:uppercase;color:var(--warm)}
.place{font:700 34px var(--sans);letter-spacing:.32em;text-transform:uppercase;opacity:.8}
.h1{font:700 132px/1 var(--serif);letter-spacing:-.01em;max-width:1150px}
.big{font:800 220px/1 var(--sans);letter-spacing:-.04em;font-variant-numeric:tabular-nums}
.mid{font:800 120px/1 var(--sans);letter-spacing:-.03em;font-variant-numeric:tabular-nums}
.lbl{font:600 28px var(--mono);letter-spacing:.16em;text-transform:uppercase;opacity:.75}
.chip{display:inline-flex;align-items:center;gap:14px;font:700 40px var(--sans);padding:16px 30px;border-radius:999px;background:rgba(0,0,0,.28)}
.callout{position:absolute;left:96px;bottom:110px;font:700 64px/1.05 var(--serif);max-width:1100px;text-shadow:0 4px 30px rgba(0,0,0,.4)}
.abs{position:absolute}
svg text{font-family:var(--sans)}
#bug{position:absolute;left:72px;top:58px;display:flex;gap:14px;align-items:center;font:700 22px var(--mono);letter-spacing:.2em;opacity:.85}
#bug span{opacity:.6;font-weight:500}
#vign{position:absolute;inset:0;pointer-events:none;background:radial-gradient(120% 100% at 50% 50%,transparent 60%,rgba(0,0,0,.45) 100%)}
</style></head><body>
<div id="stage">
  <div id="sky"></div><div id="glow"></div><svg id="stars" viewBox="0 0 1920 1080"></svg>
  <div id="cam"></div>
  <svg id="fx" viewBox="0 0 1920 1080"></svg>
  <svg id="hills" viewBox="0 0 1920 330" preserveAspectRatio="none"></svg>
  <div id="bug">WEATHER <span>· BERKELEY</span></div>
  <div id="vign"></div>
</div>
<script>window.DATA=${JSON.stringify(data)};</script>
<script>${clientJs}</script>
</body></html>`;
writeFileSync(outPath, html);
console.log(`duration ${TL.duration.toFixed(1)}s, ${TL.lines.length} lines, day picture ${DAY_CODE}`);
