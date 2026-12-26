/* Version-scoped cache for immutable Godot WebGL resources. */
const BUILD_SHA = "__BUILD_SHA__";
const CACHE_PREFIX = "mshin-game-";
const CACHE_NAME = CACHE_PREFIX + BUILD_SHA;
const CORE_ASSET_PATTERN = /\.(?:pck|wasm|js)$/i;

function taggedResponse(response, cacheStatus) {
  const headers = new Headers(response.headers);
  headers.set("X-Mshin-Cache", cacheStatus);
  const payloadLength = response.headers.get("X-Mshin-Payload-Length") || response.headers.get("Content-Length");
  if (payloadLength) headers.set("X-Mshin-Payload-Length", payloadLength);
  // Fetch exposes decoded response bodies. Remove wire-encoding metadata before
  // rebuilding the response so cached bytes are never decoded a second time.
  headers.delete("Content-Encoding");
  headers.delete("Content-Length");
  headers.delete("Transfer-Encoding");
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers
  });
}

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

async function fetchCoreAsset(request, url) {
  // GitHub Pages serves WebAssembly without Content-Encoding. Ship a gzip
  // sidecar and decode it in the service worker so the first controlled visit
  // transfers ~8 MB instead of the 35 MB raw module. Browsers without
  // DecompressionStream, or deployments missing the sidecar, safely fall back.
  if (/\.wasm$/i.test(url.pathname) && typeof DecompressionStream !== "undefined") {
    const compressedUrl = new URL(url.href);
    compressedUrl.pathname += ".gz";
    try {
      const compressed = await fetch(new Request(compressedUrl.toString(), {
        method: "GET",
        credentials: request.credentials,
        cache: "force-cache"
      }));
      if (compressed.ok && compressed.status === 200) {
        const responseIsHttpEncoded = /\bgzip\b/i.test(compressed.headers.get("Content-Encoding") || "");
        const body = responseIsHttpEncoded
          ? compressed.body
          : compressed.body.pipeThrough(new DecompressionStream("gzip"));
        const headers = new Headers(compressed.headers);
        headers.delete("Content-Encoding");
        headers.delete("Content-Length");
        headers.delete("Content-Range");
        headers.set("Content-Type", "application/wasm");
        headers.set("X-Mshin-Payload-Length", compressed.headers.get("Content-Length") || "0");
        headers.set("X-Mshin-Asset-Compression", "gzip");
        return new Response(body, { status: 200, headers });
      }
    } catch (error) {
      console.warn("[MshinCache] Compressed WASM unavailable; using the original asset.", error);
    }
  }
  return fetch(request);
}

self.addEventListener("fetch", event => {
  const request = event.request;
  if (request.method !== "GET") return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin || !CORE_ASSET_PATTERN.test(url.pathname)) return;

  event.respondWith((async () => {
    const cache = await caches.open(CACHE_NAME);
    const cached = await cache.match(request, { ignoreSearch: true });
    if (cached) return taggedResponse(cached, "HIT");

    const response = await fetchCoreAsset(request, url);
    if (response.ok && response.status === 200) {
      // Do not hold the game behind a full CacheStorage write. Streaming the
      // response to Godot and the cache concurrently avoids buffering the
      // decompressed 35 MB WASM while the cache branch finishes first.
      try {
        const cacheWrite = cache.put(request, taggedResponse(response.clone(), "MISS"))
          .catch(error => console.warn("[MshinCache] Unable to persist asset; serving network response.", error));
        event.waitUntil(cacheWrite);
      } catch (error) {
        console.warn("[MshinCache] Unable to schedule asset caching; serving network response.", error);
      }
    }
    return taggedResponse(response, "MISS");
  })());
});
