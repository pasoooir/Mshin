#!/usr/bin/env python3
"""Guard the export allow/deny list against runtime references."""
from pathlib import Path
import sys

PROJECT = Path(__file__).resolve().parents[1]
PRESETS = PROJECT / "export_presets.cfg"

EXCLUDED_FILES = (
    "assets/icons/Sheet1.png",
    "assets/icons/Sheet2.png",
    "assets/icons/Sheet3.png",
    "assets/texture/Background1new.png",
    "assets/texture/Background2new.png.png",
)
EXCLUDED_DIRECTORIES = ("tests/**", "tools/**", "assets/3d/Textures/**")
RUNTIME_SUFFIXES = {
    ".gd", ".tscn", ".tres", ".godot", ".gdshader", ".shader", ".html", ".json",
    ".gltf", ".import"
}


def runtime_files():
    for path in PROJECT.rglob("*"):
        if not path.is_file() or path.suffix.lower() not in RUNTIME_SUFFIXES:
            continue
        relative = path.relative_to(PROJECT).as_posix()
        if relative.startswith(("tests/", "tools/")) or relative == "export_presets.cfg":
            continue
        yield path


def main():
    errors = []
    preset_text = PRESETS.read_text(encoding="utf-8")
    filters = [
        line.split("=", 1)[1].strip().strip('"')
        for line in preset_text.splitlines()
        if line.startswith("exclude_filter=")
    ]
    if len(filters) != 2:
        errors.append(f"Expected Web and Android export filters, found {len(filters)}.")
    required = set(EXCLUDED_FILES) | set(EXCLUDED_DIRECTORIES)
    for index, value in enumerate(filters, start=1):
        patterns = {part.strip() for part in value.split(",") if part.strip()}
        missing = sorted(required - patterns)
        if missing:
            errors.append(f"Export preset {index} is missing exclusions: {missing}")

    for relative in EXCLUDED_FILES:
        if not (PROJECT / relative).is_file():
            errors.append(f"Excluded source asset is missing from the repository: {relative}")

    for path in runtime_files():
        source = path.read_text(encoding="utf-8", errors="ignore")
        relative = path.relative_to(PROJECT).as_posix()
        for excluded in EXCLUDED_FILES:
            if excluded in source:
                errors.append(f"Runtime file {relative} references excluded asset {excluded}")
        for directory in (
            "res://tests/",
            "res://tools/",
            "res://assets/3d/Textures/",
            "assets/3d/Textures/",
        ):
            if directory in source:
                errors.append(f"Runtime file {relative} references excluded runtime path {directory}")

    ignored_texture_dir = PROJECT / "assets/3d/Textures/.gdignore"
    if not ignored_texture_dir.is_file():
        errors.append("The excluded 3D source-texture directory must remain explicitly ignored by Godot.")

    # Current runtime GLTFs embed their small material maps as data URIs. If a
    # future model starts linking external files under the excluded source
    # texture folder, the path scan above must fail before an export is shipped.

    audit = PROJECT / "assets/icons/ICON_CATALOG_AUDIT.txt"
    audit_text = audit.read_text(encoding="utf-8", errors="ignore") if audit.is_file() else ""
    for sheet in ("Sheet1.png", "Sheet2.png", "Sheet3.png"):
        if sheet not in audit_text or "در مسیر runtime آیکون‌ها بارگذاری نمی‌شود" not in audit_text:
            errors.append(f"Icon audit does not confirm that {sheet} is not runtime-loaded.")

    if errors:
        for error in errors:
            print(f"[ExportResourceAudit] ERROR: {error}")
        return 1
    print("[ExportResourceAudit] PASS: audited unused images, ignored 3D source textures and CI-only tests/tools are excluded; runtime files contain no references to excluded paths.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
