#!/usr/bin/env python3
"""Guard startup ground resources against runtime texture generation."""
from pathlib import Path
import sys

PROJECT = Path(__file__).resolve().parents[1]
WORLD = PROJECT / "scripts" / "world" / "WorldPresentation.gd"
BIOME = PROJECT / "scripts" / "world" / "CoastalBiome.gd"


def main() -> int:
    world = WORLD.read_text(encoding="utf-8")
    biome = BIOME.read_text(encoding="utf-8")
    errors = []

    start = world.find("func _create_natural_ground_material")
    if start < 0:
        errors.append("WorldPresentation.gd is missing _create_natural_ground_material().")
    else:
        end = world.find("\\nfunc ", start + 1)
        block = world[start:end if end >= 0 else len(world)]
        if "NoiseTexture2D.new()" in block or "albedo_texture" in block:
            errors.append("WorldPresentation.gd:_create_natural_ground_material must remain untextured.")

    # The coastal biome now owns only perimeter terrain geometry and sky setup.
    # It must not recreate the deleted vegetation material or ground texture.
    for forbidden in (
        "func _create_grass_material(",
        "NoiseTexture2D.new()",
        "albedo_texture",
        "func _create_grass_base_plane(",
        "func _create_mountain_slope_trees(",
        "func _create_natural_slope_groundcover(",
    ):
        if forbidden in biome:
            errors.append(f"CoastalBiome.gd still contains removed ground/vegetation resource code: {forbidden}")

    if errors:
        for error in errors:
            print(f"[StartupResourceAudit] ERROR: {error}")
        return 1
    print("[StartupResourceAudit] PASS: city ground is untextured and coastal terrain contains no vegetation or runtime ground textures.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
