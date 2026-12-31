// Screenshots a composition at given times (seconds) for review. Usage: node shots.mjs <video.html> <outdir> 2 10 25 ...
import { createRequire } from "node:module"; import { execFileSync } from "node:child_process"; import { mkdirSync } from "node:fs"; import { resolve } from "node:path";
const req = createRequire(import.meta.url);
let chromium; try { ({ chromium } = req("playwright")); } catch { ({ chromium } = createRequire(execFileSync("npm", ["root", "-g"]).toString().trim() + "/")("playwright")); }
const [, , html, outdir, ...times] = process.argv; mkdirSync(outdir, { recursive: true });
const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 1920, height: 1080 } });
const errs = []; p.on("pageerror", e => errs.push(e.message)); p.on("console", m => m.type() === "error" && errs.push(m.text()));
await p.goto("file://" + resolve(html) + "?render=1"); await p.evaluate(() => document.fonts.ready);
const D = await p.evaluate(() => window.__video.duration);
for (const t of times.length ? times : [1, .1, .2, .3, .4, .5, .6, .7, .8, .9, .97].map(f => +(f * D).toFixed(1))) {
  await p.evaluate(t => window.__video.seek(+t), t); await p.screenshot({ path: `${outdir}/t${String(t).padStart(5, "0")}.png` });
}
console.log(`duration ${D.toFixed(1)}s`, errs.length ? "\nerrors:\n" + errs.join("\n") : "no page errors"); await b.close();
