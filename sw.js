// Serve from cache so the app works offline; refresh the cache when online.
const CACHE = 'countdown-timer-v1';
const FILES = ['./', 'index.html', 'manifest.webmanifest', 'icon.svg', 'icon.png'];

self.addEventListener('install', e => e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES))));

self.addEventListener('activate', e => e.waitUntil(caches.keys().then(keys =>
  Promise.all(keys.filter(k => k.startsWith('countdown-timer-') && k !== CACHE).map(k => caches.delete(k))))));

self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || new URL(e.request.url).origin !== location.origin) return;
  e.respondWith((async () => {
    const cache = await caches.open(CACHE);
    const cached = await cache.match(e.request, { ignoreSearch: true });
    const fresh = fetch(e.request).then(async res => {
      if (res.ok) await cache.put(e.request, res.clone());
      return res;
    });
    if (!cached) return fresh;
    e.waitUntil(fresh.catch(() => {}));
    return cached;
  })());
});
