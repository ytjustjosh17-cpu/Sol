// Tests for Sol's cloud save, with a pretend Upstash in memory (no network).
// Run: node server/test/run.mjs   (tools/check_all.sh runs it when node is there)

import save from "../api/save.js";
import load from "../api/load.js";
import health from "../api/health.js";
import { ALPHABET, CODE_LEN, LIMITS, MAX_SAVE, SAVE_DAYS, findStore, normCode } from "../lib/cloud.js";

let fails = 0;
function ok(cond, what) {
  console.log(`${cond ? "PASS" : "FAIL"}  ${what}`);
  if (!cond) fails++;
}

// A pretend Upstash: SET (EX, NX), GET, INCR, EXPIRE over a Map.
const db = new Map();
const ttl = new Map();
let calls = [];
let down = false;
async function fakeFetch(url, opts) {
  if (down) return { ok: false, status: 500, json: async () => ({}) };
  ok(opts.headers.Authorization === "Bearer test-token" && url === "https://store.test/pipeline", "the store is called with its own key, on /pipeline");
  const cmds = JSON.parse(opts.body);
  calls.push(cmds);
  const out = cmds.map(([c, k, ...a]) => {
    if (c === "SET") {
      if (a.includes("NX") && db.has(k)) return { result: null };
      if (a.includes("XX") && !db.has(k)) return { result: null };
      db.set(k, a[0]);
      const ex = a.indexOf("EX");
      if (ex >= 0) ttl.set(k, Number(a[ex + 1]));
      return { result: "OK" };
    }
    if (c === "GET") return { result: db.has(k) ? db.get(k) : null };
    if (c === "INCR") { db.set(k, String(Number(db.get(k) || 0) + 1)); return { result: Number(db.get(k)) }; }
    if (c === "EXPIRE") { if (!ttl.has(k)) ttl.set(k, Number(a[0])); return { result: 1 }; }
    return { error: "unknown" };
  });
  return { ok: true, status: 200, json: async () => out };
}

function req(method, body, ip = "203.0.113.7") {
  return { method, body, headers: { "x-forwarded-for": ip }, socket: {} };
}
function res() {
  const r = { statusCode: 0, headers: {}, text: "" };
  r.setHeader = (k, v) => { r.headers[k.toLowerCase()] = v; };
  r.end = (t) => { r.text = t; };
  r.json = () => JSON.parse(r.text);
  return r;
}
const SAVE = "SOL1:1234:" + "H4sIAAAAAAAA/6tWKkktLlGyUlAqS8wpTlWqBQBn1kD9EQAAAA==";

// The store's keys under any of Vercel's names (a custom prefix too), never the read-only key.
ok(findStore({ KV_REST_API_URL: "https://a.test", KV_REST_API_TOKEN: "t" })?.url === "https://a.test", "finds KV_REST_API_URL and its key");
ok(findStore({ SOL_SAVES_KV_REST_API_URL: "https://b.test", SOL_SAVES_KV_REST_API_TOKEN: "t" })?.url === "https://b.test", "finds a prefixed pair (SOL_SAVES_KV_...)");
ok(findStore({ UPSTASH_REDIS_REST_URL: "https://c.test/", UPSTASH_REDIS_REST_TOKEN: "t" })?.url === "https://c.test", "finds UPSTASH_REDIS_REST_URL");
ok(findStore({ KV_REST_API_URL: "https://a.test", KV_REST_API_READ_ONLY_TOKEN: "r" }) === null && findStore({}) === null, "no key, or only the read-only key: not set up");

// Not set up yet: says so, never pretends.
let r = res();
await save(req("POST", { data: SAVE }), r, fakeFetch);
ok(r.statusCode === 503 && r.json().error === "not_set_up", "no storage connected: save says not set up");
r = res();
health(req("GET"), r);
ok(r.statusCode === 200 && r.json().store === false, "health shows the store missing");

process.env.KV_REST_API_URL = "https://store.test/";
process.env.KV_REST_API_TOKEN = "test-token";
r = res();
health(req("GET"), r);
ok(r.json().ok === true && r.json().store === true && r.headers["cache-control"] === "no-store", "health shows the store once connected");

