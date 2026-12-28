#!/usr/bin/env python3
"""Guard startup ground resources against runtime texture generation."""
from pathlib import Path
import sys

PROJECT = Path(__file__).resolve().parents[1]
WORLD = PROJECT / "scripts" / "world" / "WorldPresentation.gd"
BIOME = PROJECT / "scripts" / "world" / "CoastalBiome.gd"
BOOTSTRAP = PROJECT / "scripts" / "GameBootstrap.gd"
ACCOUNT = PROJECT / "scripts" / "autoload" / "PlayerAccountManager.gd"
SHELL = PROJECT / "web" / "custom_game_shell.html"


def main() -> int:
    world = WORLD.read_text(encoding="utf-8")
    biome = BIOME.read_text(encoding="utf-8")
    bootstrap = BOOTSTRAP.read_text(encoding="utf-8")
    account = ACCOUNT.read_text(encoding="utf-8")
    shell = SHELL.read_text(encoding="utf-8")
    errors = []

    start = world.find("func _create_natural_ground_material")
    if start < 0:
        errors.append("WorldPresentation.gd is missing _create_natural_ground_material().")
    else:
        end = world.find("\nfunc ", start + 1)
        block = world[start:end if end >= 0 else len(world)]
        for required in ("shader_type spatial;", "uniform float snow_coverage", "uniform float wetness", "meadow_noise", "ALBEDO = grass"):
            if required not in block:
                errors.append(f"WorldPresentation.gd:_create_natural_ground_material is missing meadow shader contract: {required}")
        if "NoiseTexture2D.new()" in block or "ImageTexture.create_from_image" in block:
            errors.append("WorldPresentation.gd must keep meadow detail in the shader, without generated runtime textures.")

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

    # Startup must release the city after core geometry, not after decoration.
    ready_block_start = world.find("func _ready() -> void:")
    ready_block_end = world.find("func start_background_presentation()", ready_block_start)
    ready_block = world[ready_block_start:ready_block_end] if ready_block_start >= 0 and ready_block_end > ready_block_start else ""
    if not ready_block or "_mark_world_geometry_ready()" not in ready_block:
        errors.append("WorldPresentation must expose a core-world readiness boundary.")
    for optional_call in ("_build_coastal_highway()", "_build_highway_landmark_district()", "_build_sandy_beach()", "_build_cargo_ship_visual()", "_rebuild_dense_3d_turf()"):
        if optional_call in ready_block:
            errors.append(f"Optional presentation work must not block core world readiness: {optional_call}")
    if 'call_deferred("_build_optional_world_scenery")' in ready_block:
        errors.append("Optional scenery must wait until the authenticated city has been revealed.")
    if "func start_background_presentation()" not in world or "func _build_optional_world_scenery()" not in world:
        errors.append("WorldPresentation must expose a deferred optional-presentation entry point.")
    for optional_resource in ("CargoShipVisual.gd", "CoastalPier.gd", "MeadowLivestock.gd", "HighwayLandmarkDistrict.gd", "LockedLandFoliage.gd", "Dense3DTurf.gd"):
        if f'preload("res://scripts/world/{optional_resource}")' in world:
            errors.append(f"WorldPresentation must lazy-load optional resource: {optional_resource}")
    weather_manager = (PROJECT / "scripts" / "autoload" / "DayNightWeatherManager.gd").read_text(encoding="utf-8")
    if 'preload("res://scripts/world/CelestialVisuals.gd")' in weather_manager or 'preload("res://scripts/world/WeatherEffects.gd")' in weather_manager:
        errors.append("Celestial and weather-effect scripts must be loaded on demand, not during autoload startup.")
    if "await world_presentation.presentation_ready" in bootstrap or "await world_presentation.build_authored_nature_after_restore()" in bootstrap:
        errors.append("GameBootstrap must not wait for optional presentation before revealing Google sign-in.")
    if 'world_presentation.call_deferred("build_authored_nature_after_restore")' not in account or 'world_presentation.call_deferred("start_background_presentation")' not in account:
        errors.append("Authenticated profile restoration must schedule optional world work after city restore.")
    for metric in ("mshinMarkFirstRender", "mshinMarkPlayable", "pageToFirstRenderMs", "pageToCityVisibleMs", "pageToPlayableMs"):
        if metric not in shell:
            errors.append(f"Web startup shell is missing readiness metric: {metric}")

    if errors:
        for error in errors:
            print(f"[StartupResourceAudit] ERROR: {error}")
        return 1
    print("[StartupResourceAudit] PASS: lightweight ground resources and staged city-first startup contracts are preserved.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
