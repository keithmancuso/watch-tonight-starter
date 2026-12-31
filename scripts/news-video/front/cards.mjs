// Renders the News front page graphics: one 1280x720 JPEG per story from a small visual spec, in a newsprint/riso
// style (dark ground in the section colour, halftone dots, bold offset prints). No press photos, no headline text:
// the TV sets the headline itself under each graphic.
// Usage: node front/cards.mjs work/front.json work/front     -> work/front/01.jpg ... and work/front/sheet.jpg
//
// Visual specs (story.visual):
//   { type: "globe", lon, lat, highlight?: ["Cuba", ...], label?: "Havana", zoom?: 1 }   Natural Earth names
//   { type: "stat", value: "75,000", label?: "killed in Gaza", trend?: "up" | "down" }
//   { type: "bars", items: [{ label, value, display? }], unit? }                         2-4 bars, true proportion
//   { type: "icon", icon: "<lucide name>", second?: "<lucide name>", label? }            lucide.dev/icons
import { createRequire } from "node:module"; import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync, mkdirSync, existsSync } from "node:fs"; import { resolve } from "node:path";
import { geoOrthographic, geoPath, geoGraticule10 } from "d3-geo";
import { feature, mesh } from "topojson-client";
const req = createRequire(import.meta.url);
let chromium; try { ({ chromium } = req("playwright")); } catch { ({ chromium } = createRequire(execFileSync("npm", ["root", "-g"]).toString().trim() + "/")("playwright")); }

const [, , inArg, outArg] = process.argv;
const front = JSON.parse(readFileSync(inArg, "utf8"));
const OUT = resolve(outArg || "work/front"); mkdirSync(OUT, { recursive: true });
const here = new URL("..", import.meta.url);
const fonts = readFileSync(new URL(".cache/fonts.css", here), "utf8");
const topo = JSON.parse(readFileSync(new URL(".cache/countries-50m.json", here)));
const land = feature(topo, topo.objects.countries);
const borders = mesh(topo, topo.objects.countries, (a, b) => a !== b);
const W = 1280, H = 720;

// Section colours (keep in step with SECTION in tizen/js/screens.js, which colours the section label).
const SECTION = { World: "#ff5a4e", US: "#4f8cff", Politics: "#a970ff", Business: "#2fc78a", Tech: "#22c3e6",
  Science: "#19d3b4", Climate: "#ffb020", Weather: "#ffb020", Health: "#ff7aa8", Sports: "#ff8a2a", Culture: "#ff5fd2",
  Space: "#7a8cff", Crime: "#e0b25a", Media: "#ff5fd2" };
const colorOf = s => s.color || SECTION[s.section] || "#ff5a4e";
const esc = s => String(s ?? "").replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));

function lucide(name) {
  const f = new URL(`node_modules/lucide-static/icons/${name}.svg`, here);
  if (!existsSync(f)) throw new Error(`no lucide icon "${name}" (see node_modules/lucide-static/icons)`);
  return readFileSync(f, "utf8").replace(/<!--.*?-->/s, "").match(/<svg[^>]*>([\s\S]*)<\/svg>/)[1];
}
function iconSvg(name, size, x, y, stroke, width) {
  return `<svg x="${x}" y="${y}" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="${stroke}" stroke-width="${width}" stroke-linecap="round" stroke-linejoin="round">${lucide(name)}</svg>`;
}

// Halftone field: dots that grow toward one corner, like a newsprint screen.
function halftone(c, cx, cy, reach, step = 22, max = 8) {
  let d = "";
  for (let y = step / 2; y < H; y += step) for (let x = step / 2 + ((y / step) % 2 ? step / 2 : 0); x < W; x += step) {
    const t = 1 - Math.hypot(x - cx, y - cy) / reach;
    if (t > 0.04) d += `<circle cx="${x.toFixed(0)}" cy="${y.toFixed(0)}" r="${(max * t).toFixed(1)}"/>`;
  }
  return `<g fill="${c}" opacity=".32">${d}</g>`;
}

