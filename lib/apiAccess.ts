/**
 * For the chat routes. This server holds no key of its own: the API key its caller sent goes on to the Convex HTTP
 * API, which decides (convex/access.ts).
 */

function callAPI(req: Request, path: string, body?: unknown) {
  const url = process.env.NEXT_PUBLIC_CONVEX_URL;
  if (!url) throw new Error("NEXT_PUBLIC_CONVEX_URL is not set");
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  const sent = req.headers.get("Authorization");
  if (sent) headers.Authorization = sent;
  const agent = req.headers.get("User-Agent");
  if (agent) headers["User-Agent"] = agent; // so the server's "no API key" line names the real caller
  return fetch(url.replace(/\.convex\.cloud\/?$/, ".convex.site") + path, {
    method: body === undefined ? "GET" : "POST",
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
    cache: "no-store",
  });
}

/** For routes that cost money (the chats). Returns the answer to send when the caller may not in, or null. */
export async function refuseStrangers(req: Request): Promise<Response | null> {
  const res = await callAPI(req, "/access").catch(() => null);
  if (res?.ok) return null;
  return res?.status === 401
    ? Response.json({ error: "This needs the Watch Tonight API key" }, { status: 401 })
    : Response.json({ error: "Can't check your API key right now" }, { status: 503 });
}

/** Calls the Convex HTTP API (convex/http.ts) as `req`'s caller. Throws with the server's own message when it refuses. */
export async function convexAPI<T>(req: Request, path: string, body?: unknown): Promise<T> {
  const res = await callAPI(req, path, body);
  const json = await res.json().catch(() => null);
  if (!res.ok) throw new Error(json?.error ?? `HTTP ${res.status}`);
  return json as T;
}
