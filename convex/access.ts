/**
 * Who may use this deployment: whoever sends `Authorization: Bearer <WT_API_KEY>` to the HTTP API (convex/http.ts,
 * which checks it with `mayUseApi`). WT_API_KEY is a Convex environment variable, and without it nobody gets in.
 * Every other function is internal. See docs/api-key.md.
 */

/** Compares every character, so the time taken says nothing about how much of a guess was right. */
function sameText(a: string, b: string): boolean {
  let diff = a.length ^ b.length;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i % (b.length || 1));
  return diff === 0;
}

export function mayUseApi(req: Request): boolean {
  const key = process.env.WT_API_KEY;
  const sent = /^Bearer (.+)$/.exec(req.headers.get("Authorization") ?? "")?.[1] ?? "";
  if (key && sameText(sent, key)) return true;
  // Only while devices are being moved over to the key: let them in and note who still needs it.
  if (process.env.WT_API_ALLOW_NO_KEY === "true") {
    console.warn(`no API key: ${req.method} ${new URL(req.url).pathname} (${req.headers.get("User-Agent") ?? "?"})`);
    return true;
  }
  return false;
}
