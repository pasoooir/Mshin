/* Version-scoped cache for immutable Godot WebGL resources. */
const BUILD_SHA = "__BUILD_SHA__";
const CACHE_PREFIX = "mshin-game-";
const CACHE_NAME = CACHE_PREFIX + BUILD_SHA;
const CORE_ASSET_PATTERN = /\.(?:pck|wasm|js)$/i;

self.addEventListener("install", event => {
  event.waitUntil(self.skipWaiting());
});

self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys
      .filter(key => key.startsWith(CACHE_PREFIX) && key !== CACHE_NAME)
      .map(key => caches.delete(key)));
    await self.clients.claim();
  })());
});

self.addEventListener("fetch", event => {
  const request = event.request;
  if (request.method !== "GET") return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin || !CORE_ASSET_PATTERN.test(url.pathname)) return;

  event.respondWith((async () => {
    const cache = await caches.open(CACHE_NAME);
    const cached = await cache.match(request, { ignoreSearch: true });
    if (cached) {
      const headers = new Headers(cached.headers);
      headers.set("X-Mshin-Cache", "HIT");
      return new Response(cached.body, {
        status: cached.status,
        statusText: cached.statusText,
        headers
      });
    }

    const response = await fetch(request);
    if (response.ok && response.status === 200) {
      try {
        const headers = new Headers(response.headers);
        headers.set("X-Mshin-Cache", "MISS");
        await cache.put(request, new Response(response.clone().body, {
          status: response.status,
          statusText: response.statusText,
          headers
        }));
      } catch (error) {
        console.warn("[MshinCache] Unable to persist asset; serving network response.", error);
      }
    }
    const headers = new Headers(response.headers);
    headers.set("X-Mshin-Cache", "MISS");
    return new Response(response.body, {
      status: response.status,
      statusText: response.statusText,
      headers
    });
  })());
});
