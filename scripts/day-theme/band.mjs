// Draws the sprinkling along the top edge of the Frame app (tizen/js/day.js) as SVG pictures, 1920x150, which take
// turns being bright. Sparse and small on purpose: the menu sits over it.
//
//   node scripts/day-theme/band.mjs <motif> <out dir> --colors '#f3d58a,#ffffff' [--seed 2026-12-31] [--count 70]
//
// Motifs: confetti, lights (a string of bulbs), snow, stars, hearts, leaves, petals, bunting. Writes band-1..3.svg.
import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";

const [motif, out, ...rest] = process.argv.slice(2);
const opt = {};
for (let i = 0; i < rest.length; i += 2) opt[rest[i].replace(/^--/, "")] = rest[i + 1];
const colors = (opt.colors ?? "#f3d58a,#ffffff").split(",");
let seed = [...(opt.seed ?? motif ?? "")].reduce((h, c) => Math.imul(h ^ c.charCodeAt(0), 16777619) >>> 0, 2166136261);
const rnd = () => ((seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 2 ** 32);
const n1 = (v) => Math.round(v * 10) / 10;
const pick = () => colors[Math.floor(rnd() * colors.length)];
const place = (x, y, size, turn, body) => `<g transform="translate(${n1(x)} ${n1(y)}) rotate(${Math.round(turn)}) scale(${n1(size)})">${body}</g>`;

const HEART = "M0 .9C-1.500-.2-1-1-.5-1-.2-1 0-.7 0-.5 0-.7.2-1 .5-1 1-1 1.500-.2 0 .9z";
const LEAF = "M0-1C.8-.5.7.5 0 1-.7.5-.8-.5 0-1z";
const PETAL = "M0-1C.7-.4.6.7 0 1-.6.7-.7-.4 0-1z";
const STAR = "M0-1L.22-.22 1 0 .22.22 0 1-.22.22-1 0-.22-.22z";
const scattered = {
  confetti: () => (rnd() < 0.55 ? [`<rect x="-.35" y="-1" width=".7" height="2" rx=".15" fill="${pick()}"/>`, 3.4, 6]
    : rnd() < 0.6 ? [`<circle r=".7" fill="${pick()}"/>`, 2.6, 5]
    : [`<path d="M-1 0Q-.5-1 0 0T1 0" fill="none" stroke="${pick()}" stroke-width=".3" stroke-linecap="round"/>`, 8, 12]),
  snow: () => [`<circle r="1" fill="${pick()}"/>`, 1.4, 4.2],
  stars: () => [`<path d="${STAR}" fill="${pick()}"/>`, 4, 10],
  hearts: () => [`<path d="${HEART}" fill="${pick()}"/>`, 5, 9],
  leaves: () => [`<path d="${LEAF}" fill="${pick()}"/><path d="M0-.8V1.300" stroke="#0b0b0d" stroke-opacity=".35" stroke-width=".1"/>`, 7, 12],
  petals: () => [`<path d="${PETAL}" fill="${pick()}"/>`, 5, 9],
};

const layers = [[], [], []];
if (scattered[motif]) {
  const count = Number(opt.count ?? 80);
  for (let i = 0; i < count; i++) {
    const [body, lo, hi] = scattered[motif]();
    // Thickest at the very top, thinning out down to the icons' feet. Never behind the menu's icons and words or the
    // date and time: a speck over a letter reads as an accent.
    const x = ((i + rnd()) / count) * 1920, busy = (x > 78 && x < 1100) || (x > 1500 && x < 1846);
    let y = 4 + Math.pow(rnd(), 2.1) * 128;
    if (busy && y > 20 && y < 112) y = rnd() < 0.8 ? 3 + rnd() * 16 : 114 + rnd() * 18;
    const fade = n1(0.9 - (y / 132) * 0.6);
    layers[i % 3].push(`<g opacity="${fade}">${place(x, y, lo + rnd() * (hi - lo), rnd() * 360, body)}</g>`);
  }
} else if (motif === "lights" || motif === "bunting") {
  // Hung from the top edge in shallow swags, above the icons.
  const swag = 240, sag = 18, hang = (x) => 4 + sag * (1 - Math.pow((((x % swag) / swag) * 2 - 1), 2));
  let line = "M0 4";
  for (let x = 0; x < 1920; x += swag) line += ` Q${x + swag / 2} ${4 + sag * 2} ${x + swag} 4`;
  layers[0].push(`<path d="${line}" fill="none" stroke="#fff" stroke-opacity=".3" stroke-width="2"/>`);
  const every = motif === "lights" ? 40 : 34;
  for (let x = every / 2, i = 0; x < 1920; x += every, i++) {
    const c = colors[i % colors.length], y = hang(x);
    if (motif === "lights") {
      layers[i % 3].push(`<circle cx="${x}" cy="${n1(y + 9)}" r="17" fill="${c}" opacity=".16"/><rect x="${x - 2.5}" y="${n1(y - 1)}" width="5" height="5" fill="#555"/>` +
        `<ellipse cx="${x}" cy="${n1(y + 10)}" rx="4.500" ry="7" fill="${c}"/>`);
    } else layers[0].push(`<path d="M${x - 12} ${n1(y)}h24l-12 20z" fill="${c}" opacity=".85"/>`);
  }
} else {
  console.error("motif: " + [...Object.keys(scattered), "lights", "bunting"].join(", "));
  process.exit(1);
}
mkdirSync(out, { recursive: true });
layers.forEach((l, i) => {
  if (l.length) writeFileSync(join(out, `band-${i + 1}.svg`), `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1920 150" width="1920" height="150">${l.join("")}</svg>\n`);
});
