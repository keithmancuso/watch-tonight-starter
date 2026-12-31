// Candidate stories for the News front page: the newest items from several outlets' RSS feeds, grouped by outlet.
// Usage: node front/headlines.mjs [hours=24] > work/headlines.json
// Fetched with curl, which goes through the container's proxy (Node's fetch doesn't, and some feeds then come back empty).
// All of these answered from the cloud container on 2026-12-31 (CNBC's feed 403s; apnews.com has no feed).
const FEEDS = [
  ["BBC", "https://feeds.bbci.co.uk/news/rss.xml"],
  ["BBC World", "https://feeds.bbci.co.uk/news/world/rss.xml"],
  ["The Guardian", "https://www.theguardian.com/world/rss"],
  ["PBS NewsHour", "https://www.pbs.org/newshour/feeds/rss/headlines"],
  ["CBS News", "https://www.cbsnews.com/latest/rss/main"],
  ["Al Jazeera", "https://www.aljazeera.com/xml/rss/all.xml"],
  ["New York Times", "https://rss.nytimes.com/services/xml/rss/nyt/HomePage.xml"],
  ["Washington Post", "https://feeds.washingtonpost.com/rss/national"],
  ["NYT Business", "https://rss.nytimes.com/services/xml/rss/nyt/Business.xml"],
  ["NYT Technology", "https://rss.nytimes.com/services/xml/rss/nyt/Technology.xml"],
  ["NYT Science", "https://rss.nytimes.com/services/xml/rss/nyt/Science.xml"],
  ["NYT Sports", "https://rss.nytimes.com/services/xml/rss/nyt/Sports.xml"],
];
import { execFile } from "node:child_process";
import { promisify } from "node:util";
const run = promisify(execFile);
const hours = +(process.argv[2] || 24), since = Date.now() - hours * 3600e3;
const strip = s => (s || "").replace(/<!\[CDATA\[|\]\]>/g, "").replace(/<[^>]+>/g, "")
  .replace(/&amp;/g, "&").replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n)).replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
  .replace(/&apos;/g, "'").replace(/&oacute;/g, "ó").replace(/&eacute;/g, "é").replace(/&aacute;/g, "á").replace(/&ntilde;/g, "ñ").replace(/&quot;/g, '"').replace(/&lt;/g, "<").replace(/&gt;/g, ">").trim();
const tag = (item, t) => strip((item.match(new RegExp(`<${t}[^>]*>([\\s\\S]*?)</${t}>`)) || [])[1]);
const out = [];
await Promise.all(FEEDS.map(async ([outlet, url]) => {
  try {
    const { stdout: xml } = await run("curl", ["-fsSL", "-m", "20", "-A", "Mozilla/5.0 (news-video)", url], { maxBuffer: 8 << 20 });
    const items = (xml.match(/<item[\s>][\s\S]*?<\/item>/g) || []).map(it => ({
      outlet, title: tag(it, "title"), summary: tag(it, "description").slice(0, 240), url: tag(it, "link"),
      published: tag(it, "pubDate") || tag(it, "dc:date"),
    })).filter(i => i.title && (!i.published || Date.parse(i.published) >= since));
    out.push(...items.slice(0, 25));
  } catch (e) { console.error(`${outlet}: ${e.message}`); }
}));
console.log(JSON.stringify(out, null, 1));
console.error(`${out.length} items from ${new Set(out.map(i => i.outlet)).size} feeds`);
