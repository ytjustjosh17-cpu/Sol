// Sol installed in a browser (1.10 D3) still always gets a new release.
// The web build keeps an offline copy (Godot's service worker, which serves
// its cache first). Proves, in a headless Chromium:
//   1. the offline copy is made, and the game opens with the network off;
//   2. after a new release is put on the server, the next visit is the new
//      Sol (the page's own version check drops the old copy and reloads);
//   3. the in-game Refresh (Updater.REFRESH_JS) also lands on the new Sol;
//   4. (1.10.5) a tab left open shows the Update ready band, updates by
//      itself once nobody has pressed anything for a while, only once per
//      version (a copy whose game is still old must not reload for ever),
//      and a tap on the band reloads. Short timings from the address
//      (?sol_every=2&sol_idle=8) make it quick;
//   5. (1.12.8) a copy cut off half way (only the engine, or only the game
//      data kept) never holds a player on an old release.
// Releases are simulated by copying the build and changing its version and its
// game data (index.pck grows by a few bytes, so the test can tell which one
// the game loaded). The server sends the live site's own headers.
//
//   node tools/web_update_test.js <folder with index.html>
//   (SOL_WEB_THROTTLE=4 for a slow CPU)

const http = require('http');
const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const { chromium } = require('playwright');
const HEADERS = require('./web_headers.js');

