// Pure helpers for show artwork: read an image's size from its first bytes and
// find wide (16:9-ish) art on TVMaze. No Convex imports, so the same code runs
// in `convex/thumbnails.ts` and in one-off scripts.
//
// Every tile in every app is a 16:9 landscape crop. Portrait posters (2:3) and
// thin banners (5:1) lose heads and cut through title lettering there, so only
// art in WIDE_MIN..WIDE_MAX and at least MIN_WIDTH pixels wide counts as good.

export const WIDE_MIN = 1.45;
export const WIDE_MAX = 2.1;
export const MIN_WIDTH = 320;
// Wider art isn't worth it: Vercel's image resizer hands huge sources back untouched (The Good Daughter's
// 10968x6342 TVMaze background came through at 5.9 MB), and the Frame TV then decodes all 70 MP of it.
export const MAX_WIDTH = 4096;

const TVMAZE = "https://api.tvmaze.com";

export type Size = { width: number; height: number };

export function isWide(size: Size | null): boolean {
  if (!size || size.height === 0) return false;
  const ratio = size.width / size.height;
  return ratio >= WIDE_MIN && ratio <= WIDE_MAX && size.width >= MIN_WIDTH && size.width <= MAX_WIDTH;
}

/** Width and height from a JPEG, PNG, GIF or WebP header, or null. */
export function imageSize(b: Uint8Array): Size | null {
  const u16be = (i: number) => (b[i] << 8) | b[i + 1];
  const u16le = (i: number) => b[i] | (b[i + 1] << 8);
  const u24le = (i: number) => b[i] | (b[i + 1] << 8) | (b[i + 2] << 16);
  const u32be = (i: number) => ((b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3]) >>> 0;
  if (b.length < 24) return null;
  // PNG
  if (b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) {
    return { width: u32be(16), height: u32be(20) };
  }
  // GIF
  if (b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46) {
    return { width: u16le(6), height: u16le(8) };
  }
  // WebP
  if (b[0] === 0x52 && b[1] === 0x49 && b[8] === 0x57 && b[9] === 0x45) {
    const chunk = String.fromCharCode(b[12], b[13], b[14], b[15]);
    if (chunk === "VP8X") return { width: u24le(24) + 1, height: u24le(27) + 1 };
    if (chunk === "VP8 ") return { width: u16le(26) & 0x3fff, height: u16le(28) & 0x3fff };
    if (chunk === "VP8L") {
      const bits = b[21] | (b[22] << 8) | (b[23] << 16) | (b[24] << 24);
      return { width: (bits & 0x3fff) + 1, height: ((bits >> 14) & 0x3fff) + 1 };
    }
    return null;
  }
  // JPEG: walk segments to the first start-of-frame marker.
  if (b[0] === 0xff && b[1] === 0xd8) {
    let i = 2;
    while (i + 9 < b.length) {
      if (b[i] !== 0xff) { i++; continue; }
      const marker = b[i + 1];
      if (marker === 0xff) { i++; continue; }
      if (marker === 0xd8 || marker === 0x01 || (marker >= 0xd0 && marker <= 0xd7)) { i += 2; continue; }
      const isSOF = marker >= 0xc0 && marker <= 0xcf && marker !== 0xc4 && marker !== 0xc8 && marker !== 0xcc;
      if (isSOF) return { width: u16be(i + 7), height: u16be(i + 5) };
      i += 2 + u16be(i + 2);
    }
  }
  return null;
}

/** Fetches an image and returns its size, or null if it fails or isn't an image. */
export async function fetchImageSize(url: string): Promise<Size | null> {
  if (!/^https?:\/\//.test(url)) return null;
  try {
    const res = await fetch(url, { headers: { Accept: "image/*" } });
    if (!res.ok) return null;
    const type = res.headers.get("content-type") ?? "";
    if (type && !type.startsWith("image/") && !type.includes("octet-stream")) return null;
    return imageSize(new Uint8Array(await res.arrayBuffer()));
  } catch {
    return null;
  }
}

export function normalizeTitle(title: string) {
  return title
    .toLowerCase()
    .replace(/&/g, "and")
    .replace(/\s*\((19|20)\d{2}\)\s*$/, "")
    .replace(/[^a-z0-9]/g, "");
}

type TvMazeShow = {
  id: number;
  name: string;
  premiered: string | null;
  image: { original: string } | null;
  weight?: number;
};
type TvMazeImage = {
  type: string | null;
  main: boolean;
  resolutions: { original: { url: string; width?: number; height?: number } };
};

async function getJSON<T>(url: string): Promise<T | null> {
  try {
    const res = await fetch(url, { headers: { Accept: "application/json" } });
    if (!res.ok) return null;
    return (await res.json()) as T;
  } catch {
    return null;
  }
}

/** The numeric image id in a TVMaze image URL (".../original_untouched/642/1606557.jpg" → "1606557"). */
function tvmazeImageId(url: string | undefined) {
  return url?.match(/static\.tvmaze\.com\/uploads\/images\/[^/]+\/\d+\/(\d+)\./)?.[1];
}

/**
 * Finds the TVMaze show for a title. When the current thumbnail is a TVMaze
 * poster, the show that owns that poster wins (exact, survives remakes);
 * otherwise an exact-title match, newest premiere first.
 */
async function findTvMazeShow(title: string, currentThumb?: string): Promise<TvMazeShow | null> {
  const results = await getJSON<{ show: TvMazeShow }[]>(`${TVMAZE}/search/shows?q=${encodeURIComponent(title)}`);
  const shows = (results ?? []).map((r) => r.show);
  const posterId = tvmazeImageId(currentThumb);
  if (posterId) {
    const owner = shows.find((s) => tvmazeImageId(s.image?.original) === posterId);
    if (owner) return owner;
  }
  const wanted = normalizeTitle(title);
  const exact = shows.filter((s) => normalizeTitle(s.name) === wanted);
  exact.sort((a, b) => (b.premiered ?? "").localeCompare(a.premiered ?? ""));
  return exact[0] ?? null;
}

/** The best wide TVMaze artwork for a show (backgrounds, main one first), or null. */
export async function findWideArt(title: string, currentThumb?: string): Promise<string | null> {
  const show = await findTvMazeShow(title, currentThumb);
  if (!show) return null;
  const images = await getJSON<TvMazeImage[]>(`${TVMAZE}/shows/${show.id}/images`);
  const candidates = (images ?? [])
    .filter((img) => img.type === "background")
    .map((img) => img.resolutions.original)
    .filter((o) => isWide(o.width && o.height ? { width: o.width, height: o.height } : null));
  // TVMaze lists the main background first; keep that order.
  const mainFirst = (images ?? [])
    .filter((img) => img.type === "background" && img.main)
    .map((img) => img.resolutions.original.url);
  candidates.sort((a, b) => Number(mainFirst.includes(b.url)) - Number(mainFirst.includes(a.url)));
  return candidates[0]?.url ?? null;
}
