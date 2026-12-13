// POST /api/save  {"data": "SOL1:...", "code"?: "ABCDE-12345"}  ->  {"code": "ABCDE12345", "days": 90, "kept": true|false}
// Stores the game's backup code. With the code of a save still kept, that
// save is replaced and kept another 90 days ("kept": true), so one code
// follows a game across devices. Otherwise a new random code is made: a
// player can never choose a code.

import { SAVE_DAYS, allowed, body, goodSave, newCode, normCode, redis, reply, storeReady } from "../lib/cloud.js";

export default async function handler(req, res, fetcher = fetch) {
  if (req.method !== "POST") return reply(res, 405, { error: "post_only" });
  if (!storeReady()) return reply(res, 503, { error: "not_set_up" });
  try {
    if (!(await allowed(req, "save", fetcher))) return reply(res, 429, { error: "too_many" });
    const b = body(req);
    const data = b.data;
    if (!goodSave(data)) return reply(res, 400, { error: "bad_save" });
    const ex = String(SAVE_DAYS * 86400);
    const old = b.code === undefined ? "" : normCode(b.code);
    if (old) {
      // XX: only a save that is still there is replaced (an expired code gets a new one).
      const [ok] = await redis([["SET", `s:${old}`, data, "EX", ex, "XX"]], fetcher);
      if (ok === "OK") return reply(res, 200, { code: old, days: SAVE_DAYS, kept: true });
    }
    for (let i = 0; i < 5; i++) {
      const code = newCode();
      // NX: a code is never reused while it is still stored.
      const [ok] = await redis([["SET", `s:${code}`, data, "EX", ex, "NX"]], fetcher);
      if (ok === "OK") return reply(res, 200, { code, days: SAVE_DAYS, kept: false });
    }
    return reply(res, 500, { error: "try_again" });
  } catch {
    return reply(res, 503, { error: "store_down" });
  }
}
