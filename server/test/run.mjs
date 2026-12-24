// Tests for Sol's cloud save, with a pretend Upstash in memory (no network).
// Run: node server/test/run.mjs   (tools/check_all.sh runs it when node is there)

import save from "../api/save.js";
import load from "../api/load.js";
import health from "../api/health.js";
import { ALPHABET, CODE_LEN, LIMITS, MAX_SAVE, SAVE_DAYS, allowed, findStore, normCode } from "../lib/cloud.js";

let fails = 0;
function ok(cond, what) {
  console.log(`${cond ? "PASS" : "FAIL"}  ${what}`);
  if (!cond) fails++;
}

// A pretend Upstash: SET (EX, NX), GET, DEL, INCR, EXPIRE over a Map.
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
    if (c === "DEL") { ttl.delete(k); return { result: db.delete(k) ? 1 : 0 }; }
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
ok([...db.keys()].every((k) => k.startsWith("s:") || k.startsWith("m:") || k.startsWith("rl:")) && ![...db.keys()].some((k) => k.includes("203.0.113.7")), "nothing stored but saves, their numbers and hashed counters (no address)");
ok(JSON.parse(db.get(`m:${code}`)).n === 1 && r.json().n === 1, "a new save is number 1");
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
await save(req("POST", { data: SAVE2, code: pretty, base: 1, meta: { play: 3600, worth: 5e6, rb: 1 } }, "198.51.100.20"), r, fakeFetch);
ok(r.statusCode === 200 && r.json().code === code && r.json().kept === true && db.get(`s:${code}`) === SAVE2 && ttl.get(`s:${code}`) === SAVE_DAYS * 86400, "saving again with the code replaces that save and renews its 90 days");
ok(r.json().n === 2 && ttl.get(`m:${code}`) === SAVE_DAYS * 86400, "it is number 2, and its number keeps as long as the save");

// 1.10 D1: no silent overwrites. A device that last saw number 1 can't replace number 2.
const SAVE3 = SAVE.replace("1234", "9999");
r = res();
await save(req("POST", { data: SAVE3, code, base: 1, meta: { play: 60, worth: 10, rb: 0 } }, "198.51.100.30"), r, fakeFetch);
ok(r.statusCode === 409 && r.json().error === "newer" && r.json().cloud.n === 2 && r.json().cloud.play === 3600 && r.json().cloud.worth === 5e6 && r.json().cloud.rb === 1 && db.get(`s:${code}`) === SAVE2, "an older device gets the cloud's facts back and replaces nothing");
r = res();
await save(req("POST", { data: SAVE3, code, meta: {} }, "198.51.100.31"), r, fakeFetch);
ok(r.statusCode === 409 && db.get(`s:${code}`) === SAVE2, "no number sent counts as 0: asked too");
r = res();
await save(req("POST", { data: SAVE3, code, base: 1, force: true, meta: { play: 60, worth: 10, rb: 0 } }, "198.51.100.32"), r, fakeFetch);
ok(r.statusCode === 200 && r.json().n === 3 && db.get(`s:${code}`) === SAVE3, "after the player chooses, force replaces it (number 3)");
r = res();
await save(req("POST", { data: SAVE2, code, base: 3 }, "198.51.100.33"), r, fakeFetch);
ok(r.statusCode === 200 && r.json().n === 4, "the device that saw number 3 saves in turn (number 4)");
r = res();
await load(req("POST", { code }, "198.51.100.34"), r, fakeFetch);
ok(r.statusCode === 200 && r.json().meta.n === 4, "load gives the save's number, so the loading device knows what it saw");
// Two devices saving in turn, each from what it last saw: neither ever loses the other's newer save.
let seenA = 4, seenB = 4, lost = 0;
for (let i = 0; i < 6; i++) {
  r = res();
  await save(req("POST", { data: SAVE, code, base: seenA }, `198.51.101.${i}`), r, fakeFetch);
  if (r.statusCode === 200) seenA = r.json().n;
  r = res();
  await save(req("POST", { data: SAVE2, code, base: seenB }, `198.51.102.${i}`), r, fakeFetch);
  if (r.statusCode === 200) seenB = r.json().n; else if (r.statusCode !== 409) lost++;
  if (r.statusCode === 200 && seenB <= seenA) lost++;
}
ok(lost === 0 && seenB < seenA + 1, "two devices saving in turn: the one behind is always asked, never overwrites");
// An answer that got lost: the device's own save is not another device's.
{
  const A1 = "00000000000000a1", A2 = "00000000000000a2", B1 = "00000000000000b1";
  r = res();
  await save(req("POST", { data: SAVE, id: A1 }, "198.51.103.1"), r, fakeFetch);
  const c = r.json().code;
  r = res();
  await save(req("POST", { data: SAVE2, code: c, base: 1, id: A2 }, "198.51.103.2"), r, fakeFetch);   // the answer (number 2) never arrives
  r = res();
  await save(req("POST", { data: SAVE3, code: c, base: 1, id: "00000000000000a3", sent: [A2] }, "198.51.103.3"), r, fakeFetch);
  ok(r.statusCode === 200 && r.json().n === 3 && db.get(`s:${c}`) === SAVE3, "a save whose answer got lost is known as this device's own: no question");
  ok(!("id" in r.json()), "and the id is never sent back");
  r = res();
  await save(req("POST", { data: SAVE, code: c, base: 3, id: B1 }, "198.51.103.4"), r, fakeFetch);   // another device
  r = res();
  await save(req("POST", { data: SAVE2, code: c, base: 1, id: "00000000000000a4", sent: [A2] }, "198.51.103.5"), r, fakeFetch);
  ok(r.statusCode === 409 && !("id" in r.json().cloud) && db.get(`s:${c}`) === SAVE, "another device's save since is still asked about");
  r = res();
  await save(req("POST", { data: SAVE2, code: c, base: 1, sent: [null, "", {}, B1.toUpperCase()] }, "198.51.103.6"), r, fakeFetch);
  ok(r.statusCode === 409, "odd ids match nothing");
}
// A save from before the numbers: unknown, so asked.
db.set("s:AAAAABBBBB", SAVE);
r = res();
await save(req("POST", { data: SAVE2, code: "AAAAABBBBB", base: 5 }, "198.51.100.40"), r, fakeFetch);
ok(r.statusCode === 409 && r.json().cloud.n === 0 && db.get("s:AAAAABBBBB") === SAVE, "a cloud save from before the numbers is unknown: asked before replacing");
r = res();
await load(req("POST", { code: "AAAAABBBBB" }, "198.51.100.41"), r, fakeFetch);
ok(r.json().meta.n === 0, "and loads with number 0");
// Facts are numbers only.
r = res();
await save(req("POST", { data: SAVE, meta: { play: "lots", worth: -5, rb: 2.7, name: "Sam" } }, "198.51.100.42"), r, fakeFetch);
const mm = JSON.parse(db.get(`m:${r.json().code}`));
ok(mm.play === 0 && mm.worth === 0 && mm.rb === 2 && !("name" in mm), "a save's facts are numbers only; anything else is dropped");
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

