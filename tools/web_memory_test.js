// The browser version left open with an auto clicker keeps its memory flat
// (1.10.4). A friend's browser ran out of memory after a night of it: the
// engine's browser code kept every WebGL name and every sound's message port
// it ever made (tools/web_engine_fixes.sh now fixes both in the build).
// Proves, in a headless Chromium at the PC size, tapping 15 times a second:
//   1. the build has the fixes (build_web.sh applied them);
//   2. WebGL names are reused: thousands of buffers and vertex arrays are
//      made, but the highest name stays small (before: one new name each);
//   3. sound ports are let go: after many tap sounds, almost none are alive;
//   4. the JS heap (after a garbage collection) does not climb.
// Without the fixes this fails within a minute (proven by hand, see TESTING.md).
//
//   node tools/web_memory_test.js <folder with index.html> [minutes]
//   (default 3; a long manual run: SOL_WEB_SIZE=400x860 for the phone layout)

const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const src = path.resolve(process.argv[2] || 'game/build/web');
const MINUTES = Number(process.argv[3] || 3);
const [W, H] = (process.env.SOL_WEB_SIZE || '1440x900').split('x').map(Number);
const CPS = 15;
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.png': 'image/png', '.json': 'application/json' };
let fails = 0;
function ok(cond, what) {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${what}`);
  if (!cond) fails++;
}

function serve() {
  return new Promise((res) => {
    const srv = http.createServer((q, r) => {
      const f = path.join(src, path.normalize(decodeURIComponent(q.url.split('?')[0])).replace(/^([/\\])+/, '') || 'index.html');
      if (!f.startsWith(src) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { r.statusCode = 404; return r.end(); }
      r.setHeader('Content-Type', TYPES[path.extname(f)] || 'application/octet-stream');
      fs.createReadStream(f).pipe(r);
    });
    srv.listen(0, '127.0.0.1', () => res(srv));
  });
}

// Runs in the page before the engine: counts the WebGL objects and sound
// worklets made, and keeps a few recent ones to read the names the engine
// gave them (GL.getNewId sets `.name` just after the object is made).
function watch() {
  const w = { made: 0, maxName: 0, worklets: 0 };
  window.__solMem = w;
  const recent = [];
  for (const C of [WebGL2RenderingContext, WebGLRenderingContext]) {
    for (const fn of ['createBuffer', 'createVertexArray', 'createFramebuffer', 'createTexture']) {
      const orig = C.prototype[fn];
      if (!orig) continue;
      C.prototype[fn] = function (...a) {
        const o = orig.apply(this, a);
        if (o) { w.made++; recent.push(o); if (recent.length > 256) recent.shift(); }
        return o;
      };
    }
  }
  setInterval(() => { for (const o of recent) if (typeof o.name === 'number' && o.name > w.maxName) w.maxName = o.name; }, 200);
  const AWN = window.AudioWorkletNode;
  if (AWN) {
    window.AudioWorkletNode = function (...a) { w.worklets++; return new AWN(...a); };
    window.AudioWorkletNode.prototype = AWN.prototype;
  }
}

async function started(page, s = 90) {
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

async function heapMB(cdp) {
  await cdp.send('HeapProfiler.collectGarbage');
  await cdp.send('HeapProfiler.collectGarbage');
  const u = await cdp.send('Runtime.getHeapUsage');
  return u.usedSize / 1048576;
}

async function livePorts(cdp) {
  // Live MessagePorts (each sound's worklet has one), counted by the engine.
  await cdp.send('HeapProfiler.collectGarbage');
  const proto = await cdp.send('Runtime.evaluate', { expression: 'MessagePort.prototype' });
  const q = await cdp.send('Runtime.queryObjects', { prototypeObjectId: proto.result.objectId });
  const n = await cdp.send('Runtime.callFunctionOn', { objectId: q.objects.objectId, functionDeclaration: 'function(){return this.length}', returnByValue: true });
  return n.result.value;
}

(async () => {
  const js = fs.readFileSync(path.join(src, 'index.js'), 'utf8');
  ok(js.startsWith('/*sol-web-fixes*/'), 'the build has the engine memory fixes (tools/web_engine_fixes.sh)');

  const srv = await serve();
  const browser = await chromium.launch();
  const ctx = await browser.newContext({ viewport: { width: W, height: H } });
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  await page.addInitScript(watch);
  // 1.10.5: the update check every second instead of every 10 minutes, so a
  // few minutes run it hundreds of times: it must add nothing that stays.
  await page.goto(`http://127.0.0.1:${srv.address().port}/index.html?sol_every=1`);
  ok(await started(page), 'the game starts');
  await page.waitForTimeout(5000);
  const cdp = await ctx.newCDPSession(page);
  await cdp.send('HeapProfiler.enable');

  const t0 = Date.now();
  let n = 0;
  let base = null;
  let made1 = 0;
  let name1 = 0;
  let t1 = 0;
  const end = MINUTES * 60000;
  let next = 60000;
  while (Date.now() - t0 < end) {
    await page.mouse.click(W / 2 + (n % 5) - 2, H * 0.42 + (n % 3) - 1);
    n++;
    await page.waitForTimeout(1000 / CPS);
    if (Date.now() - t0 >= next) {
      next += 60000;
      const mb = await heapMB(cdp);
      const m = await page.evaluate(() => window.__solMem);
      if (base === null) { base = mb; made1 = m.made; name1 = m.maxName; t1 = Date.now(); }
      console.log(`  ${((Date.now() - t0) / 60000).toFixed(1)} min: ${n} taps, JS heap ${mb.toFixed(1)} MB, WebGL objects made ${m.made}, highest name ${m.maxName}, sound worklets ${m.worklets}`);
    }
  }
  await page.waitForTimeout(1500);   // the last sounds end
  const last = await heapMB(cdp);
  const m = await page.evaluate(() => window.__solMem);
  const ports = await livePorts(cdp);
  const perS = (m.made - made1) / Math.max(1, (Date.now() - t1) / 1000);
  // 1.10.5: a quiet minute (no taps, so nothing else makes nodes): the
  // update check runs about once a second and adds nothing that stays.
  await page.waitForTimeout(10000);
  const upd1 = await page.evaluate(() => window.__solUpd || null);
  const heap1 = await heapMB(cdp);
  await page.waitForTimeout(60000);
  const upd2 = await page.evaluate(() => window.__solUpd || null);
  const heap2 = await heapMB(cdp);
  console.log(`  quiet minute: ${JSON.stringify(upd1)} -> ${JSON.stringify(upd2)}, heap ${heap1.toFixed(1)} -> ${heap2.toFixed(1)} MB`);
  console.log(`  end: ${n} taps, JS heap ${last.toFixed(1)} MB, WebGL objects made ${m.made}, highest name ${m.maxName}, sound worklets ${m.worklets}, live ports ${ports}`);

  ok(m.made - made1 > 2000, `the renderer keeps making WebGL objects (${m.made - made1} since the first minute), so the check below means something`);
  ok(m.maxName < 5000 && m.maxName - name1 < 1000, `WebGL names are reused: the highest is ${m.maxName} (was ${name1} at one minute) after ${m.made} made`);
  // 1.10.5: the PC's moving scene keeps its shapes as meshes (FxMesh) instead
  // of making new ones every frame: about 400 a second, was about 4,800.
  if (W >= 900) ok(perS < 1500, `the PC layout makes few WebGL objects: ${perS.toFixed(0)} a second (under 1,500; was about 4,800 before 1.10.5)`);
  const checks = upd1 && upd2 ? upd2.checks - upd1.checks : 0;
  // The check's Timer runs on the game's own seconds, and a slow runner
  // gives fewer of them than real ones (a frame's time is capped). So the
  // floor is measured against the game seconds this same minute had: a slow
  // runner passes, a check that stops or runs too seldom still fails.
  const gt = upd1 && upd2 && upd2.gt !== undefined ? upd2.gt - upd1.gt : 0;
  const every = upd2 && upd2.every ? upd2.every : 1;
  const want = Math.floor(0.7 * gt / every);
  ok(gt >= 15 && checks >= want, `the update check ran ${checks} times in a quiet minute: ${gt.toFixed(1)} game seconds passed, so at least ${want} were due (every ${every} s, from ?sol_every=1)`);
  ok(upd1 && upd2 && upd2.nodes === upd1.nodes && upd2.orphans <= upd1.orphans && upd2.objects - upd1.objects < 100 && heap2 - heap1 < 0.5,
    `the checks add nothing that stays: nodes ${upd1 && upd1.nodes} -> ${upd2 && upd2.nodes}, orphans ${upd1 && upd1.orphans} -> ${upd2 && upd2.orphans}, objects ${upd1 && upd1.objects} -> ${upd2 && upd2.objects}, heap ${heap1.toFixed(1)} -> ${heap2.toFixed(1)} MB`);
  ok(m.worklets > 200, `tap sounds played (${m.worklets} worklets), so the port check means something`);
  ok(ports < 30, `sound ports are let go: ${ports} alive after ${m.worklets} sounds`);
  ok(last - base < 2.0, `the JS heap stays flat: ${base.toFixed(1)} MB at one minute, ${last.toFixed(1)} MB at the end`);
  ok(errors.length === 0, `no script errors${errors.length ? ': ' + errors.slice(0, 3).join(' | ') : ''}`);

  await browser.close();
  srv.close();
  console.log(fails ? `${fails} FAILED` : 'ALL PASS (web memory)');
  process.exit(fails ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
