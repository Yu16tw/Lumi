// Repeatable measurement of the web version: pan, fling, pinch and a long stay
// on the island, at phone screen sizes. Numbers come from headless Chromium, so
// they compare one build with another; they are NOT what a phone will show.
//
//   cd app && flutter build web --release --no-web-resources-cdn --base-href /
//   python3 -m http.server 8765 -d build/web &
//   node ../tools/web_measure.js [android|iphone] [out-dir]
const { chromium } = require('playwright');
const fs = require('fs');

const DEVICES = {
  android: { width: 360, height: 760, ua: 'Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/129.0 Mobile Safari/537.36' },
  // Chromium pretending to be an iPhone: screen size and address only, NOT Safari.
  iphone: { width: 393, height: 852, ua: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1' },
};
const name = process.argv[2] || 'android';
const out = process.argv[3] || '/tmp/shots/m';
const dev = DEVICES[name];
const URL_ = process.env.LUMI_URL || 'http://localhost:8765/?perf=1';
fs.mkdirSync(out, { recursive: true });

(async () => {
  const b = await chromium.launch({
    proxy: process.env.HTTPS_PROXY ? { server: process.env.HTTPS_PROXY, bypass: 'localhost,127.0.0.1' } : undefined,
    args: ['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--enable-precise-memory-info'],
  });
  const ctx = await b.newContext({ viewport: { width: dev.width, height: dev.height }, deviceScaleFactor: 2, hasTouch: true, isMobile: true, userAgent: dev.ua });
  const p = await ctx.newPage();
  const cdp = await ctx.newCDPSession(p);
  const errors = [];
  let appLine = '';
  p.on('pageerror', (e) => errors.push(e.message));
  p.on('console', (m) => {
    if (m.text().startsWith('perf: ')) appLine = m.text().slice(6);
    else if (m.type() === 'error') errors.push(m.text());
  });
  const wait = (ms) => p.waitForTimeout(ms);
  const shot = (s) => p.screenshot({ path: `${out}/${name}_${s}.png` });
  const touch = (type, pts) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: pts.map(([x, y], id) => ({ x, y, id })) });
  const tap = async (x, y) => { await touch('touchStart', [[x, y]]); await wait(60); await touch('touchEnd', []); };
  const cx = dev.width / 2, cy = dev.height * 0.48;

  async function drag(dx, dy, ms, steps = 20) {
    await touch('touchStart', [[cx - dx / 2, cy - dy / 2]]);
    for (let i = 1; i <= steps; i++) {
      await touch('touchMove', [[cx - dx / 2 + (dx * i) / steps, cy - dy / 2 + (dy * i) / steps]]);
      await wait(ms / steps);
    }
    await touch('touchEnd', []);
  }
  async function pinch(from, to, steps = 4) {
    // one finger above the other: side by side they would land on the buttons at the edge
    const pair = (d) => [[cx, cy - d / 2], [cx, cy + d / 2]];
    await touch('touchStart', pair(from));
    for (let i = 1; i <= steps; i++) {
      await touch('touchMove', pair(from + ((to - from) * i) / steps));
      await wait(40);
    }
    await touch('touchEnd', []);
    await wait(500);
  }

  // every frame the browser really showed
  async function measure(label, action) {
    await p.evaluate(() => {
      window.__f = [];
      window.__on = true;
      const tick = (t) => { window.__f.push(t); if (window.__on) requestAnimationFrame(tick); };
      requestAnimationFrame(tick);
    });
    await action();
    const f = await p.evaluate(() => { window.__on = false; return window.__f; });
    const gaps = f.slice(1).map((t, i) => t - f[i]).sort((a, z) => a - z);
    const at = (q) => (gaps.length ? gaps[Math.round((gaps.length - 1) * q)] : 0);
    const heap = await p.evaluate(() => (performance.memory ? performance.memory.usedJSHeapSize : 0));
    const sum = gaps.reduce((a, z) => a + z, 0);
    const row = {
      label,
      frames: gaps.length,
      fps: sum ? +((1000 * gaps.length) / sum).toFixed(1) : 0,
      p50: +at(0.5).toFixed(1),
      p95: +at(0.95).toFixed(1),
      over33ms: gaps.filter((g) => g > 33.4).length,
      jsHeapMB: +(heap / 1048576).toFixed(0),
      app: appLine,
    };
    console.log(JSON.stringify(row));
    await shot(label);
    return row;
  }

  await p.goto(URL_, { waitUntil: 'load' });
  await wait(15000);
  await shot('home');
  await tap(dev.width * 0.28, dev.height - 49); // 前往空島
  await wait(Number(process.env.LOAD_MS || 45000));
  await shot('island_first');
  await tap(dev.width - 158, dev.height - 47); // 略過引導
  await wait(4000);
  await shot('island_clear');
  if (process.env.ONLY_SHOTS) { await b.close(); return; }
  const rows = [];
  // the island map flies back to the little square
  const home = async () => { await tap(70, 193); await wait(2500); };
  const stay = () => wait(8000);
  const around = async () => { await drag(220, 120, 900); await drag(-220, -120, 900); await drag(0, 260, 900); await drag(0, -260, 900); };
  const fling = async () => { for (let i = 0; i < 4; i++) { await drag(i % 2 ? 260 : -260, 80, 120, 6); await wait(500); } };
  for (const [view, zoomIt] of [
    ['normal', async () => {}],
    ['whole', async () => { for (let i = 0; i < 3; i++) await pinch(220, 40); }],
    ['close', async () => { await home(); for (let i = 0; i < 3; i++) await pinch(50, 220); await home(); }],
  ]) {
    await zoomIt();
    await wait(6000); // pictures of the new view arrive
    rows.push(await measure(`${view}_stay`, stay));
    rows.push(await measure(`${view}_pan`, around));
    rows.push(await measure(`${view}_fling`, fling));
  }
  rows.push(await measure('pinch_in_and_out', async () => { for (let i = 0; i < 2; i++) { await pinch(300, 60); await pinch(60, 300); } }));
  await home();
  rows.push(await measure('long_stay_60s', () => wait(60000)));
  fs.writeFileSync(`${out}/${name}.json`, JSON.stringify({ device: name, viewport: [dev.width, dev.height], dpr: 2, rows, errors: errors.slice(0, 20) }, null, 2));
  console.log('errors:', errors.slice(0, 5));
  await b.close();
})();