// Two devices sending at the very same moment: one is stored, the other is
// told to try again, never both "saved" with one gone.
{
  r = res();
  await save(req("POST", { data: SAVE }, "198.51.104.1"), r, fakeFetch);
  const c = r.json().code;
  const a = res(), b = res();
  await Promise.all([
    save(req("POST", { data: SAVE2, code: c, base: 1 }, "198.51.104.2"), a, fakeFetch),
    save(req("POST", { data: SAVE3, code: c, base: 1 }, "198.51.104.3"), b, fakeFetch),
  ]);
  const won = [a, b].filter((x) => x.statusCode === 200);
  ok(won.length === 1 && db.get(`s:${c}`) === (won[0] === a ? SAVE2 : SAVE3) && JSON.parse(db.get(`m:${c}`)).n === 2, "two saves at the same moment: only one replaces the save");
  ok(![...db.keys()].some((k) => k.startsWith("lk:")), "and no lock is left behind");
  r = res();
  await save(req("POST", { data: SAVE3, code: c, base: 2 }, "198.51.104.4"), r, fakeFetch);
  ok(r.statusCode === 200 && r.json().n === 3, "the next save goes through");
}
// A save landing while another device loads: the number it gets is never
// newer than the game it gets (or its next save would overwrite unasked).
{
  r = res();
  await save(req("POST", { data: SAVE }, "198.51.105.1"), r, fakeFetch);
  const c = r.json().code;
  const between = async (url, opts) => {
    const cmds = JSON.parse(opts.body);
    if (cmds.length !== 2 || cmds[0][0] !== "GET") return fakeFetch(url, opts);
    const one = async (cmd) => (await (await fakeFetch(url, { ...opts, body: JSON.stringify([cmd]) })).json())[0];
    const first = await one(cmds[0]);
    db.set(`s:${c}`, SAVE2);
    db.set(`m:${c}`, JSON.stringify({ n: 2 }));
    const second = await one(cmds[1]);
    return { ok: true, status: 200, json: async () => [first, second] };
  };
  r = res();
  await load(req("POST", { code: c }, "198.51.105.2"), r, between);
  ok(r.statusCode === 200 && !(r.json().data === SAVE && r.json().meta.n === 2), "a load crossing a save never pairs the old game with the new number");
}

// The store down: a calm answer, nothing changed.
down = true;
r = res();
await save(req("POST", { data: SAVE }, "192.0.2.60"), r, fakeFetch);
ok(r.statusCode === 503 && r.json().error === "store_down", "store down: save says so");
down = false;

// The rate limit counts by Vercel's own address header first: a made-up
// x-forwarded-for on each request can't buy fresh tries.
{
  const spoof = (i) => ({ method: "POST", headers: { "x-vercel-forwarded-for": "198.51.100.9", "x-forwarded-for": `10.0.0.${i}` }, socket: {} });
  let last = true;
  for (let i = 0; i <= LIMITS.load; i++) last = await allowed(spoof(i), "load", fakeFetch);
  ok(last === false, "a changing x-forwarded-for doesn't dodge the limit");
}

console.log(`Failures: ${fails}`);
process.exit(fails ? 1 : 0);