function globe(v, c) {
  const r = 380 * (v.zoom || 2.6);   // 1 = whole globe; 2.6 frames a mid-size country; 5+ for a small one
  const proj = geoOrthographic().rotate([-v.lon, -v.lat]).translate([W * 0.5, H * 0.52]).scale(r).clipAngle(90);
  const path = geoPath(proj);
  const hi = new Set(v.highlight || []);
  const lands = land.features.map(f => {
    const d = path(f); if (!d) return "";
    return `<path d="${d}" fill="${hi.has(f.properties.name) ? c : "#ffffff"}" fill-opacity="${hi.has(f.properties.name) ? 1 : 0.13}"/>`;
  }).join("");
  const [px, py] = proj([v.lon, v.lat]) || [W * 0.5, H * 0.52];
  const label = v.label ? `<g transform="translate(${px + 34},${py - 30})"><rect x="0" y="-34" rx="10" width="${v.label.length * 21 + 40}" height="56" fill="#fff"/>` +
    `<text x="20" y="5" font-family="Inter" font-weight="800" font-size="34" fill="#111">${esc(v.label.toUpperCase())}</text></g>` : "";
  return `${halftone(c, W * 0.5, H * 0.52, r * 1.9, 24, 7)}
    <circle cx="${W * 0.5}" cy="${H * 0.52}" r="${proj.scale()}" fill="#0c1220" stroke="${c}" stroke-opacity=".7" stroke-width="3"/>
    <path d="${path(geoGraticule10())}" fill="none" stroke="#fff" stroke-opacity=".07" stroke-width="1.2"/>
    ${lands}<path d="${path(borders)}" fill="none" stroke="#0c1220" stroke-opacity=".8" stroke-width="1.4"/>
    <rect width="${W}" height="${H}" fill="url(#g)" opacity=".8"/>
    <circle cx="${px}" cy="${py}" r="58" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width="3" stroke-dasharray="10 8"/>
    <circle cx="${px}" cy="${py}" r="13" fill="#fff" stroke="#0c1220" stroke-width="5"/>${label}`;
}

function stat(v, c) {
  const val = String(v.value), len = [...val].length;
  const size = Math.min(380, Math.round(1120 / (len * 0.6 + 0.4)));
  const y = v.label ? H * 0.58 : H * 0.66;
  const arrow = v.trend ? iconSvg(v.trend === "down" ? "trending-down" : "trending-up", 130, W - 230, 70, c, 2.6) : "";
  const text = (dx, dy, fill) => `<text x="${W / 2 + dx}" y="${y + dy}" text-anchor="middle" font-family="Inter" font-weight="800" font-size="${size}" letter-spacing="-${size * 0.03}" fill="${fill}">${esc(val)}</text>`;
  return `${halftone(c, W * 0.15, H * 0.2, 900)}${arrow}
    ${text(14, 14, c)}${text(0, 0, "#fff")}
    ${v.label ? `<text x="${W / 2}" y="${y + 124}" text-anchor="middle" font-family="Inter" font-weight="700" font-size="46" letter-spacing="7" fill="#fff" fill-opacity=".85">${esc(v.label.toUpperCase())}</text>` : ""}`;
}

function bars(v, c) {
  const items = v.items.slice(0, 4), max = Math.max(...items.map(i => i.value));
  const top = 110, gap = 34, bh = Math.min(110, (H - 2 * top - gap * (items.length - 1)) / items.length);
  const x0 = 380, full = W - x0 - 250;
  return halftone(c, W, H, 900) + items.map((it, i) => {
    const y = top + i * (bh + gap) + (H - 2 * top - items.length * bh - (items.length - 1) * gap) / 2, w = Math.max(14, full * it.value / max);
    return `<text x="${x0 - 30}" y="${y + bh / 2 + 15}" text-anchor="end" font-family="Inter" font-weight="700" font-size="42" fill="#fff">${esc(it.label)}</text>
      <rect x="${x0 + 10}" y="${y + 10}" width="${w}" height="${bh}" rx="8" fill="#000" fill-opacity=".45"/>
      <rect x="${x0}" y="${y}" width="${w}" height="${bh}" rx="8" fill="${i === 0 ? c : "#fff"}" fill-opacity="${i === 0 ? 1 : 0.8}"/>
      <text x="${x0 + w + 24}" y="${y + bh / 2 + 22}" font-family="Inter" font-weight="800" font-size="62" fill="#fff">${esc(it.display ?? it.value)}</text>`;
  }).join("") + (v.unit ? `<text x="${W - 72}" y="${H - 50}" text-anchor="end" font-family="Inter" font-weight="700" font-size="30" letter-spacing="5" fill="#fff" fill-opacity=".6">${esc(v.unit.toUpperCase())}</text>` : "");
}

