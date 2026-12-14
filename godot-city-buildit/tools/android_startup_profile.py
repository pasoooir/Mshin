#!/usr/bin/env python3
"""Profile Android cold and warm app starts through StartupProfiler READY_SUMMARY."""
import argparse
import json
import re
import queue
import threading
import statistics
import subprocess
import time

MARKER = "[StartupProfiler] READY_SUMMARY "


def adb(*args, timeout=30, check=True):
    return subprocess.run(
        ["adb", *args],
        check=check,
        capture_output=True,
        text=True,
        timeout=timeout,
    )


def median(values):
    return round(statistics.median(values), 1) if values else None


def get_process_pid(package):
    output = adb("shell", "pidof", package, check=False, timeout=15).stdout.strip()
    return output.split()[0] if output else None


def wait_for_process_exit(package, timeout_seconds=10):
    deadline = time.monotonic() + timeout_seconds
    while time.monotonic() < deadline:
        if get_process_pid(package) is None:
            return
        time.sleep(0.2)
    raise RuntimeError(f"Android package {package} did not stop after force-stop.")


def read_memory(package):
    output = adb("shell", "dumpsys", "meminfo", package, timeout=30).stdout
    result = {}
    for line in output.splitlines():
        pss = re.search(r"TOTAL PSS:\s*([\d,]+)", line)
        graphics = re.search(r"^\s*Graphics:\s*([\d,]+)", line)
        if pss:
            result["totalPssKb"] = int(pss.group(1).replace(",", ""))
        if graphics:
            result["graphicsPssKb"] = int(graphics.group(1).replace(",", ""))
    if result.get("totalPssKb", 0) <= 0:
        raise RuntimeError(f"Android memory profile did not find a live process for {package}:\n{output}")
    return result


