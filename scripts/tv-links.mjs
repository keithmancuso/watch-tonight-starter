#!/usr/bin/env node
// Fills in the links that let the Frame TV app open a show directly in Prime Video and Paramount+.
//
//   node scripts/tv-links.mjs            what would change
//   node scripts/tv-links.mjs --write    save it to Convex
//   --all      include Completed, Abandoned and Not interested
//   --refresh  re-check Prime shows that already have Prime's id (keeps them on the season being watched)
//
// Prime's TV app opens a title only from its GTI (amzn1.dv.gti.…). primevideo.com's public pages carry it, one per
// season, so no sign-in is needed. Saved as https://www.primevideo.com/detail/<GTI>, which also works on the web and
// in the iPhone app. Paramount+'s TV app takes the show's web page, so that only needs a slug that really exists.

import { execFile } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const API = process.env.WT_API ?? "https://your-deployment.convex.site";
const KEY_FILE = join(homedir(), ".watch-tonight", "api-key");
const KEY = process.env.WT_API_KEY ?? (existsSync(KEY_FILE) ? readFileSync(KEY_FILE, "utf8").trim() : "");
const AUTH = KEY ? { Authorization: `Bearer ${KEY}` } : {};
const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Safari/537.36";
const GTI = /amzn1\.dv\.gti\.[0-9a-f-]{36}/;
const DONE = new Set(["completed", "abandoned", "not_interested"]);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// curl rather than fetch: Amazon answers Node's TLS fingerprint with a 503 far more often.
function curl(url) {
  return new Promise((resolve) => {
    execFile("curl", ["-sL", "-m", "40", "-A", UA, "-H", "Accept-Language: en-US", "-w", "\n%{http_code} %{url_effective}", url],
      { maxBuffer: 5e7 }, (_err, out = "") => {
        const cut = out.lastIndexOf("\n");
        const [code, finalURL] = out.slice(cut + 1).split(" ");
        resolve({ code, url: finalURL, html: out.slice(0, cut) });
      });
  });
}

async function page(url) {
  for (let i = 0; i < 4; i++) {
    const r = await curl(url);
    if (r.code === "200") return r;
    if (r.code === "404") return null;
    await sleep(1500 * (i + 1));
  }
  return null;
}

/** The JSON object starting at `at` in the page. */
function objectAt(html, at) {
  let depth = 0, inString = false;
  for (let i = at; i < html.length; i++) {
    const c = html[i];
    if (inString) { if (c === "\\") i++; else if (c === '"') inString = false; }
    else if (c === '"') inString = true;
    else if (c === "{") depth++;
    else if (c === "}" && --depth === 0) return JSON.parse(html.slice(at, i + 1));
  }
  return {};
}

export function titleKey(title) {
  return title.toLowerCase().replace(/&/g, "and").replace(/\((?:4k )?uhd\)/g, "").replace(/^the /, "").replace(/[^a-z0-9]/g, "");
}

/** A Prime detail page: the season it shows, plus links to the others. */
async function primePage(id) {
  const p = await page(`https://www.primevideo.com/detail/${id}`);
  const gti = p?.html.match(/"pageTitleId":"(amzn1\.dv\.gti\.[0-9a-f-]{36})"/)?.[1];
  if (!gti) return null;
  let self = {}, seasons = [];
  for (const m of p.html.matchAll(/"self":\{"amzn1/g)) self = { ...self, ...objectAt(p.html, m.index + 7) };
  const s = p.html.search(/"seasons":\{"amzn1/);
  if (s >= 0) seasons = Object.values(objectAt(p.html, s + 10)).flat();
  const me = self[gti] ?? {};
  return { gti, type: me.titleType, season: me.sequenceNumber, seasons };
}

async function primeSearch(title) {
  const p = await page(`https://www.primevideo.com/search/ref=atv_nb_sug?phrase=${encodeURIComponent(title)}`);
  if (!p) return null;
  for (const m of p.html.matchAll(/"entityType":"TV Show","gti":"(amzn1[^"]+)"/g)) {
    const t = p.html.slice(m.index, m.index + 9000).match(/"title":"((?:[^"\\]|\\.)*)","titleID"/);
    if (t && titleKey(JSON.parse(`"${t[1]}"`)) === titleKey(title)) return m[1];
  }
  return null;
}

/** The Prime link for the season Alex is on (season 1 if not started), or null. */
export async function primeLink(show) {
  const url = show.appUrl ?? "";
  const known = url.match(GTI)?.[0] ?? url.match(/\/(?:dp|product|detail)\/(?:[^/]+\/)?([A-Z0-9]{10,26})(?:[/?]|$)/)?.[1];
  let found = known ? await primePage(known) : null;
  if (found?.type !== "season") {
    const hit = await primeSearch(show.title);
    found = hit ? await primePage(hit) : null;
  }
  if (found?.type !== "season") return null;
  const want = Number(show.progress?.match(/\bS(\d+)/)?.[1] ?? 1);
  if (found.season !== want) {
    const other = found.seasons.find((s) => s.sequenceNumber === want);
    const id = other?.seasonLink?.match(/\/detail\/([^/?]+)/)?.[1];
    const there = id ? await primePage(id) : null;
    if (there?.season === want) found = there;
  }
  return { url: `https://www.primevideo.com/detail/${found.gti}`, note: `season ${found.season}` };
}

export async function paramountLink(show) {
  const slug = show.title.toLowerCase().replace(/&/g, "and").replace(/['’!.]/g, "").replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
  const p = await page(`https://www.paramountplus.com/shows/${slug}/`);
  // An unknown show redirects to /browse/.
  return p && /\/shows\/[^/]+\/?$/.test(p.url) ? { url: p.url, note: "show page" } : null;
}

async function main() {
  const write = process.argv.includes("--write"), all = process.argv.includes("--all"), refresh = process.argv.includes("--refresh");
  const body = await (await fetch(`${API}/shows`, { headers: AUTH })).json();
  const todo = (body.shows ?? body).filter((s) => {
    if (!all && DONE.has(s.status)) return false;
    if (s.service === "prime") return refresh || !GTI.test(s.appUrl ?? "");
    return s.service === "paramount" && !/paramountplus\.com\/(shows|movies)\//.test(s.appUrl ?? "");
  });
  const patches = [], missing = [];
  await Promise.all(Array.from({ length: 4 }, async () => {
    for (let show; (show = todo.shift());) {
      const link = await (show.service === "prime" ? primeLink : paramountLink)(show);
      if (!link) { missing.push(`${show.title} (${show.service})`); continue; }
      if (link.url === show.appUrl) continue;
      patches.push({ title: show.title, service: show.service, appUrl: link.url });
      console.log(`${show.service} · ${show.title} · ${show.progress ?? ""} → ${link.note} · ${link.url}`);
    }
  }));
  if (missing.length) console.log(`No link found: ${missing.join(", ")}`);
  console.log(`${patches.length} link(s) ${write ? "to save" : "would change (add --write to save)"}`);
  if (write && patches.length) {
    const r = await fetch(`${API}/update-shows`, {
      method: "POST", headers: { "Content-Type": "application/json", ...AUTH }, body: JSON.stringify({ patches }),
    });
    console.log(r.status, await r.text());
    if (!r.ok) process.exitCode = 1;
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) await main();
