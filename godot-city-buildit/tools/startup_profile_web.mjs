import { chromium } from 'playwright';

const target = process.argv[2];
const liveTarget = process.argv[3] || null;
if (!target) throw new Error('Usage: node startup_profile_web.mjs <game-index-url> [live-game-index-url]');
const browser = await chromium.launch({
  headless: true,
  timeout: 30000,
  args: ['--no-sandbox', '--disable-dev-shm-usage', '--use-gl=angle', '--use-angle=swiftshader']
});
const results = [];
const median = values => {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.floor(sorted.length / 2)] ?? null;
};
try {
const completeSyntheticAuthGate = async page => {
  await page.waitForFunction(() => {
    const track = document.getElementById('progress-track');
    return typeof window.mshinCompleteAuthenticatedLoading === 'function'
      && track?.getAttribute('aria-valuenow') === '70';
  }, null, { timeout: 120000, polling: 100 });
  const gate = await page.evaluate(() => ({
    progress: document.getElementById('progress-track')?.getAttribute('aria-valuenow') ?? null,
    callbackReady: typeof window.mshinCompleteAuthenticatedLoading === 'function',
    alreadyCompleted: window.__mshinAuthenticatedLoadingComplete === true
  }));
  if (gate.progress !== '70' || !gate.callbackReady || gate.alreadyCompleted) {
    throw new Error('Startup benchmark did not observe the mandatory unauthenticated 70% gate: ' + JSON.stringify(gate));
  }
  await page.evaluate(() => window.mshinCompleteAuthenticatedLoading());
  await page.waitForFunction(() => window.__mshinAuthenticatedLoadingComplete === true
    && !document.getElementById('status')
    && window.__mshinStartupProfile?.ready === true, null, { timeout: 30000, polling: 100 });
  await page.waitForFunction(() => Number.isFinite(window.__mshinStartupProfile?.cityVisibleAt), null, { timeout: 10000, polling: 50 });
  // This synthetic gate models the first moment the restored city is interactive.
  await page.evaluate(() => window.mshinMarkPlayable());
  await page.waitForFunction(() => Number.isFinite(window.__mshinStartupProfile?.playableAt), null, { timeout: 10000, polling: 50 });
};
  // Simulate a service worker whose activation promise never resolves.
  // The game must still invoke engine.startGame after the bounded cache wait.
  {
    const context = await browser.newContext({ viewport: { width: 844, height: 390 }, deviceScaleFactor: 1, hasTouch: true });
    const page = await context.newPage();
    await page.addInitScript(() => {
      const stalledServiceWorker = {
        register: async () => ({}),
        ready: new Promise(() => {}),
        controller: null,
        addEventListener() {}
      };
      Object.defineProperty(navigator, 'serviceWorker', {
        configurable: true,
        value: stalledServiceWorker
      });
    });
    const started = Date.now();
    const url = new URL(target);
    url.searchParams.set('startup_profile_stalled_cache', '1');
    await page.goto(url.toString(), { waitUntil: 'domcontentloaded', timeout: 30000 });
    await page.waitForFunction(
      () => Number.isFinite(window.__mshinEngineStartCalledAt),
      null,
      { timeout: 10000 }
    );
    const result = await page.evaluate(() => ({
      engineStartDelayMs: Math.round(window.__mshinEngineStartCalledAt - window.__mshinStartupProfile.pageStartedAt),
      cacheFallbackDelayMs: Number.isFinite(window.__mshinCachePreparationTimedOutAt)
        ? Math.round(window.__mshinCachePreparationTimedOutAt - window.__mshinStartupProfile.pageStartedAt)
        : null
    }));
    console.log('[StartupBenchmark] STALLED_CACHE_FALLBACK ' + JSON.stringify({
      wallClockMs: Date.now() - started,
      ...result
    }));
    if (result.cacheFallbackDelayMs === null || result.cacheFallbackDelayMs > 4000 || result.engineStartDelayMs > 4500) {
      throw new Error('A stalled optional service worker exceeded the bounded startup fallback window.');
    }
    await page.close();
    await context.close();
  }
  for (let run = 1; run <= 3; run++) {
    const context = await browser.newContext({ viewport: { width: 844, height: 390 }, deviceScaleFactor: 1, hasTouch: true });
    const attachDiagnostics = page => {
      const cacheResponses = [];
      page.route('**/v1/auth/nonce**', route => route.fulfill({
        status: 200,
        contentType: 'application/json',
        headers: {
          'Access-Control-Allow-Origin': new URL(target).origin,
          'Access-Control-Allow-Methods': 'GET, OPTIONS',
          'Access-Control-Allow-Headers': 'Content-Type',
          'Vary': 'Origin'
        },
        body: JSON.stringify({ nonce: 'B'.repeat(43) })
      }));
      page.on('console', message => {
        const line = message.text();
        if (line.includes('[StartupProfiler]')) console.log(line);
      });
      page.on('request', request => {
        if (/\.(pck|wasm)(?:$|\?)/i.test(request.url())) {
          const headers = request.headers();
          console.log('[StartupBenchmark] REQUEST ' + JSON.stringify({
            url: request.url(),
            cacheControl: headers['cache-control'] || null,
            pragma: headers.pragma || null,
            resourceType: request.resourceType()
          }));
        }
      });
      page.on('response', response => {
        if (/\.(pck|wasm)(?:$|\?)/i.test(response.url())) {
          const headers = response.headers();
          const cacheStatus = headers['x-mshin-cache'] || null;
          const payloadBytes = Number(headers['x-mshin-payload-length'] || 0);
          cacheResponses.push({
            url: response.url(),
            cacheStatus,
            payloadBytes: Number.isFinite(payloadBytes) ? payloadBytes : 0,
            compression: headers['x-mshin-asset-compression'] || null,
            fromServiceWorker: response.fromServiceWorker()
          });
          console.log('[StartupBenchmark] RESPONSE ' + JSON.stringify({
            url: response.url(),
            status: response.status(),
            cacheStatus,
            fromServiceWorker: response.fromServiceWorker(),
            cacheControl: headers['cache-control'] || null,
            contentEncoding: headers['content-encoding'] || null,
            etag: headers.etag || null,
            contentLength: headers['content-length'] || null
          }));
        }
      });
      page.on('requestfailed', request => console.log('[StartupBenchmark] request_failed ' + request.url() + ' ' + (request.failure()?.errorText ?? 'unknown')));
      return cacheResponses;
    };
    const visit = async (kind, page, cacheResponses) => {
      const started = Date.now();
      if (kind === 'cold') {
        const url = new URL(target);
        url.searchParams.set('startup_profile_run', String(run));
        await page.goto(url.toString(), { waitUntil: 'domcontentloaded', timeout: 30000 });
      } else {
        // A second page in the same context performs a normal navigation and
        // shares the browser cache populated by the cold page. page.reload()
        // forces revalidation and is not a valid warm-cache measurement.
        await page.goto(target, { waitUntil: 'domcontentloaded', timeout: 30000 });
      }
      await completeSyntheticAuthGate(page);
      await page.waitForFunction(() => window.__mshinStartupProfile?.ready === true, null, { timeout: 120000 });
      const snapshot = await page.evaluate(() => ({
        ...window.__mshinStartupProfile.snapshot(),
        cacheWorkerControlled: Boolean(window.__mshinCacheWorkerControlled)
      }));
      const coreCacheResponses = cacheResponses.filter(item => /\.(?:pck|wasm)$/i.test(item.url));
      const measuredCoreTransferBytes = coreCacheResponses
        .filter(item => item.cacheStatus === 'MISS')
        .reduce((sum, item) => sum + item.payloadBytes, 0);
      const result = {
        run,
        kind,
        wallClockMs: Date.now() - started,
        ...snapshot,
        resourceTimingTransferBytes: snapshot.totalResourceTransferBytes,
        totalResourceTransferBytes: measuredCoreTransferBytes,
        coreCacheResponses
      };
      results.push(result);
      console.log('[StartupBenchmark] ' + JSON.stringify(result));
      return result;
    };
    const coldPage = await context.newPage();
    const coldCacheResponses = attachDiagnostics(coldPage);
    const coldResult = await visit('cold', coldPage, coldCacheResponses);
    // CacheStorage writes run in the background so the game can consume the
    // decompressed stream immediately. Wait for those writes only in this
    // benchmark, before measuring the separate warm-cache navigation.
    const coldCacheWriteVerified = await coldPage.evaluate(async () => {
      const cacheName = (await caches.keys()).find(name => name.startsWith('mshin-game-'));
      if (!cacheName) return false;
      const cache = await caches.open(cacheName);
      const wasmUrl = new URL('index.wasm', window.location.href);
      const pckUrl = new URL('index.pck', window.location.href);
      const deadline = Date.now() + 20000;
      while (Date.now() < deadline) {
        const [wasmEntry, pckEntry] = await Promise.all([
          cache.match(wasmUrl.toString(), { ignoreSearch: true }),
          cache.match(pckUrl.toString(), { ignoreSearch: true })
        ]);
        if (wasmEntry && pckEntry) return true;
        await new Promise(resolve => setTimeout(resolve, 100));
      }
      return false;
    });
    console.log('[StartupBenchmark] CACHE_WRITE ' + JSON.stringify({ run, coldCacheWriteVerified }));
    if (!coldCacheWriteVerified) {
      throw new Error('Background CacheStorage writes did not finish for both cold PCK and WASM assets.');
    }
    // Stop the cold game before launching the warm copy. Keeping two live
    // WebGL games in one browser context serializes GPU work and invalidates
    // the warm-start timing, while closing a page preserves the context cache.
    await coldPage.close();
    const warmPage = await context.newPage();
    const warmCacheResponses = attachDiagnostics(warmPage);
    const warmResult = await visit('warm', warmPage, warmCacheResponses);
    const coreAssets = ['pck', 'wasm'];
    const coldMissesVerified = coreAssets.every(ext => coldResult.coreCacheResponses.some(item =>
      item.url.toLowerCase().endsWith('.' + ext) && item.cacheStatus === 'MISS'
    ));
    const warmHitsVerified = coreAssets.every(ext => warmResult.coreCacheResponses.some(item =>
      item.url.toLowerCase().endsWith('.' + ext) && item.cacheStatus === 'HIT'
    ));
    const coldWasmResponse = coldResult.coreCacheResponses.find(item => /\.wasm$/i.test(item.url));
    const coldWasmResource = coldResult.resources.find(item => /\.wasm(?:$|\?)/i.test(item.url));
    const wasmCompressionVerified = Boolean(coldWasmResponse && coldWasmResource
      && coldWasmResponse.compression === 'gzip'
      && coldWasmResponse.payloadBytes > 0
      && coldWasmResponse.payloadBytes < coldWasmResource.decodedBytes * 0.5);
    const cacheWarmVerified = coldResult.cacheWorkerControlled && warmResult.cacheWorkerControlled
      && coldMissesVerified && warmHitsVerified && wasmCompressionVerified;
    console.log('[StartupBenchmark] CACHE ' + JSON.stringify({
      run,
      cacheWarmVerified,
      cacheWorkerControlled: warmResult.cacheWorkerControlled,
      coldMissesVerified,
      warmHitsVerified,
      wasmCompressionVerified,
      coldCacheResponses: coldResult.coreCacheResponses,
      warmCacheResponses: warmResult.coreCacheResponses,
      coldBytes: coldResult.totalResourceTransferBytes,
      warmBytes: warmResult.totalResourceTransferBytes
    }));
    await warmPage.close();
    if (!cacheWarmVerified) {
      throw new Error('WebGL startup must use the service-worker cache for warm PCK/WASM loads and transfer the compressed WASM sidecar on cold load.');
    }
    await context.close();
  }
  for (const kind of ['cold', 'warm']) {
    const subset = results.filter(result => result.kind === kind);
    console.log('[StartupBenchmark] MEDIAN ' + JSON.stringify({
      kind,
      runs: subset.length,
      pageToGameReadyMs: median(subset.map(item => item.pageToGameReadyMs).filter(Number.isFinite)),
      pageToFirstRenderMs: median(subset.map(item => item.pageToFirstRenderMs).filter(Number.isFinite)),
      pageToCityVisibleMs: median(subset.map(item => item.pageToCityVisibleMs).filter(Number.isFinite)),
      pageToPlayableMs: median(subset.map(item => item.pageToPlayableMs).filter(Number.isFinite)),
      engineToGameReadyMs: median(subset.map(item => item.engineToGameReadyMs).filter(Number.isFinite)),
      wallClockMs: median(subset.map(item => item.wallClockMs)),
      resourceTransferBytes: median(subset.map(item => item.totalResourceTransferBytes))
    }));
  }
  if (liveTarget) {
    const context = await browser.newContext({ viewport: { width: 844, height: 390 }, deviceScaleFactor: 1, hasTouch: true });
    const attachLiveReadyProbe = async page => {
      page.route('**/v1/auth/nonce**', route => route.fulfill({
        status: 200,
        contentType: 'application/json',
        headers: {
          'Access-Control-Allow-Origin': new URL(liveTarget).origin,
          'Access-Control-Allow-Methods': 'GET, OPTIONS',
          'Access-Control-Allow-Headers': 'Content-Type',
          'Vary': 'Origin'
        },
        body: JSON.stringify({ nonce: 'B'.repeat(43) })
      }));
      await page.addInitScript(() => {
        window.__mshinLiveStartAt = performance.now();
        window.__mshinLiveReady = false;
        Object.defineProperty(window, 'mshinGameReady', {
          configurable: true,
          get() { return undefined; },
          set(callback) {
            if (typeof callback !== 'function') return;
            Object.defineProperty(window, 'mshinGameReady', {
              configurable: true,
              writable: true,
              value: function (...args) {
                window.__mshinLiveReadyAt = performance.now();
                window.__mshinLiveReady = true;
                return callback.apply(this, args);
              }
            });
          }
        });
      });
      page.on('request', request => {
        if (/\.(pck|wasm)(?:$|\?)/i.test(request.url())) {
          const headers = request.headers();
          console.log('[LiveStartupBenchmark] REQUEST ' + JSON.stringify({
            url: request.url(),
            cacheControl: headers['cache-control'] || null,
            pragma: headers.pragma || null,
            resourceType: request.resourceType()
          }));
        }
      });
      page.on('response', response => {
        if (/\.(pck|wasm)(?:$|\?)/i.test(response.url())) {
          const headers = response.headers();
          console.log('[LiveStartupBenchmark] RESPONSE ' + JSON.stringify({
            url: response.url(),
            status: response.status(),
            cacheControl: headers['cache-control'] || null,
            contentEncoding: headers['content-encoding'] || null,
            etag: headers.etag || null,
            contentLength: headers['content-length'] || null
          }));
        }
      });
      page.on('requestfailed', request => console.log('[LiveStartupBenchmark] request_failed ' + request.url() + ' ' + (request.failure()?.errorText ?? 'unknown')));
    };
    const measureLive = async (kind, page) => {
      const started = Date.now();
      const url = new URL(liveTarget);
      if (kind === 'cold') url.searchParams.set('startup_profile_live_run', 'cold');
      await page.goto(url.toString(), { waitUntil: 'domcontentloaded', timeout: 60000 });
      await completeSyntheticAuthGate(page);
      await page.waitForFunction(() => window.__mshinLiveReady === true, null, { timeout: 120000 });
      const snapshot = await page.evaluate(() => {
        const readyAt = window.__mshinLiveReadyAt;
        const pageStart = window.__mshinLiveStartAt;
        const resources = performance.getEntriesByType('resource')
          .filter(entry => /\.(pck|wasm|js)(?:$|\?)/i.test(entry.name))
          .map(entry => ({
            url: entry.name,
            durationMs: Math.round(entry.duration * 10) / 10,
            transferBytes: entry.transferSize || 0,
            encodedBytes: entry.encodedBodySize || 0,
            decodedBytes: entry.decodedBodySize || 0,
            responseEndMs: Math.round(entry.responseEnd * 10) / 10
          }));
        const lastResourceEnd = Math.max(0, ...resources.map(item => item.responseEndMs));
        return {
          pageToGameReadyMs: Math.round((readyAt - pageStart) * 10) / 10,
          pageToLastCoreResourceMs: lastResourceEnd,
          postResourceStartupMs: Math.round((readyAt - pageStart - lastResourceEnd) * 10) / 10,
          resources,
          totalResourceTransferBytes: resources.reduce((sum, item) => sum + item.transferBytes, 0)
        };
      });
      const result = { kind, wallClockMs: Date.now() - started, ...snapshot };
      console.log('[LiveStartupBenchmark] ' + JSON.stringify(result));
      return result;
    };
    try {
      const coldPage = await context.newPage();
      await attachLiveReadyProbe(coldPage);
      const cold = await measureLive('cold', coldPage);
      await coldPage.close();
      const warmPage = await context.newPage();
      await attachLiveReadyProbe(warmPage);
      const warm = await measureLive('warm', warmPage);
      console.log('[LiveStartupBenchmark] CACHE ' + JSON.stringify({
        cacheWarmVerified: warm.totalResourceTransferBytes <= cold.totalResourceTransferBytes * 0.1,
        coldBytes: cold.totalResourceTransferBytes,
        warmBytes: warm.totalResourceTransferBytes
      }));
      await warmPage.close();
    } catch (error) {
      console.log('[LiveStartupBenchmark] ERROR ' + (error?.stack || String(error)));
    } finally {
      await context.close();
    }
  }
} finally {
  await browser.close();
}