def launch_and_measure(package, kind, run_number, timeout_seconds):
    adb("shell", "am", "force-stop", package, check=False)
    wait_for_process_exit(package)
    if kind == "cold":
        cleared = adb("shell", "pm", "clear", package, timeout=60).stdout
        if "Success" not in cleared:
            raise RuntimeError("Android pm clear failed: " + cleared)

    adb("logcat", "-c", timeout=15)
    lines = []
    stage_records = []
    frame_yields = []
    ready = None
    log_lines = queue.Queue()

    def pump_logcat():
        for log_line in logcat.stdout:
            log_lines.put(log_line.rstrip())
        log_lines.put(None)

    reader = None
    logcat = None
    started = time.monotonic()
    try:
        launch = adb(
            "shell", "monkey", "-p", package,
            "-c", "android.intent.category.LAUNCHER", "1",
            timeout=30,
        )
        if launch.returncode != 0:
            raise RuntimeError("Android launcher failed: " + launch.stdout + launch.stderr)

        pid_deadline = time.monotonic() + 15
        process_pid = None
        while time.monotonic() < pid_deadline:
            process_pid = get_process_pid(package)
            if process_pid:
                break
            time.sleep(0.1)
        if not process_pid:
            raise RuntimeError(f"Android launcher did not create a process for {package}.")

        # Filter logcat by this launch's PID so a previous process's READY
        # marker can never be mistaken for the current cold/warm measurement.
        logcat = subprocess.Popen(
            ["adb", "logcat", "-v", "epoch", f"--pid={process_pid}"],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            bufsize=1,
        )
        reader = threading.Thread(target=pump_logcat, daemon=True)
        reader.start()

        while time.monotonic() - started < timeout_seconds:
            try:
                line = log_lines.get(timeout=0.5)
            except queue.Empty:
                if logcat.poll() is not None:
                    break
                continue
            if line is None:
                break
            lines.append(line)
            if "[StartupProfiler] stage " in line:
                payload = line.split("[StartupProfiler] stage ", 1)[1].strip()
                try:
                    record = json.loads(payload)
                    if isinstance(record, dict):
                        stage_records.append(record)
                except json.JSONDecodeError:
                    pass
            if "startup_frame_yield " in line:
                match = re.search(r"startup_frame_yield stage=([^ ]+) duration_ms=([0-9.]+)", line)
                if match:
                    frame_yields.append({
                        "stage": match.group(1),
                        "durationMs": round(float(match.group(2)), 1),
                    })
            if MARKER in line:
                payload = line.split(MARKER, 1)[1].strip()
                ready = json.loads(payload)
                break

        if ready is None:
            raise RuntimeError(
                f"{kind} Android run {run_number} did not reach READY in "
                f"{timeout_seconds}s.\n" + "\n".join(lines[-100:])
            )
        if get_process_pid(package) != process_pid:
            raise RuntimeError(f"Android process {process_pid} exited before READY could be validated.")
        memory = read_memory(package)
    finally:
        if logcat is not None and logcat.poll() is None:
            logcat.terminate()
            try:
                logcat.wait(timeout=5)
            except subprocess.TimeoutExpired:
                logcat.kill()
                logcat.wait(timeout=5)
        reader.join(timeout=5)
        if reader is not None:
            reader.join(timeout=5)
        if logcat is not None and logcat.stdout:
            logcat.stdout.close()

    wall_ms = (time.monotonic() - started) * 1000.0
    result = {
        "kind": kind,
        "run": run_number,
        "pid": process_pid,
        "wallClockMs": round(wall_ms, 1),
        "engineToReadyMs": round(float(ready.get("total_ms", 0.0)), 1),
        "completedStages": int(ready.get("completed_stages", 0)),
        "openStages": ready.get("open_stages", []),
        "stageTotalsMs": {
            str(record.get("stage", "")): round(float(record.get("duration_ms", 0.0)), 1)
            for record in stage_records
        },
        "slowestStages": sorted(
            [
                {"stage": str(record.get("stage", "")), "durationMs": round(float(record.get("duration_ms", 0.0)), 1)}
                for record in stage_records
            ],
            key=lambda item: item["durationMs"],
            reverse=True,
        )[:8],
        "frameYieldsMs": frame_yields,
        "memoryKb": memory,
    }
    if wall_ms + 1000.0 < float(ready.get("total_ms", 0.0)):
        raise RuntimeError(
            f"Android run {run_number} received a stale or invalid READY marker: "
            f"game={ready.get('total_ms')}ms wall={wall_ms:.1f}ms pid={process_pid}"
        )
    print("[AndroidStartupBenchmark] " + json.dumps(result, sort_keys=True), flush=True)
    adb("shell", "am", "force-stop", package, check=False)
    wait_for_process_exit(package)
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--package", required=True)
    parser.add_argument("--runs", type=int, default=3)
    parser.add_argument("--timeout-seconds", type=int, default=180)
    args = parser.parse_args()

    adb("wait-for-device", timeout=120)
    booted = adb("shell", "getprop", "sys.boot_completed", timeout=30).stdout.strip()
    if booted != "1":
        raise RuntimeError("Android emulator did not report boot_completed=1")

    results = []
    for run_number in range(1, args.runs + 1):
        results.append(launch_and_measure(args.package, "cold", run_number, args.timeout_seconds))

    adb("shell", "pm", "clear", args.package, timeout=60)
    launch_and_measure(args.package, "warmup", 0, args.timeout_seconds)
    for run_number in range(1, args.runs + 1):
        results.append(launch_and_measure(args.package, "warm", run_number, args.timeout_seconds))

    for kind in ("cold", "warm"):
        subset = [item for item in results if item["kind"] == kind]
        print("[AndroidStartupBenchmark] MEDIAN " + json.dumps({
            "kind": kind,
            "runs": len(subset),
            "wallClockMs": median([item["wallClockMs"] for item in subset]),
            "engineToReadyMs": median([item["engineToReadyMs"] for item in subset]),
            "medianTotalPssKb": median([item["memoryKb"].get("totalPssKb", 0) for item in subset]),
            "medianGraphicsPssKb": median([item["memoryKb"].get("graphicsPssKb", 0) for item in subset]),
        }, sort_keys=True), flush=True)


if __name__ == "__main__":
    main()
