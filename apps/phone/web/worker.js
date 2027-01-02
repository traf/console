// Opens the app without a connection. The latest files always win: what's kept is only for when there's none.
const KEPT = "console-1";
const FILES = [
  "/", "/style.css", "/app.js", "/draw.js", "/link.js", "/panel.js", "/session.js", "/store.js", "/theme.css",
  "/manifest.webmanifest", "/icons/180.png", "/icons/192.png", "/fonts/Geist.ttf", "/fonts/GeistMono.ttf",
];

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(KEPT).then((cache) => cache.addAll(FILES)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches.keys()
      .then((names) => Promise.all(names.filter((name) => name !== KEPT).map((name) => caches.delete(name))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener("fetch", (event) => {
  const { pathname, origin } = new URL(event.request.url);
  if (event.request.method !== "GET" || origin !== location.origin || !FILES.includes(pathname)) return;
  event.respondWith(
    fetch(event.request)
      .then((response) => {
        if (response.ok) {
          const copy = response.clone();
          event.waitUntil(caches.open(KEPT).then((cache) => cache.put(pathname, copy)));
        }
        return response;
      })
      .catch(async () => (await caches.match(pathname)) ?? Response.error()),
  );
});
