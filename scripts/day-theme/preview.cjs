/* eslint-disable @typescript-eslint/no-require-imports */
// Pictures of the Frame app on a given day, using the files in public/day/ rather than the live website's:
//   node scripts/day-theme/preview.cjs 2027-02-14 /tmp/day [HH:MM]
// Writes hero-1, -2 and -3.png (the TV tab on the day's slide, as it moves), full.png (that slide opened) and movies.png (another tab).
const { chromium } = require("playwright");
const fs = require("node:fs"), path = require("node:path");

const [date, out = "/tmp/day", time = "19:40"] = process.argv.slice(2);
const root = path.resolve(__dirname, "../..");
fs.mkdirSync(out, { recursive: true });
(async () => {
  const browser = await chromium.launch({ args: ["--disable-web-security", "--allow-file-access-from-files"] });
  const context = await browser.newContext({ viewport: { width: 1920, height: 1080 }, timezoneId: "America/Los_Angeles" });
  const page = await context.newPage();
  let failed = false;
  page.on("pageerror", (e) => { failed = true; console.error("page error:", e.message); });
  await page.route("https://tv.example.com/day/**", (route) => {
    const file = path.join(root, "public", new URL(route.request().url()).pathname);
    return fs.existsSync(file) ? route.fulfill({ path: file }) : route.fulfill({ status: 404 });
  });
  await page.addInitScript((at) => {
    const Real = Date, offset = new Real(at).getTime() - Real.now();
    window.Date = class extends Real {
      constructor(...a) { if (a.length) super(...a); else super(Real.now() + offset); }
      static now() { return Real.now() + offset; }
    };
  }, `${date}T${time}:00`);
  const shot = (name) => page.screenshot({ path: path.join(out, name + ".png") });
  await page.goto("file://" + path.join(root, "tizen/index.html"));
  await page.waitForFunction(() => window.WT.day.today() && document.querySelector("#hero-text"), null, { timeout: 20000 });
  await page.waitForTimeout(3000);
  for (let i = 0; i < 9 && !(await page.$('#hero-buttons [data-on="dayOpen"]')); i++) {
    await page.keyboard.press("ArrowRight");
    await page.waitForTimeout(900);
  }
  // The slide as it moves: it opens on the first, and the other tabs' slides give it about nine seconds.
  await shot("hero-1");
  // A picture that can't be read takes itself off the page, so a missing layer is easy to miss by eye.
  const gone = await page.evaluate(() => {
    const live = window.WT.day.today().slide.live, pics = live.layers ? live.layers.filter((l) => l.src).map((l) => l.src) : [live.back, live.front].filter(Boolean);
    const there = [...document.querySelectorAll("#screen .day-live img")].map((i) => i.src);
    return pics.filter((src) => !there.some((s) => s.endsWith(src)));
  });
  if (gone.length) { failed = true; console.error("these pictures don't draw (broken SVG?):", gone.join(", ")); }
  await page.waitForTimeout(3000);
  await shot("hero-2");
  await page.waitForTimeout(5000);
  await shot("hero-3");
  await page.keyboard.press("Enter");
  await page.waitForTimeout(1000);
  await shot("full");
  await page.evaluate(() => { window.WT.nav.onBack(); window.WT.app.select("movies"); });
  await page.waitForTimeout(2500);
  await shot("movies");
  await browser.close();
  console.log("wrote hero-1.png, hero-2.png, hero-3.png, full.png, movies.png to " + out);
  process.exit(failed ? 1 : 0);
})();
