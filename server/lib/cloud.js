// Sol cloud save: the shared rules for the two endpoints.
//
// A save is the game's own backup code (it starts with "SOL1:"), stored under
// a random restore code for SAVE_DAYS days. No accounts, no names, no device
// ids. Nothing here logs a save, a code or an address.
//
// Storage: Upstash Redis over its REST API, added in Vercel (Storage, or the
// Marketplace), which sets its own keys as environment variables. Both of
// Vercel's names for them work.

import { createHash, randomInt } from "node:crypto";

export const SAVE_DAYS = 90;
export const MAX_SAVE = 900_000;          // characters of backup code (Upstash's free plan takes 1 MB a request)
export const CODE_LEN = 10;               // 10 characters of 32: about 50 bits, one in a million billion to guess
export const ALPHABET = "0123456789ABCDEFGHJKMNPQRSTVWXYZ";   // no I, L, O, U
export const PREFIX = "SOL1:";
export const LIMITS = { save: 20, load: 30 };   // requests an hour from one address
const HOUR = 3600;

// The store's address and key, as Vercel named them: KV_REST_API_URL and
// KV_REST_API_TOKEN, UPSTASH_REDIS_REST_URL and _TOKEN, or either with the
// custom prefix chosen when connecting it (e.g. SOL_SAVES_KV_REST_API_URL).
// Never the read-only key.
export function findStore(env = process.env) {
  const names = Object.keys(env).sort();
  for (const [u, t] of [["KV_REST_API_URL", "KV_REST_API_TOKEN"], ["UPSTASH_REDIS_REST_URL", "UPSTASH_REDIS_REST_TOKEN"]]) {
    for (const n of names) {
      if (n !== u && !n.endsWith("_" + u)) continue;
      const tn = n.slice(0, n.length - u.length) + t;
      const url = env[n] || "";
      const token = env[tn] || "";
      if (url.startsWith("https://") && token) return { url: url.replace(/\/$/, ""), token };
    }
  }
  return null;
}

function store() {
  return findStore();
}

export function storeReady() {
  return store() !== null;
}

// Several Redis commands in one request; returns their results in order.
export async function redis(cmds, fetcher = fetch) {
  const s = store();
  if (!s) throw new Error("no store");
  const r = await fetcher(`${s.url}/pipeline`, {
    method: "POST",
    headers: { Authorization: `Bearer ${s.token}`, "Content-Type": "application/json" },
    body: JSON.stringify(cmds),
  });
  if (!r.ok) throw new Error(`store ${r.status}`);
  const out = await r.json();
  return out.map((x) => {
    if (x && x.error) throw new Error("store error");
    return x ? x.result : null;
  });
}

export function newCode() {
  let c = "";
  for (let i = 0; i < CODE_LEN; i++) c += ALPHABET[randomInt(ALPHABET.length)];
  return c;
}

// What a player typed: spaces and dashes go, letters people mix up are read
// as the ones in the alphabet. "" when it can't be a code.
export function normCode(text) {
  if (typeof text !== "string" || text.length > 40) return "";
  const c = text.toUpperCase().replace(/[\s-]/g, "").replace(/O/g, "0").replace(/[IL]/g, "1").replace(/U/g, "V");
  if (c.length !== CODE_LEN) return "";
  for (const ch of c) if (!ALPHABET.includes(ch)) return "";
  return c;
}

// A save's plain facts (1.10 D1), only numbers: play time in seconds, net
// worth, rebirths. Shown when two devices disagree; nothing else is kept.
function num(v, hi) {
  const x = Number(v);
  return Number.isFinite(x) && x >= 0 ? Math.min(x, hi) : 0;
}
export function cleanMeta(m) {
  const o = m && typeof m === "object" ? m : {};
  return { play: Math.floor(num(o.play, 1e10)), worth: num(o.worth, 1e300), rb: Math.floor(num(o.rb, 1e6)) };
}
export function readMeta(text) {
  if (typeof text !== "string") return null;
  try {
    const j = JSON.parse(text);
    const n = Number(j.n);
    if (!Number.isInteger(n) || n < 1) return null;
    return { n, ...cleanMeta(j), at: Math.floor(num(j.at, 1e11)) };
  } catch {
    return null;
  }
}

// Each upload carries a random number of its own ("id"), kept beside the save.
// When the answer to an upload got lost, the device sends that id back
// ("sent"), so its own save is never taken for another device's. It is new
// for every upload: it says nothing about the device.
export function cleanId(v) {
  return typeof v === "string" && /^[0-9a-f]{16}$/.test(v) ? v : "";
}
export function ownUpload(text, sent) {
  if (typeof text !== "string" || !Array.isArray(sent)) return false;
  try {
    const id = cleanId(JSON.parse(text).id);
    return id !== "" && sent.slice(0, 8).some((s) => cleanId(s) === id);
  } catch {
    return false;
  }
}

export function goodSave(data) {
  return typeof data === "string" && data.startsWith(PREFIX) && data.length > PREFIX.length && data.length <= MAX_SAVE
    && /^[A-Za-z0-9+/=:]+$/.test(data);
}

// The address only as a hash, kept for an hour, to count requests.
function who(req) {
  // Vercel's own header first: it can't be set by the caller, unlike a plain x-forwarded-for.
  const h = (req.headers || {});
  const fwd = String(h["x-vercel-forwarded-for"] || h["x-real-ip"] || h["x-forwarded-for"] || "").split(",")[0].trim();
  const ip = fwd || (req.socket && req.socket.remoteAddress) || "unknown";
  return createHash("sha256").update("sol-cloud:" + ip).digest("hex").slice(0, 24);
}

// True when this address may make one more request of this kind this hour.
export async function allowed(req, kind, fetcher = fetch) {
  const key = `rl:${kind}:${who(req)}`;
  const [n] = await redis([["INCR", key], ["EXPIRE", key, String(HOUR), "NX"]], fetcher);
  return Number(n) <= LIMITS[kind];
}

export function reply(res, status, body) {
  res.statusCode = status;
  res.setHeader("Content-Type", "application/json");
  res.setHeader("Cache-Control", "no-store");
  res.end(JSON.stringify(body));
}

// The JSON body, whether Vercel parsed it or not. {} when it isn't one.
export function body(req) {
  let b = req.body;
  if (typeof b === "string") {
    try { b = JSON.parse(b); } catch { return {}; }
  }
  return b && typeof b === "object" ? b : {};
}