const src = path.resolve(process.argv[2] || 'game/build/web');
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json' };
let fails = 0;
function ok(cond, what) {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${what}`);
  if (!cond) fails++;
}

const base = JSON.parse(fs.readFileSync(path.join(src, 'version.json'), 'utf8')).version;
const packs = {};   // release -> the size of its game data
function release(name, ver) {
  // A copy of the build that says it is `ver` everywhere a real release would.
  const d = fs.mkdtempSync(path.join(os.tmpdir(), `sol-${name}-`));
  for (const f of fs.readdirSync(src)) fs.copyFileSync(path.join(src, f), path.join(d, f));
  fs.writeFileSync(path.join(d, 'version.json'), JSON.stringify({ version: ver }));
  let html = fs.readFileSync(path.join(d, 'index.html'), 'utf8');
  if (!html.includes(`var V='${base}'`)) throw new Error('the page has no version check');
  html = html.replace(`var V='${base}'`, `var V='${ver}'`).replace('<head>', `<head><meta name='sol-build' content='${name}'>`);
  fs.writeFileSync(path.join(d, 'index.html'), html);
  const sw = path.join(d, 'index.service.worker.js');
  fs.writeFileSync(sw, fs.readFileSync(sw, 'utf8').replace(/const CACHE_VERSION = '([^']*)'/, `const CACHE_VERSION = '$1-${name}'`));
  // Godot reads a pack from its start: bytes after its end change nothing.
  if (name !== 'A') fs.appendFileSync(path.join(d, 'index.pck'), Buffer.alloc(16 * (name.charCodeAt(0) - 64), name));
  packs[name] = fs.statSync(path.join(d, 'index.pck')).size;
  return d;
}

let live = src;
function serve() {
  return new Promise((res) => {
    const srv = http.createServer((q, r) => {
      const f = path.join(live, path.normalize(decodeURIComponent(q.url.split('?')[0])).replace(/^([/\\])+/, '') || 'index.html');
      if (!f.startsWith(live) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { r.statusCode = 404; return r.end(); }
      r.setHeader('Content-Type', TYPES[path.extname(f)] || 'application/octet-stream');
      for (const k in HEADERS) r.setHeader(k, HEADERS[k]);
      const body = fs.readFileSync(f);
      const tag = `"${crypto.createHash('md5').update(body).digest('hex')}"`;
      r.setHeader('ETag', tag);
      if (q.headers['if-none-match'] === tag) { r.statusCode = 304; return r.end(); }
      r.end(body);
    });
    srv.listen(0, '127.0.0.1', () => res(srv));
  });
}

async function started(page, s = 60) {
  // The game is running: Godot hid its loading screen.
  for (let i = 0; i < s * 4; i++) {
    const done = await page.evaluate(() => {
      const e = document.getElementById('status');
      if (!document.getElementById('canvas')) return false;   // the offline page is not the game
      return !e || getComputedStyle(e).display === 'none' || getComputedStyle(e).visibility === 'hidden';
    }).catch(() => false);
    if (done) return true;
    await page.waitForTimeout(250);
  }
  return false;
}

async function build(page) {
  return page.evaluate(() => (document.querySelector("meta[name='sol-build']") || {}).content || 'A').catch(() => '');
}

async function loaded(page) {
  // Which release's game data the running game was given.
  const n = await page.evaluate(() => { const e = performance.getEntriesByType('resource').filter((r) => r.name.endsWith('/index.pck')).pop(); return e ? e.decodedBodySize : 0; }).catch(() => 0);
  return Object.keys(packs).find((k) => packs[k] === n) || `none (${n} bytes)`;
}

async function landsOn(page, name, s = 60) {
  // After a reload chain, the page that runs is release `name`.
  for (let i = 0; i < s * 2; i++) {
    if ((await build(page)) === name && (await started(page, 1))) return true;
    await page.waitForTimeout(500);
  }
  return false;
}

async function kept(page, name, s = 60) {
  // The offline copy holds release `name` whole: its page, engine and game data.
  for (let i = 0; i < s * 2; i++) {
    const got = await page.evaluate(async ([n, size]) => {
      for (const k of await caches.keys()) {
        const c = await caches.open(k);
        const h = await c.match('index.html');
        const p = await c.match('index.pck');
        if (h && p && await c.match('index.js') && await c.match('index.wasm') && ((await h.text()).match(/content='(\w)'/) || [0, 'A'])[1] === n && (await p.blob()).size === size) return true;
      }
      return false;
    }, [name, packs[name]]).catch(() => false);
    if (got) return true;
    await page.waitForTimeout(500);
  }
  return false;
}

async function offlineOpens(ctx, page, name) {
  await ctx.setOffline(true);
  await page.reload().catch(() => {});
  const up = await started(page, 40) && (await build(page)) === name;
  await ctx.setOffline(false);
  return up;
}

(async () => {
  const relA = release('A', base);
  const relB = release('B', '99.0.0');
  const relC = release('C', '99.0.1');
  const relD = release('D', '99.0.2');
  live = relA;
  const srv = await serve();
  const url = `http://127.0.0.1:${srv.address().port}/index.html`;
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 } });
  const page = await ctx.newPage();
  // SOL_WEB_THROTTLE=4 slows the CPU like a busy CI runner (how 1.11.0's loop was found again).
  if (Number(process.env.SOL_WEB_THROTTLE || 1) > 1) await (await ctx.newCDPSession(page)).send('Emulation.setCPUThrottlingRate', { rate: Number(process.env.SOL_WEB_THROTTLE) });
  await page.goto(url);
  ok(await started(page), 'release A starts');
  // The offline copy: the service worker controls the page and holds the game.
  let cached = false;
  for (let i = 0; i < 120 && !cached; i++) {
    cached = await page.evaluate(async () => {
      if (!navigator.serviceWorker || !navigator.serviceWorker.controller) {
        // The first visit installs it; the page is controlled from the next one.
        return false;
      }
      const keys = await caches.keys();
      for (const k of keys) {
        const c = await caches.open(k);
        if (await c.match('index.wasm') && await c.match('index.pck')) return true;
      }
      return false;
    }).catch(() => false);
    if (!cached) {
      await page.waitForTimeout(500);
      if (i === 20) await page.reload();
    }
  }
  ok(cached, 'Sol keeps an offline copy (service worker, engine and game cached)');
  await ctx.setOffline(true);
  await page.reload().catch(() => {});
  ok(await started(page) && (await build(page)) === 'A', 'with the network off, the game still opens');
  await page.goto(new URL('/', url).href).catch(() => {});
  ok(await started(page) && (await build(page)) === 'A', 'and from the plain address ("/") too');
  await ctx.setOffline(false);

  // A new release goes up. The next visit loads the old copy first, sees
  // the newer version.json, drops the copy and reloads: release B.
  live = relB;
  await page.goto(url).catch(() => {});
  ok(await landsOn(page, 'B'), 'after a release, the next visit is the new Sol (not the old offline copy)');
  ok((await loaded(page)) === 'B', `with the new game data (${await loaded(page)})`);
  // Straight after the update's reload, with no further online visit.
  ok(await kept(page, 'B') && await offlineOpens(ctx, page, 'B'), 'after an update, it opens with the network off again');
  ok(await page.evaluate(async () => {
    for (const k of await caches.keys()) {
      const c = await caches.open(k);
      const r = await c.match('index.html');
      if (r && (await r.text()).includes("content='A'")) return false;
    }
    return true;
  }), 'the old copy is gone');
  await page.goto(url).catch(() => {});
  ok(await landsOn(page, 'B', 30), 'and the visit after stays on it (no reload loop)');

  // The in-game Refresh (Update ready, Refresh) does the same.
  const upd = fs.readFileSync(path.join(__dirname, '..', 'game', 'scripts', 'updater.gd'), 'utf8');
  const js = (upd.match(/const REFRESH_JS := "(.*)"\n/) || [])[1];
  ok(!!js, 'the in-game Refresh script is found');
  live = relC;
  await page.evaluate(js).catch(() => {});
  ok(await landsOn(page, 'C'), 'Refresh in the game lands on the newest Sol');
  ok((await loaded(page)) === 'C', `with its game data (${await loaded(page)})`);
  ok(await kept(page, 'C') && await offlineOpens(ctx, page, 'C'), 'after Refresh, it opens with the network off again');

  // 4. Left open: the band, one automatic update when idle, a tap on the band.
  // Release D says 99.0.2, but the game inside these copies is still the
  // base version, so after its reload it still sees an update: the guard
  // must stop a second automatic reload.
  live = relD;
  const navs = [];
  page.on('framenavigated', (f) => { if (f === page.mainFrame()) navs.push(Date.now()); });
  await page.goto(url + '?sol_every=2&sol_idle=8').catch(() => {});
  ok(await landsOn(page, 'D'), 'release D opens with short update timings');
  const solUpd = async () => page.evaluate(() => window.__solUpd || null).catch(() => null);
  const waitFor = async (cond, s) => { for (let i = 0; i < s * 2; i++) { if (await cond()) return true; await page.waitForTimeout(500); } return false; };
  let st = null;
  ok(await waitFor(async () => (st = await solUpd()) && st.band, 20), `the Update ready band shows while 99.0.2 waits (${JSON.stringify(st)})`);
  const n0 = navs.length;
  ok(await waitFor(async () => navs.length > n0, 40), 'left alone, the game updates by itself (one reload)');
  ok(await started(page), 'and starts again after it');
  // The one-try note must survive the reload (1.11.0's CI: kept in user://,
  // it hadn't reached the browser's storage yet and the tab reloaded again
  // and again). It lives in localStorage now.
  const note = await page.evaluate(() => localStorage.getItem('sol_web_update')).catch(() => null);
  ok(!!note && JSON.parse(note).auto === true && JSON.parse(note).version === '99.0.2', `the one-try note survives the reload (${note})`);
  await page.waitForTimeout(30000);
  st = await solUpd();
  ok(navs.length === n0 + 1, `the same version never reloads by itself again (${navs.length - n0} reloads in 30 s)`);
  ok(st && st.band, `the band still offers it, also while it checks again (${JSON.stringify(st)})`);
  const n1 = navs.length;
  await page.mouse.click(195, 20);
  ok(await waitFor(async () => navs.length > n1, 15), 'a tap on the band reloads');
  ok(await started(page), 'and the game starts again');

  // 6. One visit is enough: the first page isn't controlled by the worker,
  // yet the next open with no network is the game.
  live = relA;
  const c6 = await browser.newContext({ viewport: { width: 390, height: 844 } });
  const p6 = await c6.newPage();
  await p6.goto(url);
  ok(await started(p6) && await kept(p6, 'A'), 'one visit keeps the whole game');
  ok(await offlineOpens(c6, p6, 'A'), 'one visit, then no network: the game opens');
  // Nothing kept and no network (the big files gone): Sol's own offline page.
  await p6.evaluate(async () => { for (const k of await caches.keys()) await (await caches.open(k)).delete('index.pck'); });
  await c6.setOffline(true);
  await p6.reload().catch(() => {});
  await p6.waitForTimeout(1000);
  const said = await p6.evaluate(() => document.body.innerText).catch(() => '');
  ok(said.includes("Sol needs one visit online") && !said.includes('for the first time'), `the offline page is Sol's own (${said.slice(0, 40).replace(/\n/g, ' ')})`);
  await c6.close();

  // 7. The network goes while Update ready shows: nothing is dropped, by
  // itself or on a tap, and it updates once the network is back.
  live = relA;
  const c7 = await browser.newContext({ viewport: { width: 390, height: 844 } });
  const p7 = await c7.newPage();
  const navs7 = [];
  p7.on('framenavigated', (f) => { if (f === p7.mainFrame()) navs7.push(f.url()); });
  await p7.goto(url + '?sol_every=3&sol_idle=12');
  ok(await started(p7) && await kept(p7, 'A'), 'release A open and kept');
  live = relB;
  const upd7 = () => p7.evaluate(() => window.__solUpd || null).catch(() => null);
  let s7 = null;
  for (let i = 0; i < 40 && !((s7 = await upd7()) && s7.band); i++) await p7.waitForTimeout(500);
  ok(!!(s7 && s7.band), 'the Update ready band shows');
  await c7.setOffline(true);
  const n7 = navs7.length;
  await p7.waitForTimeout(25000);   // well past the idle time
  // It tries again every check (3 s here) and shows INSTALLING (5) for the
  // 0.6 s each try takes, so one look can land inside a try: wait for it to
  // settle back on AVAILABLE (2). Stuck on a try still fails.
  const settled7 = async () => { s7 = await upd7(); return !!s7 && s7.state === 2; };
  await waitFor(settled7, 10);
  ok(navs7.length === n7 && !p7.url().startsWith('chrome-error') && s7 && s7.band && s7.state === 2, `offline and idle: no reload, the game stays, the band too (${navs7.length - n7} reloads, state ${s7 && s7.state})`);
  await p7.mouse.click(195, 20);
  await p7.waitForTimeout(4000);
  await waitFor(settled7, 10);
  ok(navs7.length === n7 && s7 && s7.band && s7.state === 2, `offline, a tap on the band: still here (state ${s7 && s7.state})`);
  ok(await kept(p7, 'A', 2), 'the offline copy is untouched');
  await p7.reload().catch(() => {});
  ok(await started(p7, 40) && (await build(p7)) === 'A', 'and still opens after a reload with no network');
  await c7.setOffline(false);
  ok(await landsOn(p7, 'B', 60), 'back online, it updates');
  await c7.close();

  // 5. The offline copy was cut off (the tab closed while it loaded): only one
  // of the two big files is in it when a release goes up. Two visits at most
  // may pass before the new game runs, and it must stay.
  for (const keep of ['index.pck', 'index.wasm', '']) {
    live = relA;
    const c5 = await browser.newContext({ viewport: { width: 390, height: 844 } });
    let p5 = await c5.newPage();
    for (let i = 0; i < 2; i++) { await p5.goto(url).catch(() => {}); await started(p5); await p5.waitForTimeout(2500); }
    await p5.evaluate(async (k5) => {
      for (const k of await caches.keys()) for (const f of ['index.wasm', 'index.pck']) if (f !== k5) await (await caches.open(k)).delete(f);
    }, keep);
    await p5.close();
    live = relB;
    const got = [];
    for (let i = 0; i < 3; i++) {
      p5 = await c5.newPage();
      await p5.goto(url).catch(() => {});
      const up = await landsOn(p5, 'B', 30);
      got.push(up ? await loaded(p5) : 'stuck');
      await p5.waitForTimeout(2500);
      await p5.close();
    }
    ok(got[0] === 'B' && got[1] === 'B' && got[2] === 'B', `a copy with only ${keep || 'the small files'}: the new release runs (visits got ${got.join(', ')})`);
    await c5.close();
  }

  await browser.close();
  srv.close();
  for (const d of [relA, relB, relC, relD]) fs.rmSync(d, { recursive: true, force: true });
  console.log(`Failures: ${fails}`);
  process.exit(fails ? 1 : 0);
})().catch((e) => {
  console.log(`FAIL  ${e.message}`);
  console.log('Failures: 1');
  process.exit(1);
});
