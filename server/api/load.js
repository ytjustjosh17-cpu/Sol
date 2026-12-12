// POST /api/load  {"code": "ABCDE-12345"}  ->  {"data": "SOL1:..."}
// The code goes in the body, never the address, so no request log holds it.
// A save stays until it expires, so it can be restored again (the game's own
// restore guard stops a copy rewinding the game it came from).

import { allowed, body, normCode, redis, reply, storeReady } from "../lib/cloud.js";

export default async function handler(req, res, fetcher = fetch) {
  if (req.method !== "POST") return reply(res, 405, { error: "post_only" });
  if (!storeReady()) return reply(res, 503, { error: "not_set_up" });
  try {
    if (!(await allowed(req, "load", fetcher))) return reply(res, 429, { error: "too_many" });
    const code = normCode(body(req).code);
    if (!code) return reply(res, 400, { error: "bad_code" });
    const [data] = await redis([["GET", `s:${code}`]], fetcher);
    if (typeof data !== "string") return reply(res, 404, { error: "not_found" });
    return reply(res, 200, { data });
  } catch {
    return reply(res, 503, { error: "store_down" });
  }
}
