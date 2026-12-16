const prefix = `jr-photo-pwa:${self.registration.scope}:`;
const cacheName = prefix + '3f84bf1e714fe29b';
const paths = ['index.html', 'style.css', 'app.js', 'manifest.webmanifest', 'icon-192.png', 'icon-512.png'];
const urls = paths.map(path => new URL(path, self.registration.scope).href);
const index = urls[0];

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
