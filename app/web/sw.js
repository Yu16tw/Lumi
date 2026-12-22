// Offline support of the LUMI web version.
// App files: from the network when there is one, so an update arrives at once.
// Pictures and data: from the phone once they have been seen.
const VERSION = 'lumi-__BUILD__';
const SHELL = ['./', 'index.html', 'manifest.json', 'flutter_bootstrap.js', 'main.dart.js', 'sqlite3.wasm', 'sqflite_sw.js',
  'assets/AssetManifest.bin.json', 'assets/FontManifest.json', 'icons/Icon-192.png'];

self.addEventListener('install', (e) => {
  self.skipWaiting();
  // one missing file must not stop the others
  e.waitUntil(caches.open(VERSION).then((c) => Promise.allSettled(SHELL.map((u) => c.add(u)))));
});

self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys()
    .then((ks) => Promise.all(ks.filter((k) => k.startsWith('lumi-') && k !== VERSION).map((k) => caches.delete(k))))
    .then(() => self.clients.claim()));
});

const keep = async (req, res) => {
  if (res.ok && res.type !== 'opaque') (await caches.open(VERSION)).put(req, res.clone()).catch(() => {});
  return res;
};

self.addEventListener('fetch', (e) => {
  const req = e.request, url = new URL(req.url);
  // Flutter fetches the Chinese font piece by piece from here
  const font = url.hostname === 'fonts.gstatic.com';
  if (req.method !== 'GET' || (url.origin !== location.origin && !font) || req.headers.has('range')) return;
  const still = font || /\/assets\/(assets|fonts|packages|shaders)\/|\/canvaskit\/|\/icons\//.test(url.pathname);
  e.respondWith(still
    ? caches.match(req).then((hit) => hit || fetch(req).then((r) => keep(req, r)))
    : fetch(req).then((r) => keep(req, r)).catch(() => caches.match(req, { ignoreSearch: true }).then((hit) => hit || caches.match('./'))));
});
