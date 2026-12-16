const prefix = `jr-photo-pwa:${self.registration.scope}:`;
const cacheName = prefix + '0da5f600abc26175';
const paths = ["app.js","exif.js","icon-192.png","icon-512.png","library.js","manifest.webmanifest","preview-worker.js","storage.js","index.html","desktop-ui.js"];
const urls = paths.map(path => new URL(path, self.registration.scope).href);
const index = new URL('index.html', self.registration.scope).href;

self.addEventListener('install', event => {
  event.waitUntil(caches.open(cacheName).then(cache =>
    cache.addAll(urls.map(url => new Request(url, {cache: 'reload'})))));
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(names.filter(name => name.startsWith(prefix) && name !== cacheName).map(name => caches.delete(name)));
    await self.clients.claim();
  })());
});

self.addEventListener('message', event => {
  if (event.data === 'apply-update') event.waitUntil(self.skipWaiting());
});

self.addEventListener('fetch', event => {
  if (event.request.method !== 'GET') return;
  const url = new URL(event.request.url);
  const scope = new URL(self.registration.scope);
  if (url.origin !== scope.origin) return;
  const start = url.pathname === scope.pathname || url.pathname === new URL(index).pathname;
  const cachedUrl = event.request.mode === 'navigate' && start ? index : url.href;
  if (!urls.includes(cachedUrl)) return;
  event.respondWith((async () => {
    const cache = await caches.open(cacheName);
    return (await cache.match(cachedUrl)) || fetch(event.request);
  })());
});
