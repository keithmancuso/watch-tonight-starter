// Renders a seekable composition (window.__video) + its timeline audio into an MP4 with narration and a subtitle track.
// Usage: node render.mjs <composition.html> <out.mp4> [fps] [workers]
import { createRequire } from "node:module"; import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync, mkdirSync, rmSync } from "node:fs"; import { dirname, resolve } from "node:path"; import { cpus } from "node:os";
const req = createRequire(import.meta.url);
let chromium; try { ({ chromium } = req("playwright")); } catch { ({ chromium } = createRequire(execFileSync("npm", ["root", "-g"]).toString().trim() + "/")("playwright")); }
const [, , htmlArg, outArg, fpsArg, wArg] = process.argv;
const html = resolve(htmlArg), outMp4 = resolve(outArg), FPS = +(fpsArg || 30), WORKERS = +(wArg || Math.max(1, cpus().length));
const TL = JSON.parse(readFileSync(html.replace(/\.html$/, ".timeline.json"), "utf8"));
const base = dirname(html), work = outMp4.replace(/\.mp4$/, ""), D = TL.duration;
const abs = p => resolve(base, p);
// 1. narration: each line placed at its start time, over a very quiet low pad
const inputs = [], filters = [], n = TL.lines.length;
TL.lines.forEach((l, i) => { inputs.push("-i", abs(l.audio)); const ms = Math.round(l.start * 1000); filters.push(`[${i}:a]aresample=48000,adelay=${ms}|${ms}[a${i}]`); });
inputs.push("-f", "lavfi", "-i", `sine=f=55:d=${D}`, "-f", "lavfi", "-i", `sine=f=82.4:d=${D}`, "-f", "lavfi", "-i", `anoisesrc=d=${D}:c=brown:a=0.5`);
filters.push(`[${n}:a][${n + 1}:a][${n + 2}:a]amix=inputs=3:normalize=0,lowpass=f=420,volume=0.05,afade=t=in:d=2,afade=t=out:st=${(D - 3).toFixed(2)}:d=3,aresample=48000[pad]`);
filters.push(`${TL.lines.map((_, i) => `[a${i}]`).join("")}amix=inputs=${n}:normalize=0[vo]`);
filters.push(`[vo][pad]amix=inputs=2:normalize=0,alimiter=limit=0.9,apad=whole_dur=${D}[out]`);
execFileSync("ffmpeg", ["-y", "-loglevel", "error", ...inputs, "-filter_complex", filters.join(";"), "-map", "[out]", "-ac", "2", "-c:a", "aac", "-b:a", "192k", "-t", String(D), `${work}.m4a`]);
// 2. captions
const ts = s => { const m = Math.floor(s / 60) % 60, h = Math.floor(s / 3600); return `${String(h).padStart(2, "0")}:${String(m).padStart(2, "0")}:${(s % 60).toFixed(3).padStart(6, "0")}`; };
writeFileSync(`${work}.vtt`, "WEBVTT\n\n" + TL.lines.map((l, i) => `${i + 1}\n${ts(l.start)} --> ${ts(l.start + l.dur + 0.2)}\n${l.text}\n`).join("\n"));
// 3. frames, rendered by parallel pages into a temp folder
const frames = Math.ceil(D * FPS), dir = `${work}.frames`; rmSync(dir, { recursive: true, force: true }); mkdirSync(dir);
const t0 = Date.now(); const b = await chromium.launch(); let done = 0;
await Promise.all([...Array(WORKERS)].map(async (_, w) => {
  const p = await b.newPage({ viewport: { width: 1920, height: 1080 } });
  await p.goto("file://" + html + "?render=1"); await p.evaluate(() => document.fonts.ready);
  for (let f = w; f < frames; f += WORKERS) {
    await p.evaluate(t => window.__video.seek(t), f / FPS);
    await p.screenshot({ path: `${dir}/${String(f).padStart(6, "0")}.jpg`, type: "jpeg", quality: 92 });
    if (++done % 300 === 0) console.log(`frames ${done}/${frames} ${((Date.now() - t0) / 1000).toFixed(0)}s`);
  }
}));
// poster: the frame at window.__video.poster (or 2.5s)
const pp = await b.newPage({ viewport: { width: 1920, height: 1080 } });
await pp.goto("file://" + html + "?render=1"); await pp.evaluate(() => document.fonts.ready);
await pp.evaluate(() => window.__video.seek(window.__video.poster ?? 2.5));
await pp.screenshot({ path: `${work}.poster.jpg`, type: "jpeg", quality: 88 });
await b.close();
execFileSync("ffmpeg", ["-y", "-loglevel", "error", "-framerate", String(FPS), "-i", `${dir}/%06d.jpg`,
  "-i", `${work}.m4a`, "-i", `${work}.vtt`, "-map", "0:v", "-map", "1:a", "-map", "2:s",
  "-c:v", "libx264", "-preset", "medium", "-crf", "20", "-pix_fmt", "yuv420p", "-profile:v", "high", "-c:a", "copy", "-c:s", "mov_text",
  "-metadata:s:s:0", "language=eng", "-movflags", "+faststart", "-t", String(D), outMp4]);
rmSync(dir, { recursive: true, force: true });
console.log("done", outMp4, ((Date.now() - t0) / 1000).toFixed(0) + "s");
