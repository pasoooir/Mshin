#!/usr/bin/env python3
"""Measure full desktop process startup through StartupProfiler READY."""
import argparse
import json
import os
import re
import selectors
import statistics
import subprocess
import tempfile
import time
from pathlib import Path


MARKER = "[StartupProfiler] READY "


def median(values):
    return round(statistics.median(values), 1) if values else None


def read_process_memory(pid):
    result = {}
    status_path = Path(f"/proc/{pid}/status")
    if status_path.is_file():
        for line in status_path.read_text(encoding="utf-8", errors="ignore").splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[0].rstrip(":") in ("VmRSS", "VmHWM", "VmSize"):
                result[parts[0].rstrip(":") + "_kB"] = int(parts[1])
    rollup_path = Path(f"/proc/{pid}/smaps_rollup")
    if rollup_path.is_file():
        for line in rollup_path.read_text(encoding="utf-8", errors="ignore").splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[0].rstrip(":") in ("Rss", "Pss", "Private_Clean", "Private_Dirty", "Shared_Clean", "Shared_Dirty", "Swap"):
                result[parts[0].rstrip(":") + "_kB"] = int(parts[1])
    return result


def run_once(godot, project, home, kind, run_number, timeout_seconds):
    home = Path(home)
    home.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env["HOME"] = str(home)
    env["XDG_DATA_HOME"] = str(home / ".local" / "share")
    env["XDG_CONFIG_HOME"] = str(home / ".config")
    env["LIBGL_ALWAYS_SOFTWARE"] = "1"
    env["GODOT_SILENCE_ROOT_WARNING"] = "1"
    command = [godot, "--audio-driver", "Dummy", "--path", str(project)]
    started = time.monotonic()
    process = subprocess.Popen(
        command,
        cwd=str(project),
        env=env,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        bufsize=1,
    )
    lines = []
    ready_report = None
    memory_kb = {}
    frame_yields = []
    selector = selectors.DefaultSelector()
    selector.register(process.stdout, selectors.EVENT_READ)
    try:
        while time.monotonic() - started < timeout_seconds:
            events = selector.select(timeout=0.5)
            if not events:
                if process.poll() is not None:
                    break
                continue
            line = process.stdout.readline()
            if not line:
                if process.poll() is not None:
                    break
                continue
            lines.append(line.rstrip())
            if "[WorldPresentation] startup_frame_yield " in line:
                match = re.search(r"stage=([^ ]+) duration_ms=([0-9.]+)", line)
                if match:
                    frame_yields.append({
                        "stage": match.group(1),
                        "durationMs": round(float(match.group(2)), 1),
                    })
            if MARKER in line:
                payload = line.split(MARKER, 1)[1].strip()
                ready_report = json.loads(payload)
                break
        if ready_report is None:
            tail = "\n".join(lines[-80:])
            raise RuntimeError(
                f"{kind} desktop run {run_number} did not reach READY in "
                f"{timeout_seconds}s. Process exit={process.poll()}\n{tail}"
            )
        memory_kb = read_process_memory(process.pid)
    finally:
        selector.close()
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=8)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait(timeout=5)
        if process.stdout:
            process.stdout.close()

    wall_ms = (time.monotonic() - started) * 1000.0
    stage_totals = {}
    for record in ready_report.get("records", []):
        name = str(record.get("stage", "unknown"))
        stage_totals[name] = stage_totals.get(name, 0.0) + float(record.get("duration_ms", 0.0))
    result = {
        "kind": kind,
        "run": run_number,
        "wallClockMs": round(wall_ms, 1),
        "engineToReadyMs": round(float(ready_report.get("total_ms", 0.0)), 1),
        "completedStages": int(ready_report.get("completed_stages", 0)),
        "openStages": ready_report.get("open_stages", []),
        "memoryKb": memory_kb,
        "frameYieldsMs": frame_yields,
        "stageTotalsMs": {key: round(value, 1) for key, value in stage_totals.items()},
    }
    print("[DesktopStartupBenchmark] " + json.dumps(result, sort_keys=True), flush=True)
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--project", default="godot-city-buildit")
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--timeout-seconds", type=int, default=90)
    args = parser.parse_args()
    project = Path(args.project).resolve()
    results = []
    with tempfile.TemporaryDirectory(prefix="mshin-desktop-startup-") as temp_root:
        temp_root = Path(temp_root)
        for run_number in range(1, args.runs + 1):
            results.append(run_once(
                args.godot, project, temp_root / f"cold-profile-{run_number}",
                "cold", run_number, args.timeout_seconds
            ))
        warm_home = temp_root / "warm-profile-shared"
        # Prime the same user profile once; only the following three starts
        # are included in warm medians.
        run_once(args.godot, project, warm_home, "warmup", 0, args.timeout_seconds)
        for run_number in range(1, args.runs + 1):
            results.append(run_once(
                args.godot, project, warm_home, "warm", run_number,
                args.timeout_seconds
            ))

    for kind in ("cold", "warm"):
        subset = [item for item in results if item["kind"] == kind]
        print("[DesktopStartupBenchmark] MEDIAN " + json.dumps({
            "kind": kind,
            "runs": len(subset),
            "wallClockMs": median([item["wallClockMs"] for item in subset]),
            "engineToReadyMs": median([item["engineToReadyMs"] for item in subset]),
            "medianRssKb": median([item.get("memoryKb", {}).get("VmRSS_kB", 0) for item in subset]),
            "medianPeakRssKb": median([item.get("memoryKb", {}).get("VmHWM_kB", 0) for item in subset]),
            "medianPssKb": median([item.get("memoryKb", {}).get("Pss_kB", 0) for item in subset]),
        }, sort_keys=True), flush=True)


if __name__ == "__main__":
    main()
