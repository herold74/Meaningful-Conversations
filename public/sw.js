const CACHE_NAME = 'meaningful-conversations-cache-v2.7.0-b6';
const APP_SHELL_URLS = [
  '/',
  '/index.html',
  '/icon-main.png',
  '/apple-touch-icon.png',
  '/manifest.json'
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME).then((cache) => {
      console.log('SW Installed: Caching app shell');
      return cache.addAll(APP_SHELL_URLS);
    })
  );
});

self.addEventListener('activate', (event) => {
  const cacheWhitelist = [CACHE_NAME];
  event.waitUntil(
    caches.keys().then((cacheNames) => {
      return Promise.all(
        cacheNames.map((cacheName) => {
          if (cacheWhitelist.indexOf(cacheName) === -1) {
            console.log('SW Activation: Deleting old cache', cacheName);
            return caches.delete(cacheName);
          }
        })
      );
    })
  );
  return self.clients.claim();
});

// Listen for messages from the client
self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SKIP_WAITING') {
    self.skipWaiting();
  }
  if (event.data && event.data.type === 'CLIENTS_CLAIM') {
    self.clients.claim();
  }
});

function isNetworkOnlyRequest(request) {
  // Never cache API or credentialed GETs — stale-while-revalidate left admin
  // lists (e.g. /api/admin/users) stuck without newly registered users.
  if (request.headers.has('Authorization')) {
    return true;
  }
  try {
    const { pathname } = new URL(request.url);
    return pathname === '/api' || pathname.startsWith('/api/');
  } catch {
    return false;
  }
}

self.addEventListener('fetch', (event) => {
  if (event.request.method !== 'GET') {
    return;
  }
  try {
    const protocol = new URL(event.request.url).protocol;
    if (protocol !== 'http:' && protocol !== 'https:') {
      return;
    }
  } catch {
    return;
  }

  if (isNetworkOnlyRequest(event.request)) {
    event.respondWith(fetch(event.request));
    return;
  }

  // Stale-while-revalidate for static/app-shell assets only.
  event.respondWith(
    caches.open(CACHE_NAME).then((cache) => {
      return cache.match(event.request).then((response) => {
        const fetchPromise = fetch(event.request).then((networkResponse) => {
          if (networkResponse && networkResponse.status === 200) {
            cache.put(event.request, networkResponse.clone());
          }
          return networkResponse;
        }).catch(err => {
            console.warn('SW Fetch failed for:', event.request.url, err);
        });
        return response || fetchPromise;
      });
    })
  );
});
