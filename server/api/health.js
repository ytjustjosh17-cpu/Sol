// GET /api/health  ->  {"ok": true, "store": true}
// For checking the set-up in a browser: "store" is false until the Upstash
// Redis storage is connected in Vercel. Holds nothing else.

import { reply, storeReady } from "../lib/cloud.js";

export default function handler(req, res) {
  return reply(res, 200, { ok: true, store: storeReady() });
}
