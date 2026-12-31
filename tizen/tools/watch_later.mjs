#!/usr/bin/env node
// Reads the YouTube Watch Later pages of Alex and Riley on the Mac mini and sends the newest videos to Watch Tonight, for
// the Frame's Watch later tray (Riley's list shows on Riley's view, Alex's on the others). YouTube's API returns that list empty for every app, so this opens the page in Chrome. It only reads.
//   watch_later.mjs [--dry]      --dry prints the count and sends nothing
//
// Each account has its own Chrome profile, signed in by hand (install_watch_later.sh --sign-in [riley]). Riley's is skipped
// until it exists. Chrome is started here without
// --use-mock-keychain or --password-store (agent-browser and Playwright add them), since those wipe the saved login,
// and is driven over a pipe, so no port is open on a signed-in browser. Titles and cookies are never logged.
import { spawn } from "node:child_process";
import { existsSync, readFileSync, readlinkSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";

const env = process.env;
const CHROME = env.WL_CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const HOME = env.WL_HOME ?? homedir();
const ACCOUNTS = [
  { name: "alex", profile: join(HOME, ".chrome-youtube-wl"), query: "", signIn: "--sign-in" },
  { name: "riley", profile: join(HOME, ".chrome-youtube-wl-riley"), query: "?account=riley", signIn: "--sign-in riley", optional: true },
];
const PAGE = env.WL_PAGE ?? "https://www.youtube.com/playlist?list=WL";
const POST = env.WL_POST ?? "https://your-deployment.convex.site/youtube/saved";
const KEY_FILE = join(homedir(), ".watch-tonight", "api-key");
const KEY = env.WT_API_KEY ?? (existsSync(KEY_FILE) ? readFileSync(KEY_FILE, "utf8").trim() : "");
const MAX = 50;
const dry = process.argv.includes("--dry");

const log = (text) => console.log(`${new Date().toISOString()} ${text}`);
const sleep = (ms) => new Promise((done) => setTimeout(done, ms));
const pause = (ms) => new Promise((done) => setTimeout(done, ms).unref()); // doesn't keep this script running

/** Runs in the page: null until it has loaded, then whether it's signed in and its videos in the page's order. */
function readPage() {
  if (document.readyState !== "complete" || !window.ytcfg || !window.ytInitialData) return null;
  const tabs = window.ytInitialData.contents?.twoColumnBrowseResultsRenderer?.tabs ?? [];
  const list = tabs
    .flatMap((tab) => tab.tabRenderer?.content?.sectionListRenderer?.contents ?? [])
    .flatMap((section) => section.itemSectionRenderer?.contents ?? [])
    .map((item) => item.playlistVideoListRenderer)
    .find(Boolean);
  const text = (field) => field?.simpleText ?? (field?.runs ?? []).map((run) => run.text).join("");
  return {
    signedIn: window.ytcfg.get("LOGGED_IN") === true,
    found: Boolean(list),
    videos: (list?.contents ?? [])
      .map((item) => item.playlistVideoRenderer)
      .filter((video) => video?.videoId && video.isPlayable !== false)
      .map((video) => ({
        videoId: video.videoId,
        title: text(video.title).slice(0, 300),
        channelTitle: text(video.shortBylineText).slice(0, 200),
        ...(text(video.lengthText) ? { length: text(video.lengthText) } : {}),
      })),
  };
}

/** Is a Chrome window open on the profile (someone signing in)? Its lock is a link to "<host>-<pid>". */
function profileInUse(profile) {
  try {
    process.kill(Number(readlinkSync(join(profile, "SingletonLock")).split("-").pop()), 0);
    return true;
  } catch {
    return false;
  }
}

async function readWatchLater(profile) {
  const args = ["--headless=new", "--remote-debugging-pipe", `--user-data-dir=${profile}`, "--no-first-run", "--no-default-browser-check", "--mute-audio"];
  const chrome = spawn(CHROME, [...args, ...(env.WL_CHROME_ARGS?.split(" ") ?? []), "about:blank"], { stdio: ["ignore", "ignore", "ignore", "pipe", "pipe"] });
  const waiting = new Map();
  const exited = new Promise((done) => {
    const end = (error) => {
      for (const { reject } of waiting.values()) reject(new Error(`Chrome stopped (${error})`));
      waiting.clear();
      done();
    };
    chrome.on("exit", end);
    chrome.on("error", end);
  });
  const [, , , toChrome, fromChrome] = chrome.stdio;
  toChrome.on("error", () => {});
  let buffer = "";
  fromChrome.setEncoding("utf8").on("data", (chunk) => {
    const parts = (buffer + chunk).split("\0");
    buffer = parts.pop();
    for (const part of parts) {
      const message = JSON.parse(part);
      const call = waiting.get(message.id);
      if (!call) continue;
      waiting.delete(message.id);
      if (message.error) call.reject(new Error(message.error.message));
      else call.resolve(message.result);
    }
  });
  let id = 0;
  const send = (method, params = {}, sessionId) =>
    new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error(`${method}: no answer`)), 30_000);
      const settle = (fn) => (value) => (clearTimeout(timer), fn(value));
      waiting.set(++id, { resolve: settle(resolve), reject: settle(reject) });
      toChrome.write(JSON.stringify({ id, method, params, sessionId }) + "\0");
    });

  try {
    const { targetId } = await send("Target.createTarget", { url: PAGE });
    const { sessionId } = await send("Target.attachToTarget", { targetId, flatten: true });
    for (let i = 0; i < 45; i++) {
      await sleep(1000);
      // A page that is still navigating can refuse one read.
      const answer = await send("Runtime.evaluate", { expression: `(${readPage})()`, returnByValue: true }, sessionId).catch(() => null);
      if (answer?.result?.value) return answer.result.value;
    }
    throw new Error("The page never finished loading");
  } finally {
    // A clean quit, so that Chrome writes its cookies back.
    await send("Browser.close").catch(() => {});
    if (!(await Promise.race([exited.then(() => true), pause(20_000)]))) chrome.kill("SIGTERM");
  }
}

