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
    if "new Promise(resolve => {\n              timeoutId = window.setTimeout(() => resolve(null), 1500);" not in shell:
        errors.append("Optional service-worker preparation must have a bounded 1500 ms wait.")
    if "Mshin cache preparation exceeded 1500 ms" not in shell:
        errors.append("The cache-timeout fallback must be diagnosable.")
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

    if "return cacheResponses;" not in profiler or "visit = async (kind, page, cacheResponses)" not in profiler:
        errors.append("WebGL cache response diagnostics must be passed into each measured visit.")
    if "warmHitsVerified" not in profiler or "coldMissesVerified" not in profiler:
        errors.append("Cold and warm PCK/WASM cache evidence must be verified explicitly.")

    if errors:
        for error in errors:
            print(f"[StartupShellAudit] ERROR: {error}")
        return 1
    print("[StartupShellAudit] PASS: optional cache setup is bounded, startup errors remain visible, and PCK/WASM cache evidence is explicit.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
