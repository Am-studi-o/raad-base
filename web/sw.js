// The wasm is 9.7 MB gzipped and its name never changes, so every visit after the ten-minute
// max-age re-downloads it - 75 seconds of the load on a slow link, measured. The pack already
// carries its commit in its name, so it is safe to keep as well.
//
// Stale-while-revalidate, not a blind cache: a cached copy is served at once and a revalidation
// runs in the background. If the engine is upgraded and the wasm changes, the next visit picks up
// the new bytes instead of running the old engine against a new pack, which would just crash.
const CACHE = 'raad-boot-v1';

self.addEventListener('install', function () {
  self.skipWaiting();
});

self.addEventListener('activate', function (event) {
  event.waitUntil(self.clients.claim());
});

function cacheable(url) {
  if (/\/index\.wasm$/.test(url.pathname)) return true;
  if (/\/index\.[0-9a-f]{7,40}\.pck$/.test(url.pathname)) return true;
  return false;
}

self.addEventListener('fetch', function (event) {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  if (!cacheable(url)) return;

  event.respondWith((async function () {
    const cache = await caches.open(CACHE);
    const hit = await cache.match(req);
    const network = fetch(req, { cache: 'no-cache' }).then(function (res) {
      if (res && res.ok) cache.put(req, res.clone());
      return res;
    }).catch(function () { return null; });
    if (hit) {
      event.waitUntil(network);
      return hit;
    }
    const res = await network;
    return res || Response.error();
  })());
});
