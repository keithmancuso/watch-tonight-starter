// The New Year art: fireworks over the Golden Gate (2026-12-31), and the same view at first light (2027-01-01).
// An example of what a day's art.svg looks like: 1920x1080, the subject on the right half between y 260 and 700,
// calm and dark on the left where the words go. Run: node scripts/day-theme/new-year.mjs
import { writeFileSync } from "node:fs";

let seed = 7;
const rnd = () => ((seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) / 2 ** 32);
const f = (v) => v.toFixed(1);
function burst(x, y, r, colors, n) {
  let s = `<circle cx="${x}" cy="${y}" r="${r * 1.5}" fill="url(#g)" opacity=".38"/>`;
  for (const [k, c] of colors.entries()) {
    const R = r * (1 - k * 0.36);
    for (let i = 0; i < n; i++) {
      const a = ((i + k * 0.5) / n) * Math.PI * 2, len = R * (0.86 + rnd() * 0.18), dx = Math.cos(a), dy = Math.sin(a), drop = len * 0.13;
      const p = (t) => `${f(x + dx * len * t)} ${f(y + dy * len * t + drop * t * t)}`;
      s += `<path d="M${p(0.34)}Q${p(0.7)} ${p(1)}" stroke="${c}" stroke-width="${f(1.6 + rnd() * 1.6)}" stroke-opacity="${f(0.55 + rnd() * 0.4)}"/><circle cx="${p(1).split(" ")[0]}" cy="${p(1).split(" ")[1]}" r="3" fill="${c}" stroke="none"/>`;
    }
  }
  return s;
}
// The bridge, from the Berkeley side: two towers, the main cables, the deck, the hills behind.
function bridge(ink, deckY = 690) {
  const T = [1160, 1610], top = deckY - 200;
  let s = `<g fill="none" stroke="${ink}" stroke-linecap="round"><path stroke-width="7" d="M880 ${deckY}H1920"/>`;
  s += `<path stroke-width="5" d="M900 ${deckY - 6}Q1080 ${deckY - 40} ${T[0]} ${top}Q1385 ${deckY + 172} ${T[1]} ${top}Q1700 ${deckY - 50} 1900 ${deckY - 8}"/>`;
  for (let x = 1184; x < 1600; x += 22) {
    const t = (x - T[0]) / 450, y = (1 - t) * (1 - t) * top + 2 * t * (1 - t) * (deckY + 172) + t * t * top;
    s += `<path stroke-width="1.6" stroke-opacity=".8" d="M${x} ${f(y)}V${deckY}"/>`;
  }
  for (const x of T) s += `<path stroke-width="9" d="M${x - 11} ${top - 4}V${deckY + 62}M${x + 11} ${top - 4}V${deckY + 62}"/><path stroke-width="6" d="M${x - 11} ${top}h22M${x - 11} ${top + 48}h22M${x - 11} ${top + 98}h22M${x - 11} ${top + 148}h22"/>`;
  return s + "</g>";
}
const hills = (c, y) => `<path fill="${c}" d="M0 ${y + 70}C260 ${y + 20} 420 ${y + 58} 700 ${y + 34}S1060 ${y - 26} 1240 ${y + 30} 1560 ${y + 26} 1700 ${y - 44} 1880 ${y - 14} 1920 ${y - 20}V${y + 90}H0z"/>`;
function page(defs, body, [x, y, w, h] = [0, 0, 1920, 1080]) { return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${x} ${y} ${w} ${h}" width="${w}" height="${h}"><defs>${defs}</defs>${body}</svg>\n`; }
const grad = (id, stops) => `<linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1">${stops.map(([o, c]) => `<stop offset="${o}" stop-color="${c}"/>`).join("")}</linearGradient>`;
let shimmer = (c, y0) => { let s = ""; for (let i = 0; i < 90; i++) { const y = y0 + Math.pow(rnd(), 1.4) * 250, x = 860 + rnd() * 1040, w = 14 + rnd() * 70; s += `<path d="M${f(x)} ${f(y)}h${f(w)}" stroke="${c}" stroke-width="2.400" stroke-linecap="round" stroke-opacity="${f(0.1 + rnd() * 0.35)}"/>`; } return s; };

let stars = "";
for (let i = 0; i < 110; i++) stars += `<circle cx="${f(rnd() * 1920)}" cy="${f(rnd() * 560)}" r="${f(0.7 + rnd() * 1.1)}" fill="#fff" opacity="${f(0.2 + rnd() * 0.5)}"/>`;
const night = grad("sky", [[0, "#080a1c"], [0.45, "#141738"], [0.66, "#3a2a4a"]]) + grad("sea", [[0, "#1c1a38"], [1, "#07080f"]]) +
  `<radialGradient id="g"><stop offset="0" stop-color="#ffdf9a" stop-opacity=".55"/><stop offset="1" stop-color="#ffdf9a" stop-opacity="0"/></radialGradient>`;
const bursts = `<g fill="none" stroke-linecap="round">` +
  burst(1370, 408, 142, ["#ffe2a0", "#fff6df"], 30) + burst(1690, 370, 92, ["#f0b765", "#ffe9bd"], 24) + burst(1120, 376, 66, ["#e9cfa0"], 20) + burst(1812, 508, 46, ["#ffd98a"], 16) + `</g>`;
const ground = `${hills("#15132c", 660)}<rect y="736" width="1920" height="344" fill="url(#sea)"/>${shimmer("#ffd98f", 748)}`;
const nye = "public/day/2026-12-31/", sky = `<rect width="1920" height="1080" fill="url(#sky)"/>${stars}`;
writeFileSync(nye + "art.svg", page(night, sky + bursts + ground + bridge("#090914")));
// The same picture in two layers, for the live fireworks between them (tizen/js/fireworks.js).
writeFileSync(nye + "back.svg", page(night, sky + ground));
writeFileSync(nye + "front.svg", page("", bridge("#090914")));

seed = 21;
const dawn = grad("sky", [[0, "#17264a"], [0.35, "#4b4a78"], [0.55, "#c9776c"], [0.68, "#ffc98a"]]), sea = grad("sea", [[0, "#a7655f"], [1, "#141a30"]]);
const light = `<radialGradient id="g"><stop offset="0" stop-color="#fff1c9"/><stop offset=".25" stop-color="#ffd58f" stop-opacity=".7"/><stop offset="1" stop-color="#ffb877" stop-opacity="0"/></radialGradient>`;
const sun = `<circle cx="1385" cy="640" r="420" fill="url(#g)"/><circle cx="1385" cy="640" r="62" fill="#fff3d2"/>`;
const land = `${hills("#5b3f5c", 660)}<rect y="736" width="1920" height="344" fill="url(#sea)"/>${shimmer("#ffe3b0", 748)}`;
const nyd = "public/day/2027-01-01/", put = (name, ...a) => writeFileSync(nyd + name + ".svg", page(...a));
put("art", dawn + sea + light, `<rect width="1920" height="1080" fill="url(#sky)"/>${sun}${land}${bridge("#2c1a2e")}`);
// The same picture in layers: the sun comes up while the slide is on (slide.live in days.json moves them, tizen/js/motion.js).
put("sky", dawn, `<rect width="1920" height="1080" fill="url(#sky)"/>`);
put("night", grad("n", [[0, "#080a1c"], [0.45, "#1b1c44"], [0.68, "#6b4160"]]), `<rect width="1920" height="1080" fill="url(#n)"/>${stars}`);
put("sun", light, sun, [965, 220, 840, 840]);
put("land", sea, land, [0, 600, 1920, 480]);
put("bridge", "", bridge("#2c1a2e"), [860, 470, 1060, 300]);
put("shade", "", `${hills("#0b0d26", 660)}<rect y="736" width="1920" height="344" fill="#0b0d26"/>`, [0, 600, 1920, 480]);
let bank = "";
for (let i = 0; i < 26; i++) { const x = 130 + rnd() * 1040, w = 70 + rnd() * 60; bank += `<ellipse cx="${f(x)}" cy="${f(100 + rnd() * 34)}" rx="${f(w)}" ry="${f(14 + rnd() * 26)}" fill="url(#m)"/>`; }
put("fog", `<radialGradient id="m"><stop offset="0" stop-color="#ffe6d6" stop-opacity=".34"/><stop offset="1" stop-color="#ffd9c4" stop-opacity="0"/></radialGradient>`, bank, [0, 0, 1300, 200]);
const gull = (x, y, k) => `<path transform="translate(${x} ${y}) scale(${k})" d="M-30 -9Q-15 -17 0 0Q15 -17 30 -9Q14 -10 0 6Q-14 -10 -30 -9z"/>`;
put("gulls", "", `<g fill="#2c1a2e">${gull(40, 34, 1)}${gull(104, 62, 0.75)}${gull(150, 28, 0.6)}</g>`, [0, 0, 180, 90]);
