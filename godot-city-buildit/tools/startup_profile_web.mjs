import { chromium } from 'playwright';

const target = process.argv[2];
if (!target) throw new Error('Usage: node startup_profile_web.mjs <game-index-url>');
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
  for (let run = 1; run <= 3; run++) {
    const context = await browser.newContext({ viewport: { width: 1280, height: 720 }, deviceScaleFactor: 1 });
    const page = await context.newPage();
    page.on('console', message => {
      const line = message.text();
      if (line.includes('[StartupProfiler]')) console.log(line);
    });
    page.on('requestfailed', request => console.log('[StartupBenchmark] request_failed ' + request.url() + ' ' + (request.failure()?.errorText ?? 'unknown')));
    const visit = async kind => {
      const started = Date.now();
      if (kind === 'cold') {
        const url = new URL(target);
        url.searchParams.set('startup_profile_run', String(run));
        await page.goto(url.toString(), { waitUntil: 'domcontentloaded', timeout: 30000 });
      } else {
        await page.reload({ waitUntil: 'domcontentloaded', timeout: 30000 });
      }
      await page.waitForFunction(() => window.__mshinStartupProfile?.ready === true, null, { timeout: 120000 });
      const snapshot = await page.evaluate(() => window.__mshinStartupProfile.snapshot());
      const result = { run, kind, wallClockMs: Date.now() - started, ...snapshot };
      results.push(result);
      console.log('[StartupBenchmark] ' + JSON.stringify(result));
    };
    await visit('cold');
    await visit('warm');
    await context.close();
  }
  for (const kind of ['cold', 'warm']) {
    const subset = results.filter(result => result.kind === kind);
    console.log('[StartupBenchmark] MEDIAN ' + JSON.stringify({
      kind,
      runs: subset.length,
      pageToGameReadyMs: median(subset.map(item => item.pageToGameReadyMs).filter(Number.isFinite)),
      engineToGameReadyMs: median(subset.map(item => item.engineToGameReadyMs).filter(Number.isFinite)),
      wallClockMs: median(subset.map(item => item.wallClockMs)),
      resourceTransferBytes: median(subset.map(item => item.totalResourceTransferBytes))
    }));
  }
} finally {
  await browser.close();
}
