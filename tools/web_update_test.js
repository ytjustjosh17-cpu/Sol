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
//      (?sol_every=2&sol_idle=8) make it quick.
// Releases are simulated by copying the build and changing its version.
//
//   node tools/web_update_test.js <folder with index.html>
//   (SOL_WEB_THROTTLE=4 for a slow CPU)

const http = require('http');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { chromium } = require('playwright');

const src = path.resolve(process.argv[2] || 'game/build/web');
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json' };
let fails = 0;
function ok(cond, what) {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${what}`);
  if (!cond) fails++;
}

const base = JSON.parse(fs.readFileSync(path.join(src, 'version.json'), 'utf8')).version;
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
  return d;
}

let live = src;
function serve() {
  return new Promise((res) => {
    const srv = http.createServer((q, r) => {
      const f = path.join(live, path.normalize(decodeURIComponent(q.url.split('?')[0])).replace(/^([/\\])+/, '') || 'index.html');
      if (!f.startsWith(live) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { r.statusCode = 404; return r.end(); }
      r.setHeader('Content-Type', TYPES[path.extname(f)] || 'application/octet-stream');
      r.setHeader('Cache-Control', 'public, max-age=0, must-revalidate');   // as the live host sends
      fs.createReadStream(f).pipe(r);
    });
    srv.listen(0, '127.0.0.1', () => res(srv));
  });
}

async function started(page, s = 60) {
  // The game is running: Godot hid its loading screen.
  for (let i = 0; i < s * 4; i++) {
    const done = await page.evaluate(() => {
      const e = document.getElementById('status');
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

async function landsOn(page, name, s = 60) {
  // After a reload chain, the page that runs is release `name`.
  for (let i = 0; i < s * 2; i++) {
    if ((await build(page)) === name && (await started(page, 1))) return true;
    await page.waitForTimeout(500);
  }
  return false;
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
  await ctx.setOffline(false);

  // A new release goes up. The next visit loads the old copy first, sees
  // the newer version.json, drops the copy and reloads: release B.
  live = relB;
  await page.goto(url).catch(() => {});
  ok(await landsOn(page, 'B'), 'after a release, the next visit is the new Sol (not the old offline copy)');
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
