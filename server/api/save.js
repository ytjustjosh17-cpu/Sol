// POST /api/save  {"data": "SOL1:...", "code"?: "ABCDE-12345", "base"?: 3, "force"?: true,
//                  "meta"?: {"play": s, "worth": £, "rb": n}, "id"?: 16 hex, "sent"?: [ids]}
//   -> 200 {"code": "ABCDE12345", "days": 90, "kept": true|false, "n": 4}
//   -> 409 {"error": "newer", "cloud": {"n", "play", "worth", "rb", "at"}}
// Stores the game's backup code. With the code of a save still kept, that
// save is replaced and kept another 90 days ("kept": true), so one code
// follows a game across devices. Otherwise a new random code is made: a
// player can never choose a code.
// 1.10 D1, no silent overwrites: each save under a code is numbered ("n").
// A device sends the number it last saw ("base"); if the cloud holds a later
// one (another device saved since), nothing is replaced and the cloud's
// plain facts come back, so the game can ask which to keep ("force" then
// replaces it). A save from before the numbers counts as unknown: asked too.
// "id" is a random number for this upload, "sent" those of uploads whose
// answer never came: if the cloud's save is one of them, it is this device's
// own and is replaced as usual.

import { SAVE_DAYS, allowed, body, cleanId, cleanMeta, goodSave, newCode, normCode, ownUpload, readMeta, redis, reply, storeReady } from "../lib/cloud.js";

export default async function handler(req, res, fetcher = fetch) {
  if (req.method !== "POST") return reply(res, 405, { error: "post_only" });
  if (!storeReady()) return reply(res, 503, { error: "not_set_up" });
  let locked = "";
  try {
    if (!(await allowed(req, "save", fetcher))) return reply(res, 429, { error: "too_many" });
    const b = body(req);
    const data = b.data;
    if (!goodSave(data)) return reply(res, 400, { error: "bad_save" });
    const ex = String(SAVE_DAYS * 86400);
    const meta = cleanMeta(b.meta);
    const base = Number.isInteger(b.base) && b.base >= 0 ? b.base : 0;
    const id = cleanId(b.id);
    const mark = id ? { id } : {};
    const old = b.code === undefined ? "" : normCode(b.code);
    if (old) {
      // One save at a time under a code: two at the same moment both read the
      // same number, and the second replaced the first without asking. The
      // lock goes by itself if this run dies.
      const [got] = await redis([["SET", `lk:${old}`, "1", "EX", "10", "NX"]], fetcher);
      if (got !== "OK") return reply(res, 503, { error: "store_down" });
      locked = old;
      const [cur, m] = await redis([["GET", `s:${old}`], ["GET", `m:${old}`]], fetcher);
      if (typeof cur === "string") {
        const prev = readMeta(m);   // null: saved before the numbers
        if (b.force !== true && (prev === null || prev.n > base) && !ownUpload(m, b.sent)) {
          return reply(res, 409, { error: "newer", cloud: prev || { n: 0, play: 0, worth: 0, rb: 0, at: 0 } });
        }
        const n = (prev ? prev.n : 0) + 1;
        const mj = JSON.stringify({ n, ...meta, ...mark, at: Math.floor(Date.now() / 1000) });
        // XX: only a save that is still there is replaced (one that expired a moment ago gets a new code below).
        const [ok] = await redis([["SET", `s:${old}`, data, "EX", ex, "XX"], ["SET", `m:${old}`, mj, "EX", ex]], fetcher);
        if (ok === "OK") return reply(res, 200, { code: old, days: SAVE_DAYS, kept: true, n });
      }
    }
    const mj = JSON.stringify({ n: 1, ...meta, ...mark, at: Math.floor(Date.now() / 1000) });
    for (let i = 0; i < 5; i++) {
      const code = newCode();
      // NX: a code is never reused while it is still stored.
      const [ok] = await redis([["SET", `s:${code}`, data, "EX", ex, "NX"]], fetcher);
      if (ok === "OK") {
        await redis([["SET", `m:${code}`, mj, "EX", ex]], fetcher);
        return reply(res, 200, { code, days: SAVE_DAYS, kept: false, n: 1 });
      }
    }
    return reply(res, 500, { error: "try_again" });
  } catch {
    return reply(res, 503, { error: "store_down" });
  } finally {
    if (locked) await redis([["DEL", `lk:${locked}`]], fetcher).catch(() => {});
  }
}
