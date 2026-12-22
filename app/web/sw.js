// Offline support of the LUMI web version.
//
// One version = one complete cache. What is running stays consistent until the
// player taps the "new version" note in index.html (or closes LUMI): only then
// the waiting version takes over. Pictures that did not change are carried over
// from the old cache, so an update does not download everything again.
// The player's data is in IndexedDB and is never touched here.
const VERSION = 'lumi-__BUILD__';
const FONTS = 'lumifonts';
const LIST = 'files.json'; // path -> short hash, written by art/pipeline/web_files.py
const SHELL = ['./', 'index.html', 'manifest.json', 'flutter_bootstrap.js', 'main.dart.js', 'sqlite3.wasm', 'sqflite_sw.js',
  'assets/AssetManifest.bin.json', 'assets/FontManifest.json', 'icons/Icon-192.png', LIST];
const ROOT = new URL('./', self.location).href;

async function install() {
  const mine = await caches.open(VERSION);
  // straight from the server, not from the browser's own ten-minute memory;
  // these belong together: if one is missing, the old version simply stays
  await mine.addAll(SHELL.map((u) => new Request(u, { cache: 'reload' })));
  try {
    const now = await (await mine.match(LIST)).json();
    for (const name of await caches.keys()) {
      if (!name.startsWith('lumi-') || name === VERSION) continue;
      const old = await caches.open(name), list = await old.match(LIST);
      if (!list) continue;
      const then = await list.json();
      for (const req of await old.keys()) {
        const p = decodeURIComponent(req.url.slice(ROOT.length));
        if (now[p] && now[p] === then[p] && !(await mine.match(req))) await mine.put(req, await old.match(req));
      }
    }
  } catch (_) { /* then they are simply downloaded when needed */ }
}

self.addEventListener('install', (e) => e.waitUntil(install()));

self.addEventListener('message', (e) => { if (e.data === 'take-over') self.skipWaiting(); });

self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys()
    .then((ks) => Promise.all(ks.filter((k) => k.startsWith('lumi-') && k !== VERSION).map((k) => caches.delete(k))))
    .then(() => self.clients.claim()));
});

const keep = async (name, req, res) => {
  if (res.ok && res.type !== 'opaque') (await caches.open(name)).put(req, res.clone()).catch(() => {});
  return res;
};

self.addEventListener('fetch', (e) => {
  const req = e.request, url = new URL(req.url);
  // Flutter fetches the Chinese font piece by piece from here
  const font = url.hostname === 'fonts.gstatic.com';
  if (req.method !== 'GET' || (!req.url.startsWith(ROOT) && !font) || req.headers.has('range')) return;
  if (font) {
    e.respondWith(caches.match(req).then((hit) => hit || fetch(req).then((r) => keep(FONTS, req, r))));
    return;
  }
  e.respondWith(caches.open(VERSION).then(async (mine) => {
    const page = req.mode === 'navigate';
    const hit = await mine.match(page ? './' : req, { ignoreSearch: true });
    if (hit) return hit;
    return fetch(req).then((r) => keep(VERSION, req, r));
  }));
});
