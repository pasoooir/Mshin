#!/usr/bin/env python3
"""Guard WebGL startup against optional service-worker deadlocks."""
from pathlib import Path
import sys

PROJECT = Path(__file__).resolve().parents[1]
SHELL = PROJECT / "web" / "custom_game_shell.html"
WORKER = PROJECT / "web" / "mshin-cache-sw.js"
PROFILER = PROJECT / "tools" / "startup_profile_web.mjs"


def main() -> int:
    shell = SHELL.read_text(encoding="utf-8")
    worker = WORKER.read_text(encoding="utf-8")
    profiler = PROFILER.read_text(encoding="utf-8")
    errors = []

    if "await navigator.serviceWorker.ready" not in shell:
        errors.append("Service-worker activation must remain observable.")
    if "const cacheWaitMs = typeof DecompressionStream === 'function' ? 3500 : 1500;" not in shell:
        errors.append("Compressed WebAssembly support may extend service-worker activation only to a bounded 3500 ms wait.")
    if "timeoutId = window.setTimeout(() => resolve(null), cacheWaitMs);" not in shell:
        errors.append("Optional service-worker preparation must retain its bounded adaptive timeout.")
    if "Mshin cache preparation exceeded ' + cacheWaitMs" not in shell:
        errors.append("The adaptive cache-timeout fallback must be diagnosable.")
    if "prepareGameCache().then(() => {" not in shell or "window.__mshinEngineStartCalledAt = performance.now();" not in shell:
        errors.append("Engine start must be invoked after bounded cache preparation and timestamped.")
    if "window.__mshinCachePreparationTimedOutAt = performance.now();" not in shell:
        errors.append("A stalled optional cache setup must be observable in startup diagnostics.")
    if ".catch(showFailure)" not in shell:
        errors.append("Engine startup failures must remain visible to the player.")

    if 'taggedResponse(cached, "HIT")' not in worker:
        errors.append("Cached core resources must expose an explicit cache HIT.")
    if 'taggedResponse(response, "MISS")' not in worker:
        errors.append("Network core resources must expose an explicit cache MISS.")
    if "headers.delete(\"Content-Encoding\")" not in worker:
        errors.append("Rebuilt cached responses must not retain stale wire-encoding metadata.")
    if "fetchCoreAsset(request, url)" not in worker or 'new DecompressionStream("gzip")' not in worker:
        errors.append("WebAssembly sidecar delivery must decode gzip in the service worker and preserve a raw-asset fallback.")
    if 'headers.set("X-Mshin-Asset-Compression", "gzip")' not in worker:
        errors.append("Compressed WebAssembly responses must expose verifiable compression diagnostics.")
    if "await cache.put(" in worker or "event.waitUntil(cacheWriteLifetime)" not in worker or "completeCacheLifetime(cacheWrite)" not in worker:
        errors.append("Core asset caching must run in the background with a synchronously registered lifetime promise.")

    if "return cacheResponses;" not in profiler or "visit = async (kind, page, cacheResponses)" not in profiler:
        errors.append("WebGL cache response diagnostics must be passed into each measured visit.")
    if "warmHitsVerified" not in profiler or "coldMissesVerified" not in profiler:
        errors.append("Cold and warm PCK/WASM cache evidence must be verified explicitly.")
    if "wasmCompressionVerified" not in profiler:
        errors.append("Cold WebAssembly startup must prove that the compressed sidecar was actually used.")
    if "coldCacheWriteVerified" not in profiler:
        errors.append("The startup benchmark must wait for background cache writes before measuring warm navigation.")

    launcher = (PROJECT / "web" / "launcher.html").read_text(encoding="utf-8")
    if "width: min(520px, calc(100% - 28px))" not in launcher:
        errors.append("The authenticated splash panel must remain compact so the intro artwork stays visible.")
    if "height: 8px" not in launcher or "background: rgba(3, 15, 28, .56)" not in launcher:
        errors.append("The authenticated splash progress treatment must remain slim and translucent.")
    if "mshin_remember_google" not in launcher or "Max-Age=" not in launcher or "REMEMBER_GOOGLE_MAX_AGE_SECONDS = 34560000" not in launcher:
        errors.append("The remembered Google sign-in cookie must use the browser's 400-day persistent-cookie limit.")
    if "localStorage.setItem(REMEMBER_GOOGLE_STORAGE, '1')" not in launcher or "localStorage.getItem(REMEMBER_GOOGLE_STORAGE)" not in launcher:
        errors.append("Remembered Google sign-in must also persist without an application-defined expiry in localStorage.")
    if "rememberGoogleSignIn();" not in launcher or "hasRememberedGoogleSignIn()" not in launcher:
        errors.append("Remembered sign-in must be activated only after verified authentication and reused on next launch.")
    cookie_writer = launcher.split("const rememberGoogleSignIn = () => {", 1)[1].split("};", 1)[0]
    if any(secret in cookie_writer for secret in ("credential", "access_token", "id_token", "authResponseJson")):
        errors.append("Google credentials and session tokens must never be written to the remembered-sign-in cookie.")

    if errors:
        for error in errors:
            print(f"[StartupShellAudit] ERROR: {error}")
        return 1
    print("[StartupShellAudit] PASS: bounded cache setup, visible startup errors, PCK/WASM cache evidence, compact splash, persistent credential-free remembered sign-in.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
