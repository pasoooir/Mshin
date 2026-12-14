#!/usr/bin/env python3
"""Append a CI-only x86_64 Android export preset for emulator profiling."""
from pathlib import Path
import re
import sys

project = Path(__file__).resolve().parents[1]
preset_path = project / "export_presets.cfg"
source = preset_path.read_text(encoding="utf-8")
if 'name="Android Emulator CI"' in source:
    print("[AndroidEmulatorPreset] already present")
    sys.exit(0)

match = re.search(r"(?ms)^\\[preset\\.1\\]\\n.*?(?=^\\[preset\\.2\\]|\\Z)", source)
if not match:
    raise SystemExit("[AndroidEmulatorPreset] Android Debug preset [preset.1] not found")

block = match.group(0)
block = block.replace("[preset.1]", "[preset.2]", 1)
block = block.replace("[preset.1.options]", "[preset.2.options]", 1)
block = block.replace('name="Android Debug"', 'name="Android Emulator CI"', 1)
block = block.replace(
    'export_path="build/android/PasooCityBuildIt.apk"',
    'export_path="build/android/PasooCityBuildIt-Emulator.apk"',
    1,
)
block = block.replace("architectures/arm64-v8a=true", "architectures/arm64-v8a=false")
block = block.replace("architectures/armeabi-v7a=true", "architectures/armeabi-v7a=false")
if "architectures/x86_64=" not in block:
    block = block.replace(
        "[preset.2.options]",
        "[preset.2.options]\narchitectures/x86=false\narchitectures/x86_64=true",
        1,
    )
if "architectures/x86_64=true" not in block:
    raise SystemExit("[AndroidEmulatorPreset] Failed to enable x86_64 architecture")

preset_path.write_text(source.rstrip() + "\n\n" + block.rstrip() + "\n", encoding="utf-8")
print("[AndroidEmulatorPreset] appended Android Emulator CI x86_64 preset")