function icon(v, c) {
  const one = v.second ? 400 : 470, y = (H - one) / 2 - (v.label ? 40 : 0);
  const at = v.second ? [W / 2 - one - 20, W / 2 + 20] : [(W - one) / 2];
  const names = v.second ? [v.icon, v.second] : [v.icon];
  return `${halftone(c, W / 2, H / 2, 640, 24, 9)}` + names.map((n, i) =>
    iconSvg(n, one, at[i] + 16, y + 16, c, 2.4) + iconSvg(n, one, at[i], y, "#fff", 1.9)).join("") +
    (v.label ? `<text x="${W / 2}" y="${H - 64}" text-anchor="middle" font-family="Inter" font-weight="800" font-size="50" letter-spacing="6" fill="#fff">${esc(v.label.toUpperCase())}</text>` : "");
}

const DRAW = { globe, stat, bars, icon };
function card(s) {
  const c = colorOf(s), v = s.visual || { type: "icon", icon: "newspaper" };
  if (!DRAW[v.type]) throw new Error(`unknown visual type ${v.type}`);
  return `<!doctype html><html><head><style>${fonts}html,body{margin:0;background:#000}svg{display:block}</style></head><body>
    <svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
      <defs><radialGradient id="g" cx="25%" cy="20%" r="95%"><stop offset="0" stop-color="${c}" stop-opacity=".42"/><stop offset=".55" stop-color="${c}" stop-opacity=".12"/><stop offset="1" stop-color="${c}" stop-opacity="0"/></radialGradient></defs>
      <rect width="${W}" height="${H}" fill="#0b0b10"/><rect width="${W}" height="${H}" fill="url(#g)"/>
      ${DRAW[v.type](v, c)}
    </svg></body></html>`;
}

const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: W, height: H }, deviceScaleFactor: 1.5 });   // 1920x1080 files, sharp full screen on the TV
const files = [];
for (const [i, s] of front.stories.entries()) {
  await p.setContent(card(s), { waitUntil: "load" }); await p.evaluate(() => document.fonts.ready);
  const f = `${OUT}/${String(i + 1).padStart(2, "0")}.jpg`;
  await p.screenshot({ path: f, type: "jpeg", quality: 86 }); files.push(f);
}
// A contact sheet with the headlines, to check the whole page at a glance.
const tiles = front.stories.map((s, i) => `<figure><img src="data:image/jpeg;base64,${readFileSync(files[i]).toString("base64")}"><figcaption><b style="color:${colorOf(s)}">${esc(s.section)}</b> ${esc(s.headline)}<i>${esc(s.gist || "")}</i></figcaption></figure>`).join("");
await p.setViewportSize({ width: 1920, height: 400 });
await p.goto("about:blank");
await p.setContent(`<style>${fonts}body{margin:0;background:#111;color:#fff;font-family:Inter;display:grid;grid-template-columns:repeat(3,1fr);gap:24px;padding:24px}
  figure{margin:0}img{width:100%;border-radius:12px}figcaption{font-size:22px;font-weight:700;padding:8px 2px}b{text-transform:uppercase;letter-spacing:2px;margin-right:8px}i{display:block;font-style:normal;font-weight:400;opacity:.6;font-size:18px}</style>${tiles}`, { waitUntil: "load" });
await p.screenshot({ path: `${OUT}/sheet.jpg`, type: "jpeg", quality: 80, fullPage: true });
await b.close();
writeFileSync(`${OUT}/files.json`, JSON.stringify(files));
console.log(`${files.length} cards in ${OUT} (contact sheet: sheet.jpg)`);
