// Checks public/day/days.json and its pictures before they ship (see .claude/skills/day-theme/SKILL.md).
import { existsSync, readFileSync, statSync } from "node:fs";

const { days } = JSON.parse(readFileSync("public/day/days.json", "utf8"));
const bad = [];
for (const [date, d] of Object.entries(days)) {
  const no = (what) => bad.push(`${date}: ${what}`);
  if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || isNaN(new Date(date))) no("not a date");
  if (!["theme", "note"].includes(d.level)) no("level must be theme or note");
  if (d.level === "theme" && !/^#[0-9a-f]{6}$/i.test(d.accent ?? "")) no("a theme needs an accent like #f3d58a");
  if (d.level === "theme" && !d.band?.length) no("a theme needs a band");
  if (d.level === "note" && (d.accent || d.band)) no("a note has no accent or band");
  if (!(d.color?.h >= 0 && d.color.h <= 360 && d.color.s >= 0 && d.color.s <= 0.5)) no("color needs h 0-360 and s 0-0.5");
  for (const [key, max] of [["kicker", 30], ["title", 40], ["line", 110]]) {
    const text = d.slide?.[key];
    if (!text) no(`slide.${key} is missing`);
    else if (text.length > max) no(`slide.${key} is ${text.length} characters, most is ${max}`);
  }
  if (!d.story || d.story.length > 260) no("story is missing or over 260 characters");
  if (!d.source) no("source is missing");
  if (d.video && !/^[\w-]{11}$/.test(d.video.videoId ?? "")) no("video.videoId is not a YouTube id");
  if (d.countdown && isNaN(new Date(d.countdown.to))) no("countdown.to is not a time");
  const live = d.slide?.live;
  // Alex, 2026-12-31: every day's slide moves. Fireworks are ready made, anything else is a stack of layers (SKILL.md).
  if (!live) no("slide.live is missing: every day's picture moves");
  else if (live.motion === "fireworks") { if (!live.back) no("fireworks need a back picture"); }
  else if (!live.layers?.length) no('slide.live needs layers, or motion "fireworks"');
  else {
    const pics = live.layers.filter((l) => l.src), sparks = live.layers.filter((l) => l.sparks);
    if (!live.layers[0].src || live.layers[0].box || live.layers[0].frames) no("the first layer is the whole background, holding still");
    if (sparks.length > 1) no("only one layer can hold sparks; put more groups in it");
    if (!sparks.length && !pics.some((l) => l.frames?.length > 1)) no("nothing in slide.live moves");
    if (live.layers.length > 12) no("more than 12 layers");
    const area = pics.reduce((sum, l) => sum + (l.box ? l.box[2] * l.box[3] : 1920 * 1080), 0) / (1920 * 1080);
    if (area > 5) no(`the layers add up to ${area.toFixed(1)} full screens, most is 5: give small things a small box`);
    for (const l of pics) {
      const name = l.src.split("/").pop();
      for (const k of Object.keys(l)) if (!["src", "box", "origin", "frames", "secs", "repeat", "ease", "start"].includes(k)) no(`${name}: unknown "${k}"`);
      if (l.box && !(l.box.length === 4 && l.box.every(Number.isFinite))) no(`${name}: box is [x, y, w, h]`);
      if (!l.frames) continue;
      if (l.frames.length < 2 || !["loop", "swing", "once"].includes(l.repeat) || !(l.secs >= 1)) no(`${name}: needs two frames, secs from 1, and repeat loop, swing or once`);
      if (l.ease && !["linear", "ease", "ease-in", "ease-out", "ease-in-out"].includes(l.ease)) no(`${name}: unknown ease`);
      let at = 0;
      for (const fr of l.frames) {
        for (const [k, v] of Object.entries(fr)) if (!["at", "x", "y", "rotate", "scale", "opacity"].includes(k) || !Number.isFinite(v)) no(`${name}: bad frame value ${k}`);
        if (fr.at < at || fr.at > 1) no(`${name}: "at" runs from 0 to 1`); else at = fr.at ?? at;
      }
      // A loop that doesn't end where it began jumps, unless it can't be seen then or is a full turn.
      const [a, z] = [l.frames[0], l.frames.at(-1)];
      if (l.repeat === "loop" && !(a.opacity === 0 && z.opacity === 0) && (["x", "y"].some((k) => (a[k] ?? 0) !== (z[k] ?? 0)) || ["scale", "opacity"].some((k) => (a[k] ?? 1) !== (z[k] ?? 1)) || ((z.rotate ?? 0) - (a.rotate ?? 0)) % 360)) no(`${name}: the loop jumps when it starts over`);
    }
    const groups = sparks.flatMap((l) => l.sparks);
    if (groups.reduce((n, s) => n + (s.count ?? 40), 0) > 240) no("more than 240 sparks in all");
    for (const s of groups) {
      for (const k of Object.keys(s)) if (!["area", "angle", "spread", "speed", "life", "count", "size", "length", "colors", "shape", "sway", "gravity", "alpha", "twinkle"].includes(k)) no(`sparks: unknown "${k}"`);
      if (s.area?.length !== 4) no("sparks need an area [x, y, w, h]");
      if (!["dot", "glow", "dash", "streak", "petal", undefined].includes(s.shape)) no(`sparks: unknown shape ${s.shape}`);
    }
  }
  for (const path of [d.mark, d.slide?.art, ...(live ? [live.back, live.front, ...(live.layers ?? []).map((l) => l.src)].filter(Boolean) : []), ...(d.band ?? [])]) {
    if (!/^\/day\/[\w./-]+\.svg$/.test(path ?? "")) { no(`bad picture path ${path}`); continue; }
    if (!existsSync("public" + path)) { no(`${path} doesn't exist`); continue; }
    if (statSync("public" + path).size > 300_000) no(`${path} is over 300 KB`);
    const svg = readFileSync("public" + path, "utf8");
    if (!svg.includes('xmlns="http://www.w3.org/2000/svg"')) no(`${path} has no xmlns, so it won't draw`);
    if (/<script|<text|<image|(href|src)="?https?:/i.test(svg)) no(`${path} has a script, text, image or outside link`);
  }
}
console.log(bad.length ? bad.join("\n") : `ok: ${Object.keys(days).sort().join(", ")}`);
process.exit(bad.length ? 1 : 0);
