#!/usr/bin/env python3
"""Guard the startup path against regenerating full-screen ground textures."""
from pathlib import Path
import sys

PROJECT = Path(__file__).resolve().parents[1]
WORLD = PROJECT / "scripts" / "world" / "WorldPresentation.gd"
BIOME = PROJECT / "scripts" / "world" / "CoastalBiome.gd"


def main() -> int:
    world = WORLD.read_text(encoding="utf-8")
    biome = BIOME.read_text(encoding="utf-8")
    errors = []

    for path, source, function_name in (
        (WORLD, world, "_create_natural_ground_material"),
        (BIOME, biome, "_create_grass_material"),
    ):
        start = source.find("func " + function_name)
        if start < 0:
            errors.append(f"{path.name} is missing {function_name}().")
            continue
        end = source.find("\nfunc ", start + 1)
        block = source[start:end if end >= 0 else len(source)]
        if "NoiseTexture2D.new()" in block or "albedo_texture" in block:
            errors.append(f"{path.name}:{function_name} must remain a flat, untextured ground material.")

    if errors:
        for error in errors:
            print(f"[StartupResourceAudit] ERROR: {error}")
        return 1
    print("[StartupResourceAudit] PASS: city and perimeter ground do not generate runtime noise textures.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
