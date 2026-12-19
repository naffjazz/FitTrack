// FitTrack service worker: precaches the app shell so it opens and works offline.
// Bump VERSION whenever any cached file changes, so users get the update.
const VERSION = 'v1';
const CACHE = `fittrack-${VERSION}`;
const SHELL = [
  './', './index.html', './manifest.json', './css/app.css',
  './js/app.js', './js/ui.js', './js/db.js', './js/store.js', './js/units.js', './js/nutrition.js',
  './js/goals.js', './js/weight.js', './js/plan.js', './js/claude.js',
  './js/views/onboarding.js', './js/views/profile-form.js', './js/views/today.js', './js/views/food.js',
  './js/views/workouts.js', './js/views/progress.js', './js/views/settings.js',
  './icons/icon-192.png', './icons/icon-512.png', './icons/icon-maskable-512.png', './icons/apple-touch-icon.png',
];

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL)));
  // Don't skipWaiting automatically; the page asks for it when the user taps "Update".
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter((k) => k.startsWith('fittrack-') && k !== CACHE).map((k) => caches.delete(k)));
    await self.clients.claim();
  })());
});

self.addEventListener('message', (event) => {
  if (event.data === 'skipWaiting') self.skipWaiting();
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;                      // Claude API POSTs go straight to the network
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;       // never cache third-party requests

  // App navigation: serve the cached shell (works offline), refresh it in the background.
  if (req.mode === 'navigate') {
    event.respondWith((async () => {
      const cached = await caches.match('./index.html');
      const network = fetch(req).then((res) => {
        if (res.ok) caches.open(CACHE).then((c) => c.put('./index.html', res.clone()));
        return res;
      }).catch(() => null);
      return cached || (await network) || new Response('Offline', { status: 503 });
    })());
    return;
  }

  // Static files: cache first, fall back to network and cache the result.
  event.respondWith((async () => {
    const cached = await caches.match(req, { ignoreSearch: true });
    if (cached) return cached;
    try {
      const res = await fetch(req);
      if (res.ok) (await caches.open(CACHE)).put(req, res.clone());
      return res;
    } catch {
      return new Response('', { status: 504 });
    }
  })());
});

// Lets the page show a notification (e.g. workout reminder) through the service worker,
// which iOS requires for Home Screen web apps.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(self.clients.matchAll({ type: 'window' }).then((wins) => {
    const win = wins[0];
    return win ? win.focus() : self.clients.openWindow('./#today');
  }));
});