/** Some videos, mostly older ones, have no wide picture; the TV then uses the small one, which every video has. */
async function hasWidePicture({ videoId }) {
  const res = await fetch(`https://i.ytimg.com/vi/${videoId}/hq720.jpg`, { method: "HEAD" }).catch(() => null);
  return res?.status !== 404;
}

async function post(account, body) {
  const res = await fetch(POST + account.query, { method: "POST", headers: { "Content-Type": "application/json", Authorization: `Bearer ${KEY}` }, body: JSON.stringify(body) });
  if (!res.ok) throw new Error(`Watch Tonight answered ${res.status}: ${(await res.text()).slice(0, 200)}`);
}

async function sync(account) {
  const { name, profile, signIn } = account;
  // Without this, Chrome would make a new, signed-out profile.
  if (!existsSync(profile)) {
    if (account.optional) return;
    throw new Error(`No Chrome profile at ${profile}; run install_watch_later.sh ${signIn}`);
  }
  if (profileInUse(profile)) return log(`${name}: Chrome is open on the Watch Later profile; skipped`);
  const page = await readWatchLater(profile);
  if (!page.signedIn) {
    if (!dry) await post(account, { needsSignIn: true });
    throw new Error(`Signed out of YouTube; run install_watch_later.sh ${signIn}`);
  }
  // An empty list and a page whose layout changed look alike, so neither replaces the last good one.
  if (!page.videos.length) throw new Error(page.found ? "Watch Later is empty; kept the last list" : "No list on the page; its layout may have changed");
  const videos = await Promise.all(page.videos.slice(0, MAX).map(async (video) => ({ ...video, ...((await hasWidePicture(video)) ? {} : { smallPicture: true }) })));
  if (!dry) await post(account, { videos });
  log(`${name}: ${dry ? "Read" : "Sent"} ${videos.length} of the ${page.videos.length} videos on the page`);
}

// One after the other; one account's trouble doesn't stop the other.
for (const account of ACCOUNTS) {
  await sync(account).catch((error) => {
    log(`${account.name}: failed: ${error.message}`);
    process.exitCode = 1;
  });
}