// Save, then load on another device.
r = res();
await save(req("POST", { data: SAVE }), r, fakeFetch);
const code = r.json().code;
ok(r.statusCode === 200 && typeof code === "string" && code.length === CODE_LEN && [...code].every((c) => ALPHABET.includes(c)) && r.json().days === SAVE_DAYS, `save gives a ${CODE_LEN} character code (${code})`);
ok(ttl.get(`s:${code}`) === SAVE_DAYS * 86400, `the save expires after ${SAVE_DAYS} days`);
ok([...db.keys()].every((k) => k.startsWith("s:") || k.startsWith("rl:")) && ![...db.keys()].some((k) => k.includes("203.0.113.7")), "nothing stored but saves and hashed counters (no address)");
const pretty = code.slice(0, 5).toLowerCase() + " - " + code.slice(5);
r = res();
await load(req("POST", JSON.stringify({ code: pretty }), "198.51.100.9"), r, fakeFetch);
ok(r.statusCode === 200 && r.json().data === SAVE, "load by code (typed in small letters with a dash) gives the same save back");
r = res();
await load(req("POST", { code: "0000000000" }), r, fakeFetch);
ok(r.statusCode === 404 && r.json().error === "not_found", "an unknown code is not found");
ok(normCode("abcde-fghjk") === "ABCDEFGHJK" && normCode("oo1il-uvwxy") === "00111VVWXY" && normCode("short") === "" && normCode(42) === "", "codes are read the way people type them");

// One code follows a game: saving again with it replaces that save and keeps it 90 more days.
const SAVE2 = SAVE.replace("1234", "5678");
ttl.set(`s:${code}`, 5);
r = res();
await save(req("POST", { data: SAVE2, code: pretty }, "198.51.100.20"), r, fakeFetch);
ok(r.statusCode === 200 && r.json().code === code && r.json().kept === true && db.get(`s:${code}`) === SAVE2 && ttl.get(`s:${code}`) === SAVE_DAYS * 86400, "saving again with the code replaces that save and renews its 90 days");
r = res();
await save(req("POST", { data: SAVE, code: "ZZZZZ-ZZZZZ" }, "198.51.100.21"), r, fakeFetch);
ok(r.statusCode === 200 && r.json().code !== "ZZZZZZZZZZ" && r.json().kept === false && !db.has("s:ZZZZZZZZZZ"), "a code that isn't stored gets a new random one (nobody picks a code)");
r = res();
await save(req("POST", { data: SAVE, code: "bad!" }, "198.51.100.22"), r, fakeFetch);
ok(r.statusCode === 200 && r.json().kept === false, "a malformed code just gets a new one");

// Bad requests.
for (const [what, body] of [["no data", {}], ["not a Sol code", { data: "hello" }], ["too big", { data: "SOL1:" + "A".repeat(MAX_SAVE) }], ["odd characters", { data: "SOL1:1:<script>" }], ["not JSON", "{oops"]]) {
  r = res();
  await save(req("POST", body, "192.0.2.1"), r, fakeFetch);
  ok(r.statusCode === 400 && r.json().error === "bad_save", `save refuses ${what}`);
}
r = res();
await load(req("GET", { code }), r, fakeFetch);
ok(r.statusCode === 405, "load is POST only (a code never sits in an address)");

// Rate limits, per address, per hour.
let last = 0;
for (let i = 0; i < LIMITS.load + 1; i++) {
  r = res();
  await load(req("POST", { code: "0000000000" }, "192.0.2.50"), r, fakeFetch);
  last = r.statusCode;
}
ok(last === 429, `more than ${LIMITS.load} loads an hour from one address are refused`);
r = res();
await load(req("POST", { code }, "192.0.2.51"), r, fakeFetch);
ok(r.statusCode === 200, "another address is not held back");

// The store down: a calm answer, nothing changed.
down = true;
r = res();
await save(req("POST", { data: SAVE }, "192.0.2.60"), r, fakeFetch);
ok(r.statusCode === 503 && r.json().error === "store_down", "store down: save says so");
down = false;

console.log(`Failures: ${fails}`);
process.exit(fails ? 1 : 0);
