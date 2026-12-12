// POST /api/save  {"data": "SOL1:..."}  ->  {"code": "ABCDE12345", "days": 90}
// Stores the game's backup code under a new random restore code.

import { SAVE_DAYS, allowed, body, goodSave, newCode, redis, reply, storeReady } from "../lib/cloud.js";

export default async function handler(req, res, fetcher = fetch) {
  if (req.method !== "POST") return reply(res, 405, { error: "post_only" });
  if (!storeReady()) return reply(res, 503, { error: "not_set_up" });
  try {
    if (!(await allowed(req, "save", fetcher))) return reply(res, 429, { error: "too_many" });
    const data = body(req).data;
    if (!goodSave(data)) return reply(res, 400, { error: "bad_save" });
    for (let i = 0; i < 5; i++) {
      const code = newCode();
      // NX: a code is never reused while it is still stored.
      const [ok] = await redis([["SET", `s:${code}`, data, "EX", String(SAVE_DAYS * 86400), "NX"]], fetcher);
      if (ok === "OK") return reply(res, 200, { code, days: SAVE_DAYS });
    }
    return reply(res, 500, { error: "try_again" });
  } catch {
    return reply(res, 503, { error: "store_down" });
  }
}
