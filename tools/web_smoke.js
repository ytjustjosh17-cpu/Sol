// Sol's web build in a headless browser (1.9): it boots, draws, takes taps,
// saves into the browser (IndexedDB) and still has the game after a reload,
// with no script error. Phone-sized window, so the phone design.
//
//   node tools/web_smoke.js <folder with index.html> [screenshot.png]
//
// Uses the preinstalled Playwright and Chromium (software WebGL). Serves the
// folder itself on a local port; touches no network beyond it.

const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const dir = path.resolve(process.argv[2] || 'game/build/web');
const shot = process.argv[3] || '';
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png' };
const SAVE = '/userfs/godot/app_userdata/Sol/save.json';
let fails = 0;
function ok(cond, what) {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${what}`);
  if (!cond) fails++;
}

let hold = '';    // a file the server answers slowly
let broken = '';  // a file the server fails to give
function serve() {
  return new Promise((res) => {
    const srv = http.createServer((q, r) => {
      if (broken && q.url.includes(broken)) { r.statusCode = 500; return r.end(); }
      const f = path.join(dir, path.normalize(decodeURIComponent(q.url.split('?')[0])).replace(/^([/\\])+/, '') || 'index.html');
      if (!f.startsWith(dir) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { r.statusCode = 404; return r.end(); }
      r.setHeader('Content-Type', TYPES[path.extname(f)] || 'application/octet-stream');
      if (hold && f.endsWith(hold)) {   // half of it now, the rest when `hold` is dropped
        const all = fs.readFileSync(f);
        r.write(all.subarray(0, all.length >> 1));
        const t = setInterval(() => { if (!hold) { clearInterval(t); r.end(all.subarray(all.length >> 1)); } }, 50);
        return;
      }
      fs.createReadStream(f).pipe(r);
    });
    srv.listen(0, '127.0.0.1', () => res(srv));
  });
}

async function readSave(page) {
  // The save as the browser keeps it (Godot's user:// lives in IndexedDB).
  return page.evaluate((key) => new Promise((res) => {
    const q = indexedDB.open('/userfs');
    q.onerror = () => res(null);
    q.onsuccess = () => {
      try {
        const g = q.result.transaction('FILE_DATA').objectStore('FILE_DATA').get(key);
        g.onsuccess = () => {
          const v = g.result;
          if (!v || !v.contents) return res(null);
          try { res(JSON.parse(new TextDecoder().decode(v.contents))); } catch { res(null); }
        };
        g.onerror = () => res(null);
      } catch { res(null); }
    };
  }), SAVE);
}

async function boot(page, url, logs) {
  const t0 = Date.now();
  await page.goto(url);
  for (let i = 0; i < 180; i++) {
    if (logs.some((l) => l.includes('Godot Engine v'))) break;
    await page.waitForTimeout(500);
  }
  await page.waitForTimeout(5000);   // the first screens settle
  return (Date.now() - t0) / 1000;
}

(async () => {
  ok(fs.existsSync(path.join(dir, 'index.html')) && fs.existsSync(path.join(dir, 'index.wasm')) && fs.existsSync(path.join(dir, 'index.pck')), `the web build is there (${dir})`);
  const srv = await serve();
  const url = `http://127.0.0.1:${srv.address().port}/index.html`;
  const browser = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 1 });
  const page = await ctx.newPage();
  const logs = [];
  page.on('console', (m) => logs.push(m.text()));
  page.on('pageerror', (e) => logs.push('PAGEERROR ' + e.message));
  const secs = await boot(page, url, logs);
  ok(logs.some((l) => l.includes('Godot Engine v4.4.1')), `the engine starts (${secs.toFixed(1)} s with software WebGL)`);
  ok(logs.some((l) => l.includes('Compatibility')), 'it draws with WebGL 2 (Compatibility)');
  // Tap the tower: it sits in the middle of the tap card on the phone design.
  for (let i = 0; i < 12; i++) {
    await page.mouse.click(230, 420);
    await page.waitForTimeout(150);
  }
  let save = null;
  for (let i = 0; i < 50 && !(save && Number(save.taps) > 0); i++) {
    await page.waitForTimeout(1000);
    save = await readSave(page);
  }
  ok(save && Number(save.taps) > 0, `taps count and the game saves into the browser (${save ? save.taps : 'no save'} taps)`);
  if (shot) await page.screenshot({ path: shot });
  // Browser Back stays in the game: the page holds a history entry and puts it
  // back on every Back press, then tells the game (window.solBack).
  ok(await page.evaluate(() => !!(history.state && history.state.sol)), 'the page holds its own history entry (Back does not leave)');
  ok(await page.evaluate(() => typeof window.solBack === 'function'), 'the game listens for the browser Back (window.solBack)');
  await page.evaluate(() => { window.__backs = 0; const f = window.solBack; window.solBack = () => { window.__backs++; return f(); }; history.back(); });
  await page.waitForTimeout(800);
  ok(await page.evaluate(() => window.__backs === 1 && !!(history.state && history.state.sol)), 'Back reaches the game once and the entry comes back');
  // 1.12: phones get the soft keyboard for text boxes, and a hidden tab saves at once.
  const html = fs.readFileSync(path.join(dir, 'index.html'), 'utf8');
  ok(html.includes('"experimentalVK":true'), 'phones get the soft keyboard (experimental_virtual_keyboard)');
  for (let i = 0; i < 6; i++) {
    await page.mouse.click(230, 420);
    await page.waitForTimeout(150);
  }
  const before = await readSave(page);
  await page.evaluate(() => { Object.defineProperty(document, 'hidden', { configurable: true, get: () => true }); document.dispatchEvent(new Event('visibilitychange')); });
  let hid = null;
  for (let i = 0; i < 8; i++) {
    await page.waitForTimeout(500);
    hid = await readSave(page);
    if (hid && before && Number(hid.taps) > Number(before.taps)) break;
  }
  ok(hid && before && Number(hid.taps) > Number(before.taps), `a hidden tab saves at once (${before ? before.taps : '?'} to ${hid ? hid.taps : '?'} taps)`);
  await page.evaluate(() => { delete document.hidden; });
  save = hid || save;
  // Ten taps and a reload at once: the page-close save reaches the browser.
  const t10 = Number((await readSave(page)).taps);
  for (let i = 0; i < 10; i++) {
    await page.mouse.click(230, 420);
    await page.waitForTimeout(60);
  }
  await page.waitForTimeout(200);
  logs.length = 0;
  await boot(page, url, logs);
  save = await readSave(page);
  ok(save && Number(save.taps) >= t10 + 10, `taps just before a reload are kept (${t10} to ${save ? save.taps : 'none'} taps)`);
  const taps = save ? Number(save.taps) : 0;
  await page.reload();
  logs.length = 0;
  await boot(page, url, logs);
  const back = await readSave(page);
  ok(back && Number(back.taps) >= taps && taps > 0, `after a reload the game is still there (${back ? back.taps : 'none'} taps)`);
  const bad = logs.filter((l) => l.startsWith('PAGEERROR') || l.includes('SCRIPT ERROR') || l.includes('Parse Error'));
  ok(bad.length === 0, `no script errors${bad.length ? ': ' + bad.slice(0, 3).join(' | ') : ''}`);
  // 1.12 Move: a link with a backup code after "#" asks before replacing, and
  // the code leaves the address bar (fresh browser storage each time).
  let asked = 0;
  let cleared = 0;
  for (let i = 0; i < 3; i++) {
    const c2 = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 1 });
    const p2 = await c2.newPage();
    const l2 = [];
    p2.on('console', (m) => l2.push(m.text()));
    await boot(p2, url + '#S2AAAAAAAAAAAA', l2);
    for (let w = 0; w < 10 && !(await p2.evaluate(() => window.solMoveAsked || 0)); w++) await p2.waitForTimeout(500);
    if (await p2.evaluate(() => window.solMoveAsked || 0)) asked++;
    if ((await p2.evaluate(() => location.hash)) === '') cleared++;
    await c2.close();
  }
  ok(asked === 3 && cleared === 3, `a link with a code asks first and leaves the address bar (${asked}/3 asked, ${cleared}/3 cleared)`);
  // r7: two tabs. Each holds its own copy of the files: the old one, looked at
  // again or just closed, used to put its old game over the newer one.
  {
    const c3 = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 1 });
    const open = async () => { const p = await c3.newPage(); const l = []; p.on('console', (m) => l.push(m.text())); await boot(p, url, l); return p; };
    const tap = async (p, n) => { for (let i = 0; i < n; i++) { await p.mouse.click(230, 420); await p.waitForTimeout(120); } };
    const hide = (p, h) => p.evaluate((x) => { if (x) Object.defineProperty(document, 'hidden', { configurable: true, get: () => true }); else delete document.hidden; document.dispatchEvent(new Event('visibilitychange')); }, h);
    const covered = (p) => p.evaluate(() => !!document.getElementById('sol-away'));
    const taps = async (p) => { const s = await readSave(p); return s ? Number(s.taps) : 0; };
    const a = await open();
    await tap(a, 5);
    const b = await open();
    const atB = await taps(b);
    ok(atB >= 5 && await covered(a) && !(await covered(b)), `a second tab: the first saves what it has (${atB} taps) and says Sol is open in another tab`);
    await tap(b, 30);
    await hide(b, true);
    await b.waitForTimeout(1500);
    const n = await taps(b);
    ok(n >= atB + 25, `the second tab plays on (${n} taps)`);
    await a.bringToFront();
    await tap(a, 3);
    await hide(a, true);
    await a.waitForTimeout(1500);
    ok(await taps(a) === n, 'the first tab, looked at, tapped and hidden, changes nothing');
    if (shot) await a.screenshot({ path: shot.replace('.png', '-tabs.png') });
    await hide(a, false);
    const l = [];
    a.on('console', (m) => l.push(m.text()));
    await a.click('#sol-away button');
    for (let i = 0; i < 120 && !l.some((x) => x.includes('Godot Engine v')); i++) await a.waitForTimeout(500);
    await a.waitForTimeout(5000);
    ok(!(await covered(a)) && await covered(b), 'Play here brings the game to the first tab, and covers the second');
    await tap(a, 4);
    await b.close();
    await hide(a, true);
    await a.waitForTimeout(1500);
    const last = await taps(a);
    ok(last >= n + 3, `it goes on from the newest play, and the closed old tab wipes nothing (${n} to ${last} taps)`);
    // A storage left by an older Sol: files whose folder was never copied. The
    // next start found "IndexedDB not available" and began an empty game.
    const cut = await a.evaluate(() => new Promise((res) => {
      const q = indexedDB.open('/userfs');
      q.onsuccess = () => {
        const tx = q.result.transaction('FILE_DATA', 'readwrite'), st = tx.objectStore('FILE_DATA');
        st.put({ timestamp: new Date(), mode: 33206, contents: new Uint8Array([123, 125]) }, '/userfs/godot/app_userdata/Sol/lost/x.json');
        tx.oncomplete = () => { q.result.close(); res(true); };
      };
      q.onerror = () => res(false);
    }));
    const l4 = [];
    a.on('console', (m) => l4.push(m.text()));
    await boot(a, url, l4);
    await tap(a, 3);
    await hide(a, true);
    await a.waitForTimeout(1500);
    const healed = await taps(a);
    ok(cut && healed >= last + 3 && !l4.some((x) => x.includes('IndexedDB not available')), `a file without its folder never stops the game loading (${last} to ${healed} taps)`);
    await c3.close();
  }
  // 1.13: the loading page says what it does, and what to do when it fails.
  {
    const c = await browser.newContext({ viewport: { width: 390, height: 844 }, serviceWorkers: 'block' });
    const p = await c.newPage();
    const up = () => p.waitForFunction(() => !document.getElementById('status'), null, { timeout: 120000 });
    const words = () => p.evaluate(() => { const s = document.getElementById('status'); return s ? s.innerText.replace(/\s+/g, ' ') : ''; });
    hold = 'index.wasm';
    p.goto(url).catch(() => {});
    const part = await p.waitForFunction(() => { const s = document.getElementById('status'), m = s && /(\d+)%/.exec(s.innerText); return m && Number(m[1]) > 5 ? Number(m[1]) : 0; }, null, { timeout: 60000 }).then((x) => x.jsonValue()).catch(() => 0);
    const said = await words();
    const room = await p.evaluate(() => { const s = document.getElementById('status'); return [...s.children].filter((e) => e.offsetHeight && (e.getBoundingClientRect().left < 0 || e.getBoundingClientRect().right > innerWidth || e.getBoundingClientRect().bottom > innerHeight) && e.id !== 'status-splash').length; });
    ok(part > 5 && part < 100 && said.includes('Loading Sol') && said.includes('The first time takes longest') && room === 0, `the loading page: "${said}"`);
    hold = '';
    broken = 'index.pck';
    await p.goto(url).catch(() => {});
    await p.waitForFunction(() => /Couldn't load Sol/.test(document.getElementById('status').innerText), null, { timeout: 60000 }).catch(() => {});
    const tall = await p.evaluate(() => document.getElementById('sol-again').offsetHeight);
    ok((await words()).includes("Couldn't load Sol") && tall >= 48, `a failed load says so, with a Try again button (${tall} high)`);
    broken = 'index.js';
    await p.goto(url).catch(() => {});
    await p.waitForFunction(() => /Couldn't load Sol/.test(document.getElementById('status').innerText), null, { timeout: 60000 }).catch(() => {});
    ok((await words()).includes("Couldn't load Sol"), 'even when the engine itself never arrives');
    broken = '';
    await p.click('#sol-again');
    ok(await up().then(() => true, () => false), 'Try again loads the game');
    const home = await p.waitForFunction(() => localStorage.getItem('solHome'), null, { timeout: 60000 }).then((x) => x.jsonValue()).catch(() => '');
    hold = 'index.wasm';
    p.goto(url).catch(() => {});
    await p.waitForFunction(() => { const s = document.getElementById('status'); return s && /\d%/.test(s.innerText); }, null, { timeout: 60000 }).catch(() => {});
    ok(home === 'here' && (await words()).includes('only in this browser'), `the next visit says the game is only in this browser (${home})`);
    hold = '';
    // The on-screen keyboard: headless Chromium has none, so its height is
    // pretended. The page lifts the game so the box and its card show.
    await up();
    const lift = (kb, a, b, end) => p.evaluate(([kb, a, b, end]) => {
      let i = document.getElementById('t-box');
      if (!i) { i = document.createElement('input'); i.id = 't-box'; i.style.cssText = 'position:absolute;top:0;opacity:0'; document.body.appendChild(i); }
      i.focus({ preventScroll: true });
      Object.defineProperty(visualViewport, 'height', { configurable: true, get: () => innerHeight - kb });
      window.solBox(a, b, end);
      const y = document.getElementById('canvas').getBoundingClientRect().top;
      window.solBox(-1, -1, -1);
      const rest = document.getElementById('canvas').getBoundingClientRect().top;
      return [Math.round(-y), rest];
    }, [kb, a, b, end]);
    const none = await lift(0, 0.7, 0.75, 0.9), low = await lift(344, 0.7, 0.75, 0.9), high = await lift(344, 0.2, 0.25, 0.4), deep = await lift(600, 0.7, 0.76, 0.95);
    ok(none[0] === 0 && high[0] === 0, 'no keyboard, or a box well above it: nothing moves');
    ok(low[0] === Math.round(0.9 * 844 + 8 - 500) && low[1] === 0, `a box under the keyboard: the game goes up ${low[0]} until its card shows, then back`);
    ok(0.76 * 844 - deep[0] <= 244 - 7 && 0.7 * 844 - deep[0] >= 8, `little room: the box itself always shows (up ${deep[0]})`);
    await c.close();
  }
  // 1.13: a small window made wide keeps the phone design: a quiet bar offers
  // the computer's, over nothing (the game draws below it).
  {
    const c = await browser.newContext({ viewport: { width: 800, height: 800 } });
    const p = await c.newPage();
    const l = [];
    p.on('console', (m) => l.push(m.text()));
    await boot(p, url, l);
    const bar = (want) => p.waitForFunction((w) => { const e = document.getElementById('sol-bar'), on = !!e && !e.hidden, r = document.getElementById('canvas').getBoundingClientRect(); return on === w && Math.round(r.top) === (w ? 64 : 0) && Math.round(r.height) === innerHeight - (w ? 64 : 0); }, want, { timeout: 15000 }).then(() => true, () => false);
    const small = await bar(false);
    await p.setViewportSize({ width: 1280, height: 800 });
    const wide = await bar(true);
    if (shot) await p.screenshot({ path: shot.replace('.png', '-bar.png') });
    ok(small && wide, 'a small window made wide offers the computer layout, and the game keeps clear of the bar');
    await p.setViewportSize({ width: 800, height: 800 });
    const back2 = await bar(false);
    await p.setViewportSize({ width: 1280, height: 800 });
    await bar(true);
    await p.click('#sol-bar .plain');
    ok(back2 && await bar(false), 'made small again, or Not now, and it goes');
    await p.setViewportSize({ width: 800, height: 800 });
    await p.reload();
    l.length = 0;
    await boot(p, url, l);
    await p.setViewportSize({ width: 1280, height: 800 });
    await bar(true);
    await p.evaluate(() => { window.solOld = true; });
    await p.click('#sol-bar button');
    const fresh = await p.waitForFunction(() => !window.solOld && document.readyState === 'complete' && !document.getElementById('status'), null, { timeout: 120000 }).then(() => true, () => false);
    ok(fresh && await bar(false), 'Reload loads the page again, and nothing is offered in the computer layout');
    await c.close();
    const t = await browser.newContext({ viewport: { width: 820, height: 1180 }, hasTouch: true, isMobile: true });
    const q = await t.newPage();
    const l2 = [];
    q.on('console', (m) => l2.push(m.text()));
    await boot(q, url, l2);
    await q.setViewportSize({ width: 1180, height: 820 });
    await q.waitForTimeout(1500);
    ok(await q.evaluate(() => !document.getElementById('sol-bar') && window.solBarH === 0), 'a tablet turned sideways is never asked');
    await t.close();
  }
  await browser.close();
  srv.close();
  const sizes = ['index.wasm', 'index.pck', 'index.js'].map((f) => `${f} ${(fs.statSync(path.join(dir, f)).size / 1e6).toFixed(1)} MB`);
  console.log(`Sizes (before compression): ${sizes.join(', ')}`);
  console.log(`Failures: ${fails}`);
  process.exit(fails ? 1 : 0);
})().catch((e) => { console.log(`FAIL  ${e.message}`); process.exit(1); });
