// POST /api/load  {"code": "ABCDE-12345"}  ->  {"data": "SOL1:...", "meta": {"n", "play", "worth", "rb", "at"}}
// "meta.n" is the save's number (0: saved before the numbers, 1.10 D1).
// The code goes in the body, never the address, so no request log holds it.
// A save stays until it expires, so it can be restored again (the game's own
// restore guard stops a copy rewinding the game it came from).

import { allowed, body, normCode, readMeta, redis, reply, storeReady } from "../lib/cloud.js";

export default async function handler(req, res, fetcher = fetch) {
  if (req.method !== "POST") return reply(res, 405, { error: "post_only" });
  if (!storeReady()) return reply(res, 503, { error: "not_set_up" });
  try {
    if (!(await allowed(req, "load", fetcher))) return reply(res, 429, { error: "too_many" });
    const code = normCode(body(req).code);
    if (!code) return reply(res, 400, { error: "bad_code" });
    // The number first: a save landing in between then gives the new game an
    // old number (asked later), never an old game the new number (which
    // would let its next save overwrite without asking).
    const [m, data] = await redis([["GET", `m:${code}`], ["GET", `s:${code}`]], fetcher);
    if (typeof data !== "string") return reply(res, 404, { error: "not_found" });
    return reply(res, 200, { data, meta: readMeta(m) || { n: 0, play: 0, worth: 0, rb: 0, at: 0 } });
  } catch {
    return reply(res, 503, { error: "store_down" });
  }
}
