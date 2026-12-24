// How long Sol's web build takes to its first frame (docs/PERFORMANCE.md).
//   node tools/web_start.js [game/build/web] [runs] [mbit]
// Serves the build compressed, as the host does, to a fresh headless browser
// each run, on a connection of `mbit` (default 10, 40 ms away; 0 = no limit).
// Prints medians in ms from opening the page: the engine and the game data
// arrived, the first frame, and a second visit (from the offline copy). Also
// what had to download first.
const http = require('http'), fs = require('fs'), path = require('path'), zlib = require('zlib');
const { chromium } = require('playwright');
const HEADERS = require('./web_headers.js');   // as the live site sends
const dir = path.resolve(process.argv[2] || path.join(__dirname, '../game/build/web'));
const runs = Number(process.argv[3] || 3), mbit = Number(process.argv[4] || 10);
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json', '.png': 'image/png' };
const packed = {};
function pack(f) {
  if (!packed[f]) packed[f] = zlib.brotliCompressSync(fs.readFileSync(f), { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 5 } });
  return packed[f];
}
const srv = http.createServer((q, r) => {
  const f = path.join(dir, path.normalize(decodeURIComponent(q.url.split('?')[0])).replace(/^([/\\])+/, '') || 'index.html');
  if (!f.startsWith(dir) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) { r.statusCode = 404; return r.end(); }
  const b = pack(f);
  r.writeHead(200, { 'Content-Type': TYPES[path.extname(f)] || 'application/octet-stream', 'Content-Encoding': 'br', 'Content-Length': b.length, ...HEADERS });
  r.end(b);
});
const mid = (a) => a.sort((x, y) => x - y)[Math.floor(a.length / 2)];
async function visit(ctx, url) {
  const page = await ctx.newPage();
  if (mbit) {
    const c = await ctx.newCDPSession(page);
    await c.send('Network.enable');
    await c.send('Network.emulateNetworkConditions', { offline: false, latency: 40, downloadThroughput: mbit * 125000, uploadThroughput: mbit * 125000 });
  }
  // The page drops its loading cover (#status) when the game has started; the
  // next animation frame is the first one drawn.
  await page.addInitScript(() => {
    const t = setInterval(() => {
      const s = document.getElementById('status');
      if (document.readyState !== 'loading' && (!s || s.style.visibility === 'hidden' || s.style.display === 'none')) {
        clearInterval(t);
        requestAnimationFrame(() => requestAnimationFrame(() => { window.solFirst = performance.now(); }));
      }
    }, 5);
  });
  await page.goto(url);
  await page.waitForFunction(() => window.solFirst, null, { timeout: 90000 });
  const o = await page.evaluate(() => {
    const e = {};
    for (const r of performance.getEntriesByType('resource')) e[r.name.split('/').pop().split('?')[0]] = r.responseEnd;
    return { first: window.solFirst, wasm: e['index.wasm'] || 0, pck: e['index.pck'] || 0, n: performance.getEntriesByType('resource').filter((r) => /index\.(wasm|pck)/.test(r.name)).length };
  });
  await page.waitForTimeout(1500);   // the offline copy settles
  await page.close();
  return o;
}
(async () => {
  await new Promise((r) => srv.listen(0, '127.0.0.1', r));
  const url = `http://127.0.0.1:${srv.address().port}/index.html`;
  for (const f of ['index.html', 'index.js', 'index.wasm', 'index.pck']) console.log(`${f.padEnd(11)} ${(pack(path.join(dir, f)).length / 1024).toFixed(0).padStart(6)} KB sent`);
  const a = [], b = [];
  for (let i = 0; i < runs; i++) {
    const br = await chromium.launch({ args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
    const ctx = await br.newContext({ viewport: { width: 390, height: 844 } });
    a.push(await visit(ctx, url)); b.push(await visit(ctx, url));
    await br.close();
  }
  const show = (n, l) => console.log(`${n}: first frame ${mid(l.map((x) => x.first)).toFixed(0)} ms (engine in ${mid(l.map((x) => x.wasm)).toFixed(0)}, game data in ${mid(l.map((x) => x.pck)).toFixed(0)}, ${l[0].n} big downloads)`);
  show('first visit ', a); show('second visit', b);
  srv.close();
})().catch((e) => { console.error(e); process.exit(1); });
