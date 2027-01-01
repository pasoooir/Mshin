from pathlib import Path
import base64
import json
import re
import sys
import struct
import zlib
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
errors = []

def _resource_paths_from_load_calls(source: str) -> list[str]:
    """Return only literal project paths used by Godot resource-loading calls."""
    pattern = r'\b(?:preload|load|load_threaded_request)\s*\(\s*["\']res://([^"\']+)["\']'
    return re.findall(pattern, source)


def _test_resource_path_scanner() -> None:
    # Regression: res:// strings used as API/test inputs are not dependencies.
    fixture = '''
    const VALID := preload("res://scripts/example.gd")
    var loaded = load("res://scenes/example.tscn")
    ResourceLoader.load("res://assets/models/example.glb")
    BuildingModelLoader.is_supported_model_path("res://assets/models/missing.glb")
    BuildingModelLoader.is_supported_model_path("res://assets/models/../outside.glb")
    '''
    expected = ["scripts/example.gd", "scenes/example.tscn", "assets/models/example.glb"]
    actual = _resource_paths_from_load_calls(fixture)
    if actual != expected:
        raise AssertionError(f"Resource-load scanner regression: expected {expected}, got {actual}")


_test_resource_path_scanner()


def _validate_embedded_gltf(path: Path) -> None:
    try:
        document = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        errors.append(f"Invalid GLTF JSON {path.relative_to(ROOT)}: {error}")
        return

    buffers = document.get("buffers", [])
    if len(buffers) != 1:
        errors.append(f"GLTF must use one self-contained buffer: {path.relative_to(ROOT)}")
        return
    uri = buffers[0].get("uri", "")
    if not uri.startswith("data:application/octet-stream;base64,"):
        errors.append(f"GLTF buffer must be embedded Base64: {path.relative_to(ROOT)}")
        return
    try:
        binary = base64.b64decode(uri.split(",", 1)[1], validate=True)
    except (ValueError, base64.binascii.Error) as error:
        errors.append(f"Invalid embedded GLTF buffer {path.relative_to(ROOT)}: {error}")
        return
    if len(binary) != int(buffers[0].get("byteLength", -1)):
        errors.append(f"GLTF buffer length mismatch: {path.relative_to(ROOT)}")

    for view in document.get("bufferViews", []):
        start = int(view.get("byteOffset", 0))
        length = int(view.get("byteLength", -1))
        if view.get("buffer") != 0 or start < 0 or length < 0 or start + length > len(binary):
            errors.append(f"Invalid GLTF bufferView: {path.relative_to(ROOT)}")
            break

    for accessor in document.get("accessors", []):
        view_index = int(accessor.get("bufferView", -1))
        if view_index < 0 or view_index >= len(document.get("bufferViews", [])):
            errors.append(f"Invalid GLTF accessor bufferView: {path.relative_to(ROOT)}")
            break

    textures = document.get("textures", [])
    images = document.get("images", [])
    for image in images:
        image_uri = image.get("uri", "")
        if not image_uri.startswith("data:image/png;base64,"):
            errors.append(f"GLTF image must be embedded PNG: {path.relative_to(ROOT)}")
            continue
        try:
            png = base64.b64decode(image_uri.split(",", 1)[1], validate=True)
        except (ValueError, base64.binascii.Error) as error:
            errors.append(f"Invalid embedded PNG {path.relative_to(ROOT)}: {error}")
            continue
        if not png.startswith(b"\x89PNG\r\n\x1a\n"):
            errors.append(f"Invalid PNG signature in {path.relative_to(ROOT)}")
            continue
        offset = 8
        saw_iend = False
        while offset + 12 <= len(png):
            chunk_length = struct.unpack(">I", png[offset:offset + 4])[0]
            chunk_type = png[offset + 4:offset + 8]
            chunk_end = offset + 12 + chunk_length
            if chunk_end > len(png):
                errors.append(f"Truncated PNG chunk in {path.relative_to(ROOT)}")
                break
            chunk_data = png[offset + 8:offset + 8 + chunk_length]
            expected_crc = struct.unpack(">I", png[offset + 8 + chunk_length:chunk_end])[0]
            if zlib.crc32(chunk_type + chunk_data) & 0xFFFFFFFF != expected_crc:
                errors.append(f"PNG CRC mismatch in {path.relative_to(ROOT)}")
                break
            offset = chunk_end
            if chunk_type == b"IEND":
                saw_iend = True
                break
        if not saw_iend:
            errors.append(f"PNG IEND chunk missing in {path.relative_to(ROOT)}")

    for material in document.get("materials", []):
        pbr = material.get("pbrMetallicRoughness", {})
        for texture_info in [pbr.get("baseColorTexture"), pbr.get("metallicRoughnessTexture"), material.get("normalTexture")]:
            if texture_info is None or int(texture_info.get("index", -1)) not in range(len(textures)):
                errors.append(f"GLTF material is missing a valid PBR texture reference: {path.relative_to(ROOT)}")
                break
    for texture in textures:
        source = int(texture.get("source", -1))
        if source not in range(len(images)):
            errors.append(f"GLTF texture source is invalid: {path.relative_to(ROOT)}")

    for mesh in document.get("meshes", []):
        for primitive in mesh.get("primitives", []):
            attributes = primitive.get("attributes", {})
            required = ["POSITION", "NORMAL", "TEXCOORD_0"]
            if any(key not in attributes for key in required):
                errors.append(f"GLTF primitive is missing position/normal/UV data: {path.relative_to(ROOT)}")
                continue
            for key in required:
                index = int(attributes[key])
                if index < 0 or index >= len(document.get("accessors", [])):
                    errors.append(f"GLTF primitive accessor is invalid ({key}): {path.relative_to(ROOT)}")
                    break
            if int(primitive.get("material", -1)) not in range(len(document.get("materials", []))):
                errors.append(f"GLTF primitive material is invalid: {path.relative_to(ROOT)}")

    # Keep the recorded physical dimensions tied to the actual position accessor bounds.
    position_accessors = []
    for mesh in document.get("meshes", []):
        for primitive in mesh.get("primitives", []):
            position_index = primitive.get("attributes", {}).get("POSITION")
            if position_index is not None and int(position_index) in range(len(document.get("accessors", []))):
                position_accessors.append(document["accessors"][int(position_index)])
    extras = document.get("asset", {}).get("extras", {})
    recorded = extras.get("dimensions_m", {})
    if position_accessors:
        measured_min = [min(float(item["min"][axis]) for item in position_accessors) for axis in range(3)]
        measured_max = [max(float(item["max"][axis]) for item in position_accessors) for axis in range(3)]
        measured = {
            "width": measured_max[0] - measured_min[0],
            "height": measured_max[1] - measured_min[1],
            "depth": measured_max[2] - measured_min[2],
        }
        for dimension, value in measured.items():
            if dimension not in recorded or abs(float(recorded[dimension]) - value) > 0.01:
                errors.append(f"GLTF measured {dimension} does not match asset metadata: {path.relative_to(ROOT)}")
    if extras.get("license") != "CC0-1.0":
        errors.append(f"GLTF asset license metadata is missing or incorrect: {path.relative_to(ROOT)}")


for gltf_path in (ROOT / "assets/models").rglob("*.gltf"):
    _validate_embedded_gltf(gltf_path)

surface_library_path = ROOT / "scripts/buildings/BuildingSurfaceLibrary.gd"
if not surface_library_path.is_file():
    errors.append("Building surface PBR library is missing")
else:
    surface_library_source = surface_library_path.read_text(encoding="utf-8")
    for contract in [
        "static func surface_for_color(color: Color, hint: String = \"\") -> String:",
        "static func get_maps(surface: String) -> Dictionary:",
        '"albedo": ImageTexture.create_from_image(base)',
        '"normal": ImageTexture.create_from_image(normal)',
        '"roughness": ImageTexture.create_from_image(roughness)',
        '"metallic": ImageTexture.create_from_image(metallic)',
        '"brick"',
        '"glass"',
        '"wood"',
        '"metal"',
        '"roof"',
        '"concrete"',
    ]:
        if contract not in surface_library_source:
            errors.append(f"Building PBR surface contract is missing: {contract}")
building_source_for_surfaces = (ROOT / "scripts/buildings/Building.gd").read_text(encoding="utf-8")
for contract in [
    "const BuildingSurfaceLibrary = preload(\"res://scripts/buildings/BuildingSurfaceLibrary.gd\")",
    "func _make_surface_material(color: Color, surface_hint: String = \"\") -> StandardMaterial3D:",
    'material.albedo_texture = maps["albedo"]',
    'material.normal_texture = maps["normal"]',
    'material.roughness_texture = maps["roughness"]',
    'material.metallic_texture = maps["metallic"]',
    '_add_box(glass_size, pos + glass_offset, glass_col, "glass")',
]:
    if contract not in building_source_for_surfaces:
        errors.append(f"Building procedural PBR integration is missing: {contract}")

asset_model_script_path = ROOT / "scripts/buildings/BuildingAssetModel.gd"
if not asset_model_script_path.is_file():
    errors.append("Dedicated commercial building model script is missing")
else:
    asset_model_script = asset_model_script_path.read_text(encoding="utf-8")
    for contract in [
        "class_name BuildingAssetModel",
        "const SurfaceLibrary = preload(\"res://scripts/buildings/BuildingSurfaceLibrary.gd\")",
        "func _build_traditional_restaurant() -> void:",
        "func _build_fast_food() -> void:",
        "func _build_hardware_store() -> void:",
        "func _build_farmers_market() -> void:",
        "func _build_furniture_store() -> void:",
        "func _build_la_glass_tower() -> void:",
        "func _build_la_dome_tower() -> void:",
        "func _build_la_modern_apartment() -> void:",
        "func _build_la_roof_garden_villa() -> void:",
        "func _build_la_office_tower() -> void:",
        "func _build_la_commercial_arcade() -> void:",
        'material.normal_texture = maps["normal"]',
        'material.roughness_texture = maps["roughness"]',
        'material.metallic_texture = maps["metallic"]',
    ]:
        if contract not in asset_model_script:
            errors.append(f"Dedicated commercial model contract is missing: {contract}")

model_loader_source = (ROOT / "scripts/buildings/BuildingModelLoader.gd").read_text(encoding="utf-8")
if 'or extension == "tscn"' not in model_loader_source:
    errors.append("Local authored building scenes must be accepted by BuildingModelLoader")

commercial_asset_ids = ["restaurant_traditional", "fast_food", "hardware_store", "farmers_market", "furniture_store", "la_office_tower", "la_commercial_arcade"]
build_manager_for_assets = (ROOT / "scripts/autoload/BuildManager.gd").read_text(encoding="utf-8")
for asset_id in commercial_asset_ids:
    scene_path = ROOT / "assets/models/commercial" / f"{asset_id}.tscn"
    if not scene_path.is_file():
        errors.append(f"Dedicated commercial model scene is missing: {scene_path.relative_to(ROOT)}")
        continue
    scene_source = scene_path.read_text(encoding="utf-8")
    if f'asset_type = "{asset_id}"' not in scene_source:
        errors.append(f"Dedicated commercial scene has the wrong asset type: {asset_id}")
    if f'"{asset_id}": "res://assets/models/commercial/{asset_id}.tscn"' not in build_manager_for_assets:
        errors.append(f"Exact building model registry entry is missing: {asset_id}")

residential_showcase_ids = ["la_glass_tower", "la_dome_tower", "la_modern_apartment", "la_roof_garden_villa"]
for asset_id in residential_showcase_ids:
    scene_path = ROOT / "assets/models/residential" / f"{asset_id}.tscn"
    if not scene_path.is_file():
        errors.append(f"Dedicated residential showcase scene is missing: {scene_path.relative_to(ROOT)}")
        continue
    scene_source = scene_path.read_text(encoding="utf-8")
    if f'asset_type = "{asset_id}"' not in scene_source:
        errors.append(f"Dedicated residential scene has the wrong asset type: {asset_id}")
    if f'"{asset_id}": "res://assets/models/residential/{asset_id}.tscn"' not in build_manager_for_assets:
        errors.append(f"Exact residential model registry entry is missing: {asset_id}")

for path in ROOT.rglob("*.gd"):
    source = path.read_text(encoding="utf-8")
    if source.rstrip().endswith(("extends Node3D", "extends Node", "mat = mate")):
        errors.append(f"Likely truncated script: {path.relative_to(ROOT)}")
    # Only validate paths passed to actual Godot resource-loading calls.
    # Arbitrary res:// strings are also used as test inputs (including deliberately
    # missing/traversal paths) and must not be mistaken for project dependencies.
    for resource in _resource_paths_from_load_calls(source):
        if resource.endswith("/"):
            continue
        if not (ROOT / resource).is_file():
            errors.append(f"Missing script resource {resource} in {path.relative_to(ROOT)}")

for path in ROOT.rglob("*.tscn"):
    source = path.read_text(encoding="utf-8")
    for resource in re.findall(r'path="res://([^"]+)"', source):
        if not (ROOT / resource).is_file():
            errors.append(f"Missing scene resource {resource} in {path.relative_to(ROOT)}")

project = (ROOT / "project.godot").read_text(encoding="utf-8")
if not re.search(r"(?m)^textures/vram_compression/import_etc2_astc=true\s*$", project):
    errors.append("Android export requires ETC2/ASTC texture import to be enabled in project.godot")
for script in re.findall(r'="[*]res://([^"]+)"', project):
    if not (ROOT / script).is_file():
        errors.append(f"Missing autoload {script}")

build_manager = (ROOT / "scripts/autoload/BuildManager.gd").read_text(encoding="utf-8")
hud = (ROOT / "scripts/ui/HUD.gd").read_text(encoding="utf-8")
currency_panels = (ROOT / "scripts/ui/CurrencyPanels.gd").read_text(encoding="utf-8")
world_presentation_source = (ROOT / "scripts/world/WorldPresentation.gd").read_text(encoding="utf-8")
highway_system_contract = (ROOT / "scripts/world/roads/HighwaySystem.gd").read_text(encoding="utf-8")
if "const HIGHWAY_LENGTH := 900.0" not in highway_system_contract or "const HIGHWAY_CENTER_X := -85.0" not in highway_system_contract:
    errors.append("Regional highway must retain its X=-85 corridor and extend through both mountain tunnels")
highway_traffic_contract = (ROOT / "scripts/autoload/HighwayTrafficManager.gd").read_text(encoding="utf-8")
tunnel_portal_contract = (ROOT / "scripts/world/roads/HighwayTunnelPortals.gd").read_text(encoding="utf-8")
if "const HIGHWAY_LENGTH: float = 900.0" not in highway_traffic_contract or "const HIGHWAY_END_Z := 450.0" not in tunnel_portal_contract or "const PORTAL_OFFSET_Z := 320.0" not in tunnel_portal_contract:
    errors.append("Highway traffic and both tunnel bores must share the 900 m outer-edge route geometry")
world_presentation_source = (ROOT / "scripts/world/WorldPresentation.gd").read_text(encoding="utf-8")
foliage_source = (ROOT / "scripts/world/LockedLandFoliage.gd").read_text(encoding="utf-8")
foliage_shader = (ROOT / "shaders/foliage_wind.gdshader").read_text(encoding="utf-8")
for foliage_contract in [
    "const WORLD_SEED := 731_947",
    "const CLUSTER_SPACING := 23.0",
    "const BEACH_CLEARANCE := 8.0",
    "const HIGHWAY_CLEARANCE := 20.0",
    "absf(position.x - HIGHWAY_CENTER_X) <= HIGHWAY_CLEARANCE",
    "BuildManager.building_at_cell(cell) != null",
    "func _is_valid_locked_position(",
    "LandExpansionManager.is_cell_unlocked(cell)",
    "LandExpansionManager.is_tile_owned(tile)",
    "LandExpansionManager.HIGHWAY_RESERVED_CELL_MIN_X and cell.x <= LandExpansionManager.HIGHWAY_RESERVED_CELL_MAX_X",
    "LandExpansionManager.is_cell_inside_coastal_build_boundary(cell)",
    'position.x >= float(_world.call("_coastline", position.z)) - BEACH_CLEARANCE',
    "_blocked_road_cells.has(cell)",
    "func _edge_acceptance(",
    "func _place_locked_foliage()",
    "MultiMeshInstance3D",
    '"conifer"',
    '"broadleaf"',
    '"shrub"',
    '"grass"',
    "func _make_grass_mesh(",
    "func _is_valid_locked_footprint(position: Vector3, species: String)",
    "var spread := 1.12 * (1.0 - float(level) * 0.12)",
    "if not _is_valid_locked_footprint(point, species)",
    "footprint_radius := 4.6",
        "4.8 if species == \"conifer\"",
    "else 3.6))",
    "for blade_index in range(13)",
    "var height: float = [1.30, 1.48, 1.62, 1.38, 1.55, 1.22, 1.72, 1.42, 1.32, 1.58, 1.40, 1.66, 1.50]",
    "var width := 0.38",
    "_rng.randf_range(2.85, 3.15)",
    "_rng.randf_range(1.80, 2.05)",
    "_rng.randf_range(2.95, 3.25)",
    "_rng.randf_range(3.80, 4.20)",
    "_rng.randf_range(2.85, 3.15)",
    "_rng.randf_range(3.60, 4.00)",
    "_rng.randf_range(3.00, 3.40)",
    "_rng.randf_range(3.10, 3.50)",
    "_rng.randf_range(2.85, 3.15)",
    "_rng.randf_range(1.80, 2.05)",
    "if _is_valid_locked_footprint(grass_point, \"grass\")",
    'species_positions["grass"].append(grass_point)',
    'batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low or species == "grass"',
]:
    if foliage_contract not in foliage_source:
        errors.append(f"Locked-land foliage contract is missing: {foliage_contract}")
for wind_contract in ["INSTANCE_CUSTOM.x", "INSTANCE_CUSTOM.z", "wind_amplitude", "wind_frequency", "gust_strength", "TIME", "VERTEX.y * crown_height_inverse"]:
    if wind_contract not in foliage_shader:
        errors.append(f"Foliage wind shader contract is missing: {wind_contract}")
if 'load("res://scripts/world/LockedLandFoliage.gd")' not in world_presentation_source or 'foliage.call("build", self)' not in world_presentation_source:
    errors.append("Locked-land foliage is not lazy-loaded and integrated into WorldPresentation")
building_source_for_vegetation = (ROOT / "scripts/buildings/Building.gd").read_text(encoding="utf-8")
for removed_building_vegetation_contract in [
    "ParkUnderstoryShrubs",
    "ParkUnderstoryWildGrass",
    "ParkSpecimenCanopy",
    "func _build_park_wild_grass_mesh(",
    "func _park_vegetation_variation(",
    "vegetation_instance_count",
]:
    if removed_building_vegetation_contract in building_source_for_vegetation:
        errors.append(f"Building.gd still contains a rendered vegetation generator: {removed_building_vegetation_contract}")
for contract in [
    "func _create_coastal_water_mesh(",
    "var near_x0 := coast_x0 + shore_offset",
    "var far_x0 := coast_x0 + far_edge if far_edge <= 100.0 else far_edge",
    "var beach_fade := smoothstep(0.0, 30.0, _coastline(z) - x)",
]:
    if contract not in world_presentation_source:
        errors.append(f"Coastal continuity contract is missing: {contract}")
biome_source = (ROOT / "scripts/world/CoastalBiome.gd").read_text(encoding="utf-8")
# The coastal biome intentionally contains terrain and perimeter rock only.
for biome_contract in [
    "func _create_mountain_backdrop() -> void:",
    "func _build_ridge_mesh(",
    'Color("#2F4A38")',
    'Color("#7A8A85")',
    "func _configure_environment() -> void:",
    "environment.background_mode = Environment.BG_SKY",
    "environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY",
    "environment.ambient_light_sky_contribution = 1.0",
    '(environment.sky.sky_material as ProceduralSkyMaterial).sky_horizon_color.darkened(0.10)',
    "environment.adjustment_enabled = true",
]:
    if biome_contract not in biome_source:
        errors.append(f"Coastal terrain/sky contract is missing: {biome_contract}")
for removed_vegetation_contract in [
    "func _create_grass_base_plane(",
    "func _create_mountain_slope_trees(",
    "func _create_natural_slope_groundcover(",
    "func _build_wild_grass_tuft_mesh(",
    "MountainSlopeTreeTrunks",
    "MountainSlopeTreeCrowns",
    "MountainSlopeWildShrubBatch",
    "MountainSlopeWildGrassBatch",
    "CoconutPalmTrunkBatch",
    "CoconutPalmCrownBatch",
    "EmeraldGrassBasePlane",
    "PlaneMesh.new()",
]:
    if removed_vegetation_contract in biome_source:
        errors.append(f"Removed vegetation generator/render node remains in CoastalBiome: {removed_vegetation_contract}")
if 'const CoastalBiomeScript = preload("res://scripts/world/CoastalBiome.gd")' not in world_presentation_source or "coastal_biome.build(self)" not in world_presentation_source:
    errors.append("Procedural coastal biome is not integrated into WorldPresentation")
if "environment.background_mode = Environment.BG_COLOR" in biome_source:
    errors.append("Coastal biome must not replace the dynamic sky with a flat-color background")
for unsupported_flag in ["environment.glow_enabled = true", "environment.ssao_enabled = true", "environment.ssil_enabled = true"]:
    if unsupported_flag in biome_source:
        errors.append(f"Compatibility renderer must not enable unsupported environment feature: {unsupported_flag}")
camera_controller_source = (ROOT / "scripts/systems/CameraController.gd").read_text(encoding="utf-8")
for contract in [
    "camera.far = 4000.0",
    "var _multi_touch_gesture_active: bool = false",
    "if _multi_touch_gesture_active:",
    "pan_velocity = Vector2.ZERO",
]:
    if contract not in camera_controller_source:
        errors.append(f"Multi-touch release safety contract is missing: {contract}")
city_input_source = (ROOT / "scripts/systems/CityInput.gd").read_text(encoding="utf-8")
for contract in [
    "func take_over_camera_drag(pointer_id: int, screen_position: Vector2) -> bool:",
    "func is_camera_pan_blocked() -> bool:",
    "if multi_touch_gesture:",
    "Do not restart a building long-press when the gesture falls back to one finger.",
]:
    if contract not in city_input_source:
        errors.append(f"City touch/camera ownership contract is missing: {contract}")
for contract in [
    "func _screen_to_ground(screen_position: Vector2) -> Variant:",
    "func _keep_ground_point_under_screen(",
    "func _city_input_allows_camera_drag(",
    "var scale_factor := pow(current_distance / previous_distance, exponent)",
]:
    if contract not in camera_controller_source:
        errors.append(f"Camera ground-anchor/ownership contract is missing: {contract}")
service_manager_source = (ROOT / "scripts/autoload/ServiceManager.gd").read_text(encoding="utf-8")
traffic_manager_source = (ROOT / "scripts/autoload/TrafficManager.gd").read_text(encoding="utf-8")
traffic_vehicle_source = (ROOT / "scripts/systems/TrafficVehicle.gd").read_text(encoding="utf-8")
road_system_source = (ROOT / "scripts/systems/RoadSystem.gd").read_text(encoding="utf-8")
happiness_manager_source = (ROOT / "scripts/autoload/HappinessManager.gd").read_text(encoding="utf-8")
city_rules_source = (ROOT / "scripts/autoload/CityRules.gd").read_text(encoding="utf-8")
gameplay_smoke_source = (ROOT / "tests/GameplaySmoke.gd").read_text(encoding="utf-8")
notification_preferences_smoke_source = (ROOT / "tests/notification_preferences_smoke.gd").read_text(encoding="utf-8")
haptics_manager_source = (ROOT / "scripts/autoload/HapticsManager.gd").read_text(encoding="utf-8")
production_component_source = (ROOT / "scripts/production/ProductionComponent.gd").read_text(encoding="utf-8")
trade_manager_source = (ROOT / "scripts/autoload/TradeManager.gd").read_text(encoding="utf-8")
world_presentation_source = (ROOT / "scripts/world/WorldPresentation.gd").read_text(encoding="utf-8")
cargo_ship_visual_source = (ROOT / "scripts/world/CargoShipVisual.gd").read_text(encoding="utf-8")
citizen_feedback_source = (ROOT / "scripts/ui/CitizenFeedbackBubbles.gd").read_text(encoding="utf-8")
epic_project_manager_source = (ROOT / "scripts/autoload/EpicProjectManager.gd").read_text(encoding="utf-8")
achievement_manager_source = (ROOT / "scripts/autoload/AchievementManager.gd").read_text(encoding="utf-8")
region_manager_source = (ROOT / "scripts/autoload/RegionManager.gd").read_text(encoding="utf-8")
save_manager_source = (ROOT / "scripts/autoload/SaveManager.gd").read_text(encoding="utf-8")
for contract in [
    "Sign-out must be blocked while the local save system is not ready.",
    "Sign-out must keep the session active when its final cloud save fails.",
]:
    if contract not in notification_preferences_smoke_source:
        errors.append(f"Notification sign-out regression test is missing: {contract}")


for contract in [
    "func pulse_for(event_name: String) -> bool:",
    "JavaScriptBridge.eval",
    "navigator.vibrate",
    "PLACE_DURATION_MS := 18",
    "COLLECT_DURATION_MS := 26",
    "duration_ms <= 0",
]:
    if contract not in haptics_manager_source:
        errors.append(f"Mobile Web haptics contract is missing: {contract}")
if 'HapticsManager="*res://scripts/autoload/HapticsManager.gd"' not in project:
    errors.append("HapticsManager is not registered as an autoload")
if 'HapticsManager.pulse_for("place")' not in city_input_source:
    errors.append("Successful building placement must trigger optional haptic feedback")
if 'HapticsManager.pulse_for("collect")' not in production_component_source:
    errors.append("Successful product collection must trigger optional haptic feedback")
for contract in [
    "func _test_mobile_haptics_contract()",
    "must use the short 18 ms haptic pulse",
    "must use the 26 ms haptic pulse",
    "zero-duration haptic request must be rejected safely",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Mobile haptics regression test is missing: {contract}")
for contract in [
    "func is_depot_operational() -> bool:",
    "func is_global_trade_operational() -> bool:",
    "func list_for_sale(item_id: String, amount: int = 1) -> bool:",
    "func collect_sale(slot_index: int) -> bool:",
    "func buy_global_offer(offer_index: int) -> bool:",
    "var market_refresh_unix: int = 0",
    "var ship_return_unix: int = 0",
    '"finish_unix": int(Time.get_unix_time_from_system()) + int(SELL_LISTING_SECONDS)',
    "market_refresh_unix = now + int(MARKET_REFRESH_SECONDS)",
    "ship_return_unix = int(Time.get_unix_time_from_system()) + int(SHIP_RETURN_SECONDS)",
    "func to_save_dict() -> Dictionary:",
    "func from_save_dict(data: Dictionary) -> void:",
    '"ready": false',
    '"sold": false',
]:
    if contract not in trade_manager_source:
        errors.append(f"Trade system core contract is missing: {contract}")
if '"trade_depot":' not in build_manager or '"global_trade_hq":' not in build_manager:
    errors.append("Trade Depot and Global Trade HQ building definitions are required")
for contract in [
    "func get_population_build_lock_reason(type_id: String) -> String:",
    '"population_required":8000',
    '"population_required":10000',
]:
    if contract not in build_manager:
        errors.append(f"Trade building population gate is missing: {contract}")
if 'HapticsManager="*res://scripts/autoload/HapticsManager.gd"' not in project:
    errors.append("HapticsManager autoload is missing")
if 'TradeManager="*res://scripts/autoload/TradeManager.gd"' not in project:
    errors.append("TradeManager autoload is missing")
for contract in [
    "func open_trade_panel(tab: String = \"depot\") -> void:",
    "func _build_trade_depot_content(parent: VBoxContainer) -> void:",
    "func _build_global_trade_content(parent: VBoxContainer) -> void:",
    "live player-to-player trading is not connected",
]:
    if contract not in hud:
        errors.append(f"Trade HUD contract is missing: {contract}")
if 'open_trade_panel(trade_role)' not in city_input_source:
    errors.append("Trade buildings must open their matching trade panel")
if "TradeManager.to_save_dict()" not in save_manager_source or 'TradeManager.from_save_dict(parsed.get("trade", {}))' not in save_manager_source:
    errors.append("Trade Depot and Global Trade state must be persisted and restored")
for contract in [
    "func is_cargo_ship_operational() -> bool:",
    "func deliver_ship_crate(crate_index: int) -> bool:",
    "func _generate_ship_manifest() -> void:",
    "SHIP_CRATE_COUNT := 3",
    "SHIP_RETURN_SECONDS := 180.0",
    "EconomyManager.add_keys(1)",
    '"ship_crates": ship_crates.duplicate(true)',
    '"ship_departed": ship_departed',
]:
    if contract not in trade_manager_source:
        errors.append(f"Cargo Ship delivery contract is missing: {contract}")
if '"cargo_port": {"name":"Cargo Port"' not in build_manager or '"population_required":20000' not in build_manager:
    errors.append("Cargo Port must be a placeable 20,000-population trade building")
if 'POPULATION_UNLOCK_CARGO_SHIP: "cargo_ship"' not in city_rules_source:
    errors.append("Cargo Ship 20,000 population milestone is missing")
if 'load("res://scripts/world/CargoShipVisual.gd")' not in world_presentation_source or 'ship.name = "CargoShipVisual"' not in world_presentation_source:
    errors.append("WorldPresentation must lazy-load and include the visible cargo ship")
if 'EpicProjectManager="*res://scripts/autoload/EpicProjectManager.gd"' not in project:
    errors.append("EpicProjectManager must be registered as an autoload")
for contract in [
    "PROJECT_UNLOCK_LEVEL := 24",
    "PROJECT_DURATION_SECONDS := 86400",
    "TOKEN_PART_INTERVAL_SECONDS := 86400",
    "EPIC_POPULATION_MULTIPLIER := 1.31",
    "TIER_THRESHOLDS :=",
    "func start_project(building_id: String) -> bool:",
    "func contribute_to_task(task_id: String) -> bool:",
    "func claim_project() -> bool:",
    "func collect_token_part(building_id: String) -> bool:",
    "func to_save_dict() -> Dictionary:",
    "func from_save_dict(data: Dictionary) -> void:",
]:
    if contract not in epic_project_manager_source:
        errors.append(f"Epic Project manager contract is missing: {contract}")
if '"epic_projects_department": {"name":"Department of Epic Projects"' not in build_manager:
    errors.append("Department of Epic Projects building definition is missing")
if '16: {"buildings": ["epic_projects_department"]}' not in city_rules_source:
    errors.append("Department of Epic Projects must unlock at Level 16")
if '24: {"other": ["epic_projects"]}' not in city_rules_source:
    errors.append("Epic Projects must unlock at Level 24")
if "func set_epic_tier(tier: int) -> void:" not in (ROOT / "scripts/buildings/Building.gd").read_text(encoding="utf-8"):
    errors.append("Building must persist and render its Epic tier")
if "EpicProjectManager.EPIC_POPULATION_MULTIPLIER" not in happiness_manager_source:
    errors.append("Epic Buildings must increase residential capacity by the Epic multiplier")
if 'AchievementManager="*res://scripts/autoload/AchievementManager.gd"' not in project:
    errors.append("AchievementManager must be registered as an autoload")
for contract in [
    "signal achievement_unlocked(id: String, title: String, simoleons_reward: int, xp_reward: int)",
    "func _collect_metrics() -> Dictionary:",
    "func _check_achievements() -> void:",
    "func get_entries() -> Array[Dictionary]:",
    "func to_save_dict() -> Dictionary:",
    "func from_save_dict(data: Dictionary) -> void:",
    '"id":"cargo_captain"',
    '"id":"epic_master"',
]:
    if contract not in achievement_manager_source:
        errors.append(f"Achievement manager contract is missing: {contract}")
if "AchievementManager.to_save_dict()" not in save_manager_source or 'AchievementManager.from_save_dict(parsed.get("achievements", {}))' not in save_manager_source:
    errors.append("Achievement progress must be saved and restored")
for contract in [
    "AchievementManager.achievement_unlocked.connect(_on_achievement_unlocked)",
    "AchievementManager.state_changed.connect(_on_achievement_state_changed)",
    "func open_achievements_panel() -> void:",
    "func _on_achievements_pressed() -> void:",
    "AchievementManager.get_entries()",
]:
    if contract not in hud:
        errors.append(f"Achievement HUD contract is missing: {contract}")
for contract in [
    "var completed_sales: int = 0",
    "var market_purchases: int = 0",
    "completed_sales += 1",
    "market_purchases += 1",
]:
    if contract not in trade_manager_source:
        errors.append(f"Trade achievement counter contract is missing: {contract}")
for contract in [
    "func _test_achievements() -> void:",
    "Achievement should unlock from its real city metric",
    "Achievement unlocks must survive save/load",
    "A collected sale must increment the persistent trade achievement counter",
    "A completed Global Trade purchase must increment its achievement counter",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Achievement regression test is missing: {contract}")

if 'RegionManager="*res://scripts/autoload/RegionManager.gd"' not in project:
    errors.append("RegionManager must be registered as an autoload")
for contract in [
    '"id":"sunny_isles", "name":"Sunny Isles", "unlock_level":CityRules.REGION_SUNNY_ISLES_UNLOCK_LEVEL',
    '"id":"frosty_fjords", "name":"Frosty Fjords", "unlock_level":CityRules.REGION_FROSTY_FJORDS_UNLOCK_LEVEL',
    '"id":"cactus_canyon", "name":"Cactus Canyon", "unlock_level":CityRules.REGION_CACTUS_CANYON_UNLOCK_LEVEL',
    '"id":"green_valley", "name":"Green Valley", "unlock_level":CityRules.REGION_GREEN_VALLEY_UNLOCK_LEVEL',
    '"id":"limestone_cliffs", "name":"Limestone Cliffs", "unlock_level":CityRules.REGION_LIMESTONE_CLIFFS_UNLOCK_LEVEL',
    "func switch_region(region_id: String, persist_after_switch: bool = true) -> bool:",
    "func to_save_dict() -> Dictionary:",
    "func from_save_dict(data: Dictionary) -> void:",
]:
    if contract not in region_manager_source:
        errors.append(f"Region manager contract is missing: {contract}")
for contract in [
    "func capture_region_snapshot() -> Dictionary:",
    "func load_region_snapshot(snapshot: Dictionary) -> bool:",
    '"regions": RegionManager.to_save_dict()',
    "RegionManager.store_active_region_snapshot(capture_region_snapshot())",
    "RegionManager.from_save_dict(parsed.get(\"regions\", {}))",
]:
    if contract not in save_manager_source:
        errors.append(f"Region save/load contract is missing: {contract}")
for contract in [
    "func open_regions_panel() -> void:",
    "RegionManager.switch_region(region_id)",
    "RegionManager.region_changed.connect(_on_region_changed)",
]:
    if contract not in hud:
        errors.append(f"Region selector HUD contract is missing: {contract}")
for contract in [
    "func _apply_region_climate(sky_material: ProceduralSkyMaterial, environment: Environment) -> void:",
    "func refresh_region_appearance() -> void:",
    "RegionManager.region_changed.connect(_on_region_changed)",
]:
    if contract not in world_presentation_source:
        errors.append(f"Region climate rendering contract is missing: {contract}")
for contract in [
    "func _test_region_city_snapshots() -> void:",
    "must open as an independent region",
    "must restore its independent road layout",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Region snapshot regression test is missing: {contract}")

regional_catalog = [
    ("sunny_isles", "island_cottage", "coconut_grove", "coconut", 25),
    ("frosty_fjords", "fjord_chalet", "snowberry_farm", "snowberry", 30),
    ("cactus_canyon", "desert_hacienda", "cactus_farm", "cactus_fruit", 35),
    ("green_valley", "valley_eco_home", "herb_garden", "herbs", 40),
    ("limestone_cliffs", "cliffside_villa", "olive_grove", "olives", 45),
]
production_manager_source = (ROOT / "scripts/autoload/ProductionManager.gd").read_text(encoding="utf-8")
level_progression_source = (ROOT / "scripts/autoload/LevelProgression.gd").read_text(encoding="utf-8")
icons_source = (ROOT / "scripts/ui/Icons.gd").read_text(encoding="utf-8")
for region_id, home_id, factory_id, material_id, level in regional_catalog:
    if f'"{home_id}": {{"name"' not in build_manager or f'"{factory_id}": {{"name"' not in build_manager:
        errors.append(f"Regional home/resource factory definitions are missing for {region_id}")
    if f'"{material_id}": {{"name"' not in production_manager_source:
        errors.append(f"Regional material definition is missing: {material_id}")
    if f'"{factory_id}":["{material_id}"]' not in production_manager_source:
        errors.append(f"Regional factory must produce its matching material: {factory_id}")
    material_level_match = re.search(r'"' + re.escape(material_id) + r'": \{"name"[^\n]*"level":' + str(level) + r'[,}]', production_manager_source)
    if material_level_match is None:
        errors.append(f"Regional material unlock level is missing from the production catalog: {material_id}")
    if f'"{home_id}"' not in icons_source or f'"{factory_id}"' not in icons_source or f'"{material_id}"' not in icons_source:
        errors.append(f"Regional building/material icon identity is missing: {region_id}")
for contract in [
    "func get_region_build_lock_reason(type_id: String) -> String:",
    "var region_reason := get_region_build_lock_reason(type_id)",
    'if not _is_admin_session() and (get_region_build_lock_reason(chosen) != "" or get_population_build_lock_reason(chosen) != ""):',
    "counts_toward_factory_limit",
]:
    if contract not in build_manager:
        errors.append(f"Regional building placement contract is missing: {contract}")
if "ProductionManager.get_factory_material_ids(factory_type).has(item_id)" not in production_component_source:
    errors.append("Regional factory production must use the factory-specific material catalog")
for contract in [
    "func _test_regional_building_and_material_gates() -> void:",
    "Regional resource factory must produce only its matching local material",
    "Regional home must be locked outside its own region",
    "Sunny Isles Resource Factory must start its local Coconut production.",
    "Regional factory output must collect into shared city storage.",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Regional building/material regression test is missing: {contract}")

if "EpicProjectManager.to_save_dict()" not in save_manager_source or "EpicProjectManager.from_save_dict(epic_data)" not in save_manager_source:
    errors.append("Epic Project state must be saved and restored per region")
for contract in [
    "func _open_epic_project_panel(building: Building) -> void:",
    "EpicProjectManager.start_project(building.building_id)",
    "EpicProjectManager.contribute_to_task(task_id)",
    "EpicProjectManager.claim_project()",
    "EpicProjectManager.collect_token_part(building.building_id)",
]:
    if contract not in hud:
        errors.append(f"Epic Project HUD contract is missing: {contract}")
for contract in [
    "func _test_epic_project_core()",
    "must remain locked below Mayor Level 24",
    "must receive its full 24-hour deadline",
    "must finish the project at Gold tier",
    "must convert the home into an Epic Building",
    "must grant one Gold token part",
    "must survive save/load",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Epic Project gameplay regression test is missing: {contract}")

if "CitizenFeedbackBubbles.gd" not in (ROOT / "scenes/main.tscn").read_text(encoding="utf-8"):
    errors.append("Main scene must instantiate the citizen feedback bubble layer")
for contract in [
    "func get_feedback_for_home(home: Node3D) -> Dictionary:",
    "MAX_VISIBLE_BUBBLES := 3",
    "BUBBLE_SHOW_SECONDS := 5.5",
    "BUBBLE_HIDE_SECONDS := 2.5",
    "func _select_feedback_candidates(candidates: Array[Dictionary]) -> Array[Dictionary]:",
    "_priority_offsets[priority] = (offset + count) % group.size()",
    "BuildManager.has_building_road_access(home)",
    "ServiceManager.power_served_ids.has(home_id)",
    "ServiceManager.water_served_ids.has(home_id)",
    "func _on_bubble_pressed(building_id: String) -> void:",
    "open_residential_panel(building)",
]:
    if contract not in citizen_feedback_source:
        errors.append(f"Citizen feedback bubble contract is missing: {contract}")
cargo_ship_asset = ROOT / "assets/3d/cargo_ship.glb"
if not cargo_ship_asset.is_file():
    errors.append("Imported cargo ship GLB asset is missing")
else:
    cargo_ship_bytes = cargo_ship_asset.read_bytes()
    if len(cargo_ship_bytes) < 20 or cargo_ship_bytes[:4] != b"glTF" or struct.unpack_from("<I", cargo_ship_bytes, 4)[0] != 2:
        errors.append("Imported cargo ship asset is not a valid GLB 2.0 file")
for contract in [
    "enum VoyageState { APPROACHING, BERTHED, UNLOADING, DEPARTING, WAITING, RETURNING }",
    "const DOCK_X := 195.0",
    "const SAIL_SPEED := 12.0",
    "const DEPARTURE_X := 1260.0",
    "const EXIT_SPEED := 30.0",
    "VoyageState.RETURNING",
    "func has_exited_to_open_sea() -> bool",
    "PASSENGER_COUNT := 8",
    "CARGO_SHIP_SCENE := \"res://assets/3d/cargo_ship.glb\"",
    "func _build_ship() -> void:",
    "func _release_next_passenger() -> void:",
    "func get_waiting_passenger_count() -> int:",
    "func get_last_voyage_unloaded_count() -> int:",
]:
    if contract not in cargo_ship_visual_source:
        errors.append(f"Cargo ship visual contract is missing: {contract}")
if "const SAVE_VERSION: int = 5" not in save_manager_source:
    errors.append("Save format must be version 5 for independent per-region warehouse inventories")
for contract in [
    "func _test_trade_depot_and_global_market()",
    "must accept a valid item listing",
    "must not pay out before its sale timer completes",
    "must complete an affordable market purchase",
    "must preserve sold market offers",
    "TradeManager.deliver_ship_crate(0)",
    "must accept a crate when its required items are in storage",
    "must send the ship away exactly once",
    "must grant one Golden Key",
    "must receive a fresh three-crate manifest",
    "must persist an absolute completion timestamp",
    "must refresh from their persisted wall-clock deadline",
    "must persist an absolute return timestamp",
    "Legacy sale saves must derive a deadline from their remaining time",
    "Legacy market saves must derive a refresh deadline from their remaining time",
    "Legacy ship saves must derive a return deadline from their remaining time",
    "CargoShipVisual",
    "func _test_citizen_feedback_bubbles()",
    "must produce a road feedback bubble",
    "must explain the missing road access",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Trade gameplay regression test is missing: {contract}")
building_ids = set(re.findall(r'^[ \t]*"([a-z0-9_]+)"[ \t]*:[ \t]*[{]"name"', build_manager, re.M))
for selected in re.findall(r'BuildManager[.]select_building[(]"([a-z0-9_]+)"[)]', hud):
    if selected not in building_ids:
        errors.append(f"HUD references undefined building type: {selected}")
if "commercial_1" in hud:
    errors.append("Obsolete commercial_1 reference remains in HUD")

for contract in [
    "signal building_selection_blocked(type_id: String, reason: String, next_step: String)",
    "func get_building_selection_blocker(type_id: String) -> Dictionary",
    "building_selection_blocked.emit(type_id",
    "get_region_build_lock_reason(type_id)",
    "get_population_build_lock_reason(type_id)",
    "get_factory_build_lock_reason(type_id)",
    "get_construction_bom_lock_reason(type_id)",
]:
    if contract not in build_manager:
        errors.append(f"Universal building-selection blocker contract is missing: {contract}")
for contract in [
    "BuildManager.building_selection_blocked.connect(_on_building_selection_blocked)",
    "func _on_building_selection_blocked(type_id: String, reason: String, next_step: String) -> void:",
]:
    if contract not in hud:
        errors.append(f"Universal building-selection advisor callback is missing: {contract}")

# Level is the only catalog unlock gate; other blockers must be explained by the advisor.
for contract in [
    "func _get_group_unlock_level(group_id: String, parent_category: String, buildings: Array) -> int",
    "LevelProgression.get_feature_unlock_level(group_id)",
    "This feature is listed in the city catalog, but no buildable items are implemented for it yet.",
    "var level_locked := GameManager.level < required_level",
    "button.disabled = false",
    "var level_unlocked := GameManager.level >= required_level",
    "build.disabled = not level_unlocked",
    "func _show_unlock_advisor(item_title: String, reason: String, next_step: String = \"\") -> void:",
    "res://assets/icons/ui/advisor.png",
    "AdvisorMessagePanel",
    "buy_item.disabled = GameManager.level < StorageManager.STORAGE_UNLOCK_LEVEL",
    "upgrade.disabled = GameManager.level < StorageManager.STORAGE_UNLOCK_LEVEL or StorageManager.capacity >= StorageManager.STORAGE_MAX_CAPACITY",
    "advisor_requested.connect(_on_land_expansion_advisor_requested)",
    "Missing upgrade items: ",
    "Trade Depot feature is available in the catalog",
    "list_button.disabled = false",
    "collect.disabled = false",
    "cancel.disabled = false",
    "buy.disabled = bool(offer.get(\"sold\", false))",
    "buy.disabled = false",
    "This listing costs §%s; your current balance is §%s.",
    "City Storage has only %d free slots.",
    "load_button.disabled = delivered",
    "Cargo manifest requires %d units",
]:
    if contract not in hud:
        errors.append(f"Level-first advisor contract is missing: {contract}")

for contract in [
    "product_card.disabled = locked",
    "card.disabled = lock_reason.begins_with(\"Unlocks at Level\")",
    "if data.is_empty():",
    "collect.disabled = false",
    "star_button.disabled = false",
    "add_slot.disabled = component.get_slot_count() >= ProductionComponent.MAX_STORE_QUEUE_SLOTS",
    "City Storage has no free slot for this finished product.",
    "The next queue slot costs %d SimCash",
    "This Store Star upgrade costs §%s",
]:
    if contract not in hud:
        errors.append(f"Production advisor contract is missing: {contract}")

for contract in [
    "home_button.disabled = home_upgrading or int(home.get(\"stage\", 1)) >= 6",
    "func _upgrade_home_from_dashboard(building_id: String) -> void:",
    "func _open_city_need_supplier_or_explain(item: Dictionary) -> void:",
    "contribute.disabled = false",
    "Epic contribution requires %d units",
    "buy.disabled = false",
    "Player market listing",
    "func _buy_player_market_listing(listing_id: String) -> void:",
    "dialog.get_ok_button().disabled = false",
    "Canceling this site returns %d materials",
    "Canceling this upgrade returns %d materials",
    "cancel_upgrade.disabled = false",
    "Free at least %d City Storage slots",
]:
    if contract not in hud:
        errors.append(f"Epic, City Needs, trade or refund advisor contract is missing: {contract}")

for contract in [
    "buy.disabled = bool(offer.get(\"sold\", false))",
    "buy.disabled = false",
    "func _show_currency_advisor(item_title: String, reason: String, next_step: String) -> void:",
    "This offer costs §%s; your current balance is §%s.",
    "This offer contains %d units; City Storage has only %d free slots.",
    "This item costs 24 SimCash; your current balance is %d.",
    "City Storage is full; one free slot is required to receive this expansion item.",
]:
    if contract not in currency_panels:
        errors.append(f"Currency panel advisor contract is missing: {contract}")

land_panel_path = ROOT / "scripts/ui/LandExpansionPanel.gd"
land_panel = land_panel_path.read_text(encoding="utf-8") if land_panel_path.is_file() else ""
for contract in ["signal advisor_requested", "advisor_requested.emit", "confirm_button.disabled = selected_tile == Vector2i(999, 999)"]:
    if contract not in land_panel:
        errors.append(f"Land expansion advisor contract is missing: {contract}")

for contract in [
    "dialog.get_ok_button().disabled = false",
    "No verified material bill (BOM) is configured for this upgrade stage.",
    "upgrade.disabled = is_upgrading or stage >= 6",
    "epic_action.disabled = GameManager.level < EpicProjectManager.PROJECT_UNLOCK_LEVEL",
    "start.disabled = GameManager.level < EpicProjectManager.PROJECT_UNLOCK_LEVEL",
    "collect.disabled = false",
]:
    if contract not in hud:
        errors.append(f"Level-first upgrade advisor contract is missing: {contract}")

city_input_path = ROOT / "scripts/systems/CityInput.gd"
city_input = city_input_path.read_text(encoding="utf-8") if city_input_path.is_file() else ""
for contract in ["func _show_action_advisor", "_show_action_advisor(\"Road upgrade\", reason, next_step)"]:
    if contract not in city_input:
        errors.append(f"Road upgrade advisor contract is missing: {contract}")

production = (ROOT / "scripts/autoload/ProductionManager.gd").read_text(encoding="utf-8")
# ProductionManager is the single source of truth for item identities. StorageManager
# derives display metadata at startup, so validate upgrade references against the
# authoritative raw/crafted catalog instead of expecting a duplicate storage list.
for item in re.findall(r'"item"[ \t]*:[ \t]*"([a-z0-9_]+)"', production):
    if not re.search(rf'"{re.escape(item)}"[ \t]*:', production):
        errors.append(f"Upgrade material missing from production catalog: {item}")


# The full transparent PNG catalog has a dedicated strict validator in CI.
icons_helper_path = ROOT / "scripts/ui/Icons.gd"
if not icons_helper_path.is_file():
    errors.append("Centralized PNG Icons.gd helper is missing")
else:
    icons_helper = icons_helper_path.read_text(encoding="utf-8")
    for contract in ["const ROOT := \"res://assets/icons/\"", "static func path(", "static func get_tex(", "ResourceLoader.exists(icon_path)", "ui/placeholder.png", "CanvasItem.TEXTURE_FILTER_LINEAR"]:
        if contract not in icons_helper:
            errors.append(f"PNG icon helper contract is missing: {contract}")
placeholder_icon = ROOT / "assets/icons/ui/placeholder.png"
if not placeholder_icon.is_file():
    errors.append("Transparent PNG fallback icon is missing")
avatar_fallback_icon = ROOT / "assets/icons/ui/avatar_placeholder.png"
if not avatar_fallback_icon.is_file():
    errors.append("Local illustrated avatar fallback PNG is missing")
if "var _settings_avatar_placeholder: TextureRect" not in hud or "avatar_placeholder.png" not in hud or "👤" in hud or "SettingsProfileAvatarRequest" in hud:
    errors.append("Settings avatar must use bundled image artwork and must not download a remote profile photo")
if "const Icons = preload(\"res://scripts/ui/Icons.gd\")" not in (ROOT / "scripts/ui/IconAtlas.gd").read_text(encoding="utf-8"):
    errors.append("Legacy IconAtlas facade must delegate to the centralized PNG helper")
if "Color(0.0, 0.0, 0.0, 0.0)" not in hud:
    errors.append("Toolbar buttons must have transparent normal backgrounds")
if "class LevelBadgeVisual extends Control:" not in hud:
    errors.append("Procedural Mayor Level badge renderer is missing")
if 'Icons.make_icon("level"' in hud:
    errors.append("Mayor Level badge must not use the old raster PNG")
for contract in ["draw_circle(center", "draw_arc(center", "level_badge_visual.set_progress("]:
    if contract not in hud:
        errors.append(f"Procedural Mayor Level badge visual contract is missing: {contract}")

toolbar_order = [
    "residential", "commercial", "industrial", "parks", "services",
    "specializations", "road", "bulldoze"
]
toolbar_match = re.search(r"var tools := \[(.*?)\n\t\]", hud, re.S)
toolbar_ids = re.findall(r'\["([a-z_]+)",\s*"[^"]+",\s*"[^"]+"\]', toolbar_match.group(1)) if toolbar_match else []
if toolbar_ids != toolbar_order:
    errors.append("Right toolbar categories are missing or not in the required order")
smoke_order = [
    "Tool_Residential", "Tool_Commercial", "Tool_Industrial",
    "Tool_Parks", "Tool_Services", "Tool_Specializations", "Tool_Road", "Tool_Bulldoze"
]
toolbar_smoke = (ROOT / "tests/GameplaySmoke.gd").read_text(encoding="utf-8")
if not all(f'"{name}"' in toolbar_smoke for name in smoke_order):
    errors.append("Gameplay smoke test is missing the canonical right-toolbar category order")

# Scroll containers and catalog cards preserve swipe propagation; the full-screen tutorial shell ignores pointer input so it cannot block underlying HUD actions, while its actual form/buttons keep STOP.
for contract in [
    'category_scroll.scroll_deadzone = 4',
    'category_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO',
    'category_scroll.mouse_filter = Control.MOUSE_FILTER_PASS',
    'submenu_scroll.scroll_deadzone = 4',
    'submenu_scroll.mouse_filter = Control.MOUSE_FILTER_PASS',
    'button.mouse_filter = Control.MOUSE_FILTER_PASS',
    'land_button.mouse_filter = Control.MOUSE_FILTER_PASS',
    'back.mouse_filter = Control.MOUSE_FILTER_PASS',
    'button.add_theme_stylebox_override(state, StyleBoxEmpty.new())'
]:
    if contract not in hud:
        errors.append(f"Touch/transparent catalog contract is missing: {contract}")
if '_toolbar_style(Color(0.08, 0.16, 0.21, 0.97)' in hud:
    errors.append("Build selection must not apply dark backgrounds to submenu cards")


# Native mobile touch must reach Godot Controls; tutorial and transient celebration overlays must not become full-screen touch shields.
project_settings = (ROOT / "project.godot").read_text(encoding="utf-8")
tutorial_source = (ROOT / "scripts/ui/TutorialGuide.gd").read_text(encoding="utf-8")
level_up_source = (ROOT / "scripts/ui/LevelUpEffect.gd").read_text(encoding="utf-8")
if 'emulate_mouse_from_touch=false' not in project_settings:
    errors.append("Native mobile touch-to-GUI emulation must remain disabled; use the single native touch router.")
if 'func _route_native_ui_touch(event: InputEvent) -> bool:' not in (ROOT / "scripts/ui/HUD.gd").read_text(encoding="utf-8"):
    errors.append("HUD is missing the native touch router for Buttons, LineEdits and scroll containers.")
for contract in [
    '_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE',
    'layout.mouse_filter = Control.MOUSE_FILTER_IGNORE',
    'header.mouse_filter = Control.MOUSE_FILTER_IGNORE',
    '_city_name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE',
    'scroll.mouse_filter = Control.MOUSE_FILTER_STOP',
    '_city_name_input.mouse_filter = Control.MOUSE_FILTER_STOP',
    '_city_name_button.mouse_filter = Control.MOUSE_FILTER_STOP',
]:
    if contract not in tutorial_source:
        errors.append(f"City coach input contract is missing: {contract}")
for contract in [
    'mouse_filter = Control.MOUSE_FILTER_IGNORE',
    'card.mouse_filter = Control.MOUSE_FILTER_IGNORE',
]:
    if contract not in level_up_source:
        errors.append(f"Level-up celebration must remain input-transparent: {contract}")

# Visual-quality contracts: local Build SVGs, hidden roof labels, and shared shadows; vegetation is intentionally absent.
building_source = (ROOT / "scripts/buildings/Building.gd").read_text(encoding="utf-8")
# The Building Supplies shop is the first detailed, colour-separated commercial hero asset.
for visual_contract in [
    'if building_type == "building_supplies" or subtype == "building_supplies":',
    "func _build_building_supplies_showcase(",
    "func _add_emissive_box(",
    "Rooftop stock:",
    "Compact rooftop jib crane:",
    "Shelves and colourful product stacks",
    "striped awning",
]:
    if visual_contract not in building_source:
        errors.append(f"Building Supplies visual contract is missing: {visual_contract}")

# GLTF assignment must be explicit per building type, never inferred from category.
for registry_contract in [
    "const BUILDING_MODEL_REGISTRY :=",
    '"residential_villa": "res://assets/models/residential/villa_house.gltf"',
    '"residential_apartment": "res://assets/models/residential/apartment_tower.gltf"',
    '"shop_chain": "res://assets/models/commercial/neighborhood_shop.gltf"',
    '"factory_small": "res://assets/models/industrial/small_factory.gltf"',
    "for type_id in BUILDING_MODEL_REGISTRY:",
]:
    if registry_contract not in build_manager:
        errors.append(f"Exact-type building model registry contract is missing: {registry_contract}")
for forbidden_category_assignment in [
    'model_path = "res://assets/models/commercial/neighborhood_shop.gltf"\n\t\t\t"industrial":',
    'model_path = "res://assets/models/industrial/small_factory.gltf"\n\t\tif not model_path.is_empty():',
]:
    if forbidden_category_assignment in build_manager:
        errors.append("Category-wide GLTF assignment must not overwrite trade-specific building architecture")

# Level-one villa visual contract: saturated separated colours and warm emissive windows.
for visual_contract in [
    'if upgrade_stage == 1 and residential_subtype == "villa":',
    "func _build_level_one_villa(",
    "Large warm windows with luminous inner panes",
    "Two-plane pitched roof with saturated red tiles",
    "Emissive wall sconces",
    "Emissive wall sconces",
]:
    if visual_contract not in building_source:
        errors.append(f"Level-one residential villa visual contract is missing: {visual_contract}")

# Residential levels must have separate authored architectural silhouettes. A generic
# category GLTF must not replace these level-specific procedural forms.
for level_contract in [
    'func _build_residential_level_architecture(',
    'var is_starter_villa := (building_type == "residential_1" or building_type == "residential_villa") and upgrade_stage == 1',
    'if category == "residential" and upgrade_stage > 1:',
    'var is_villa_tower := str(definition.get("subtype", "")) == "villa" and upgrade_stage >= 4',
    'return not is_starter_villa and not is_villa_tower',
    'elif category == "commercial":',
    'if not model_path.ends_with(".tscn"):',
    'elif category == "industrial":',
    '_build_commercial_identity(w, d, commercial_body_h, d * 0.5, upgrade_stage)',
    '_build_commercial_scene_progression(w, d, upgrade_stage, color, maxf(height, 2.65))',
    'func _build_commercial_scene_progression(',
    '# Level 2: connected side annex with its own street-facing glazing.',
    '# Level 3: a distinct upper-floor volume, not merely a taller sign band.',
    '# Level 4: a vertical corner stair/tower changes the overall silhouette.',
    '# Level 5: usable rooftop terrace with a clearly framed canopy.',
    '# Level 6: glazed rooftop pavilion and a projecting architectural crown.',
    "_build_industrial_stage_architecture(w, d, height, upgrade_stage)",
    "func _build_industrial_stage_architecture(",
    "# Stage 2: a physically connected side production bay and a second loading door.",
    "# Stage 3: a raised processing hall creates a clear second mass and clerestory band.",
    "# Stage 4: twin vertical storage silos with collars and conical-looking cap tiers.",
    "# Stage 5: elevated pipe gantry links the processing hall to the storage silos.",
    "# Stage 6: a glazed control room and a high exhaust stack establish the final skyline.",
    '_build_industrial_identity(w, d, height, upgrade_stage)',
    '_build_service_identity(w, d, height, clampi(upgrade_stage, 1, 6))',
    "	_build_service_stage_architecture(w, d, height, service_stage)",
    "func _build_service_stage_architecture(w: float, d: float, height: float, stage: int) -> void:",
    "# Utility structures that previously had no stage-specific form now gain connected infrastructure.",
    "# Level 6 is a clear architectural milestone for every service family: a connected elevated operations volume.",
    '_build_park(w, d, color, clampi(upgrade_stage, 1, 6))',
    '"specialization":',
    '_build_cultural_identity(w, d, height, color, clampi(upgrade_stage, 1, 6))',
    'func _build_cultural_identity(w: float, d: float, height: float, color: Color, stage: int) -> void:',

    'BuildingModelLoader.attach_model(mesh_root, model_path, model_scale) != null:',
    'match stage:',
    '# Stage 2: expanded suburban home with attached garage and new roof wing.',
    '# Stage 3: true two-storey redesign with offset upper floor and balcony.',
    '# Stage 4: contemporary glass sunroom, cantilevered terrace and pergola.',
    '# Stage 5: modernist split-level villa with roof garden and solar canopy.',
    '# Stage 6: premium contemporary residence;',
    'if is_farm:',
    'if is_apartment:',
    'CylinderMesh.new()',
    'func _add_residential_glass_dome(',
    'dome_mesh.radial_segments = 12',
    'Los Angeles-inspired residential tower progression',
    'func _get_residential_stage_floor_count(stage: int, subtype: String) -> int:',
    'var residential_floors := _get_residential_stage_floor_count(upgrade_stage, subtype)',
    'var floors := _get_residential_stage_floor_count(upgrade_stage, subtype)',
    '2: return 2',
    '3: return 3',
    '4: return 7',
    '5: return 9',
    '6: return 12',
    'Every non-farm home reaches the same New York glass-tower',
    '_build_manhattan_art_deco_crown(w, d, body_h, front, frame, stone, accent)',
]:
    if level_contract not in building_source:
        errors.append(f"Residential level architecture contract is missing: {level_contract}")

# Every residential catalog entry must explicitly identify its architectural subtype.
for residential_id, expected_subtype in {"residential_1": "villa", "residential_2": "apartment"}.items():
    pattern = rf'"{residential_id}"\s*:\s*\{{[^}}]*"subtype"\s*:\s*"{expected_subtype}"'
    if not re.search(pattern, build_manager):
        errors.append(f"Legacy residential catalog subtype is missing or incorrect: {residential_id} -> {expected_subtype}")
residential_smoke_source = (ROOT / "tests/GameplaySmoke.gd").read_text(encoding="utf-8")
for residential_contract in [
    "Legacy Apartment must explicitly retain the apartment subtype",
    "Apartment stage %d must preserve its taller apartment floor profile.",
    "Farm stage %d must remain a low-rise rural building.",
    "Residential catalog entry %s must declare one explicit architectural subtype.",
]:
    if residential_contract not in residential_smoke_source:
        errors.append(f"Residential six-stage gameplay regression coverage is missing: {residential_contract}")

# Historic and cultural specializations must be real catalog entries and reachable from the existing specialization groups.
for cultural_type in ["city_museum", "public_library", "arts_center", "historic_landmark", "performing_arts_hall"]:
    if f'"{cultural_type}":' not in build_manager:
        errors.append(f"Historic/cultural building catalog entry is missing: {cultural_type}")
for public_type, expected_category, expected_subtype in [
    ("public_plaza", "park", "public_plaza"),
    ("botanical_garden", "park", "botanical_garden"),
    ("performing_arts_hall", "specialization", "performing_arts"),
]:
    definition_line = next((line for line in build_manager.splitlines() if line.strip().startswith(f'"{public_type}":')), "")
    if not definition_line or f'"category":"{expected_category}"' not in definition_line or f'"subtype":"{expected_subtype}"' not in definition_line:
        errors.append(f"Public architecture catalog metadata is missing or incorrect: {public_type}")
hud_catalog_source = (ROOT / "scripts/ui/HUD.gd").read_text(encoding="utf-8")
park_group_contracts = [
    '"id":"parks", "label":"Parks & Greenery", "icon":"parks", "buildings":["park_small", "public_plaza", "botanical_garden"]',
    '"id":"regional_farms", "label":"Regional Farms & Groves", "icon":"parks", "buildings":["coconut_grove", "snowberry_farm", "cactus_farm", "herb_garden", "olive_grove"]',
]
for park_group_contract in park_group_contracts:
    if park_group_contract not in hud_catalog_source:
        errors.append(f"Dedicated Parks & Greenery menu contract is missing: {park_group_contract}")
if 'definition_category == "industrial" and bool(definition.get("regional_factory", false))' not in hud_catalog_source:
    errors.append("Regional agriculture factories must be excluded from the standard Industrial submenu.")
if "elif category == \"parks\":" not in hud_catalog_source or "PARK_GROUPS if parent_category == \"parks\"" not in hud_catalog_source:
    errors.append("Dedicated Parks & Greenery category routing is incomplete")
for cultural_group_contract in [
    '"id":"education", "label":"Education", "buildings":["public_library"]',
    '"id":"entertainment", "label":"Entertainment", "buildings":["arts_center", "performing_arts_hall"]',
    '"id":"landmarks", "label":"Landmarks", "buildings":["city_museum", "historic_landmark"]',
]:
    if cultural_group_contract not in hud_catalog_source:
        errors.append(f"Historic/cultural specialization menu contract is missing: {cultural_group_contract}")

public_architecture_smoke = (ROOT / "tests/GameplaySmoke.gd").read_text(encoding="utf-8")
for public_contract in [
    "_test_public_object_catalog_and_architecture()",
    "Public architecture subtype must be explicit",
    "Public architecture stage must add a distinct cumulative structural feature",
    "func _build_botanical_garden(",
    "func _build_public_plaza(",
]:
    if public_contract not in public_architecture_smoke and public_contract not in building_source:
        errors.append(f"Public architecture phase-7 regression coverage is missing: {public_contract}")

# Residential service coverage is advisory for upgrades, while road access,
# construction state and physical materials remain hard prerequisites.
upgrade_block = building_source.split("func get_residential_upgrade_block_reason() -> String:", 1)[1].split("\nfunc ", 1)[0]
for upgrade_contract in [
    'func get_residential_upgrade_service_status() -> Array:',
    'func get_residential_upgrade_block_reason() -> String:',
    'ServiceManager.is_home_served_by_group(self, str(rule.group))',
    'StorageManager.storage_changed.connect(_on_upgrade_dependencies_changed)',
    'ServiceManager.power_changed.connect(_on_service_capacity_changed)',
]:
    if upgrade_contract not in building_source:
        errors.append(f"Residential upgrade/service contract is missing: {upgrade_contract}")
if "get_residential_upgrade_service_status()" in upgrade_block or "missing_services" in upgrade_block:
    errors.append("Residential service coverage must not block home upgrades.")
if "BuildManager.is_building_operational(self)" not in upgrade_block or "ProductionManager.can_afford_upgrade(upgrade_stage, building_type)" not in upgrade_block:
    errors.append("Residential upgrades must retain Gateway road access and required-material checks.")
if '_check_upgrade_ready()' in re.search(r'func _process\(delta: float\) -> void:(.*?)(?=\nfunc )', building_source, re.S).group(1):
    errors.append("Residential upgrade readiness must not be polled every rendered frame.")

# Emergency/municipal service coverage must continue to affect city happiness.
happiness_source = (ROOT / "scripts/autoload/HappinessManager.gd").read_text(encoding="utf-8")
for service_score_contract in [
    '_nearby_service_group(home, FIRE_SERVICE_GROUP, CityRules.MSHIN_FIRE_COVERAGE_RADIUS)',
    '_nearby_service_group(home, POLICE_SERVICE_GROUP, CityRules.MSHIN_POLICE_COVERAGE_RADIUS)',
    '_nearby_service_group(home, HEALTH_SERVICE_GROUP, CityRules.MSHIN_HEALTH_COVERAGE_RADIUS)',
    'score -= CityRules.MSHIN_SEWAGE_HAPPINESS_DELTA',
    'score -= CityRules.MSHIN_WASTE_HAPPINESS_DELTA',
    'score -= CityRules.MSHIN_EMERGENCY_SERVICE_MISSING_PENALTY',
]:
    if service_score_contract not in happiness_source:
        errors.append(f"City happiness service scoring is missing: {service_score_contract}")

# A selected residential plan must display and gate materials from physical City
# Storage, never from CityDemandManager's cross-home dashboard allocation.
residential_hud_source = (ROOT / "scripts/ui/HUD.gd").read_text(encoding="utf-8")
residential_panel_source = residential_hud_source.split("func open_residential_panel(building: Building) -> void:", 1)[1].split("\nfunc ", 1)[0]
if "StorageManager.get_count(item_id)" not in residential_panel_source:
    errors.append("Residential upgrade panel must read physical City Storage counts.")
if "home_data.get(\"needs\"" in residential_panel_source or "CityDemandManager.get_city_snapshot()" in residential_panel_source:
    errors.append("Residential upgrade panel must not use cross-home allocated inventory as physical stock.")
if "var shortage := maxi(0, amount - owned)" not in residential_panel_source:
    errors.append("Residential upgrade shortage must be calculated from physical warehouse stock.")

# Residential requirements must support in-panel circular navigation between
# every completed home, with a full scene/UI crossfade and deterministic order.
for navigation_contract in [
    "ResidentialPreviousHome",
    "ResidentialNextHome",
    "ResidentialHomeNavigationCounter",
    "func _get_residential_navigation_buildings() -> Array[Building]:",
    "func _get_residential_navigation_target_index(current_index: int, direction: int, home_count: int) -> int:",
    "return posmod(current_index + (1 if direction > 0 else -1), home_count)",
    "func _navigate_residential_building(direction: int) -> void:",
    "GeometryInstance3D",
    "fade_out.finished",
    "fade_in.finished",
]:
    if navigation_contract not in residential_hud_source:
        errors.append(f"Residential in-panel home navigation is missing: {navigation_contract}")

# Every non-residential category also has a type-specific identity path.
for identity_contract in [
    'func _build_commercial_identity(',
    '"shop_chain":',
    '"restaurant_traditional":',
    '"fast_food":',
    '"hardware_store":',
    '"farmers_market":',
    '"furniture_store":',
    '"gardening_supplies":',
    '"donut_shop":',
    '"home_appliances":',
    '"fashion_store":',
    '"sports_shop":',
    '"toy_store":',
    '"restoration_office":',
    '"farmers_store":',
    '"dessert_shop":',
    'func _build_industrial_identity(',
    '"hightech", "factory_hightech":',
    '"nano", "factory_nano":',
    'func _build_service_identity(',
    '"power_wind", "power_wind_deluxe":',
    '"water_tower":',
    '"water_pump":',
    '"fire_station_small", "fire_station", "fire_station_deluxe":',
    '"police_small", "police_station", "police_basic", "police_precinct":',
    '"clinic_small", "clinic", "hospital":',
    '"sewage_small", "sewage_basic", "sewage_deluxe":',
    '"waste_dump_small", "waste_dump", "waste_incinerator", "waste_recycling":',
    'func _build_park(w: float, d: float, color: Color, stage: int = 1) -> void:',
    "if stage >= 6:",
    "_build_service_stage_architecture",
    'a paved entry, crossing path, empty hardscape beds, seating and',
]:
    if identity_contract not in building_source:
        errors.append(f"Building identity visual contract is missing: {identity_contract}")

# Art Supplies is a separate gallery-style commercial hero, not the generic shop mesh.
for visual_contract in [
    'if building_type == "art_supplies" or subtype == "art":',
    "func _build_art_supplies_showcase(",
    "Rooftop artist's easel",
    "Framed miniature canvases",
    "Display racks on the side walls",
    "Individual vivid canopy panels",
]:
    if visual_contract not in building_source:
        errors.append(f"Art Supplies visual contract is missing: {visual_contract}")
    if visual_contract not in building_source:
        errors.append(f"Building Supplies visual contract is missing: {visual_contract}")
if "stage_label.visible = false" not in building_source or 'stage_label.text = ""' not in building_source:
    errors.append("Floating building stage labels must remain hidden and empty")
label_update = re.search(r"func _update_stage_label\(\).*?(?=\nfunc |\Z)", building_source, re.S)
if label_update is None or "visible = false" not in label_update.group(0):
    errors.append("Building stage-label updater can expose a floating Lv label")

world_source = (ROOT / "scripts/world/WorldPresentation.gd").read_text(encoding="utf-8")
for visual_contract in [
    "sun.shadow_enabled = false",
    "sun.light_specular = 0.35",
]:
    if visual_contract not in world_source:
        errors.append(f"World visual contract is missing: {visual_contract}")
for removed_path in [
    "scripts/world/StylizedFoliageSystem.gd",
    "scripts/world/FoliageSeasonManager.gd",
]:
    if (ROOT / removed_path).exists():
        errors.append(f"Removed vegetation mesh system file still exists: {removed_path}")
landmark_source = (ROOT / "scripts/world/HighwayLandmarkDistrict.gd").read_text(encoding="utf-8")
if "StylizedFoliageSystem" in landmark_source or "LandmarkLowPolyFoliage" in landmark_source or "_build_landscaping" in landmark_source:
    errors.append("Highway landmark must not generate vegetation meshes")
graphics_source = (ROOT / "scripts/autoload/GraphicsSettingsManager.gd").read_text(encoding="utf-8")
for removed_setting in ['"grass_instances"', '"shrub_clusters"', '"tree_density"']:
    if removed_setting in graphics_source:
        errors.append(f"Graphics settings must not expose a vegetation mesh toggle/budget: {removed_setting}")

# Keep a single shadow-map owner: the main scene key light. The secondary
# warm sun in WorldPresentation is a non-shadowing fill, not a second sun.
main_scene_source = (ROOT / "scenes/main.tscn").read_text(encoding="utf-8")
key_light = re.search(r'\[node name="DirectionalLight3D" type="DirectionalLight3D" parent="World"\](.*?)(?=\n\[node |\Z)', main_scene_source, re.S)
if key_light is None:
    errors.append("Main scene key directional light is missing")
else:
    for visual_contract in [
        "shadow_enabled = true",
        "shadow_opacity = 0.4",
        "shadow_blur = 1.0",
        "shadow_bias = 0.045",
        "shadow_normal_bias = 0.85",
        "directional_shadow_max_distance = 140.0"
    ]:
        if visual_contract not in key_light.group(1):
            errors.append(f"Main key-light shadow contract is missing: {visual_contract}")

# Lawn and mountain GLB assets were intentionally removed.
if "LawnGroundCover" in world_source or "lawn-patch.glb" in world_source:
    errors.append("Removed lawn GLB must not be referenced by the city world")
if "MountainMassifScene" in world_source or "DistantMountainBackdrop" in world_source:
    errors.append("Removed mountain GLBs must not be referenced by the city world")
if "func _build_meadow_biome_overlays() -> void:" in world_source or "_build_meadow_biome_overlays()" in world_source:
    errors.append("Legacy meadow ground-overlay generator or call must be removed from the city world")
for visual_contract in [
    "func _create_natural_ground_material() -> ShaderMaterial:",
    "func _add_terrain_vertex(surface: SurfaceTool, point: Vector3) -> void:",
    "surface.add_vertex(terrain_point)",
    "func _is_lawn_ground_boundary_position_allowed(x: float, z: float) -> bool:",
    "if z < -TERRAIN_HALF_DEPTH or z > TERRAIN_HALF_DEPTH:",
    "if x > _coastline(z) - BEACH_WIDTH:",
    "func _build_plot_ground_texture_layers() -> void:",
    "Deliberately empty: active and inactive parcels have no overlay meshes",
    "No permanent ownership overlays or parcel borders are rendered",
    "const TERRAIN_HALF_DEPTH := 320.0",
    "const TERRAIN_LEFT := -420.0",
    "const TERRAIN_DIVISIONS := 192",
    "const COASTLINE_BASE_X := 110.0",
    "const BEACH_WIDTH := 8.0", 
    "func _build_shoreline_foam() -> void:",
    "PacificShoreFoam",
    "_build_shoreline_foam()", 
    "const OFFSHORE_WATER_EDGE := 1500.0",
    "water.mesh = _create_coastal_water_mesh(32.0, OFFSHORE_WATER_EDGE, water_rows, water_columns, 0.015)",
    "shallow_water.mesh = _create_coastal_water_mesh(0.16, 34.0, water_rows, maxi(12, int(water_columns / 2)), 0.008)",
    "vec3 lagoon_teal = vec3(0.035, 0.285, 0.325)",
    "vec3 ocean_blue = vec3(0.012, 0.112, 0.245)",
    "vec3 deep_pacific = vec3(0.006, 0.052, 0.135)",
    "float cross_wave = cos(",
    "vec3 clear_turquoise = vec3(0.055, 0.385, 0.365)",
    "float foam_breakup = smoothstep(",
    "wave_normal_x",
    "FerryGangway",
    "PassengerHarbor",

    "material.normal_enabled = true",
    "normal_image.generate_mipmaps()",
    "func _build_creek_channel(",
    "func _build_dirt_tracks(",
    "const MEADOW_SHEEP_COUNT := 12",
    "const MEADOW_CATTLE_COUNT := 3",
    "func _build_meadow_livestock()",
    "SheepWoolBodies", "CattleBodies",
    "Color(height_value * 0.92, height_value * 0.96, height_value * 1.02, 1.0)",
]:
    if visual_contract not in world_source:
        errors.append(f"Highway/natural-terrain visual contract is missing: {visual_contract}")
highway_body = re.search(r"func _build_coastal_highway\(\).*?(?=\nfunc |\Z)", world_source, re.S)
highway_geometry_source = (ROOT / "scripts/world/roads/RoadGeometry.gd").read_text(encoding="utf-8")
if "func sample_cubic(" not in highway_geometry_source or "func build_ribbon_mesh(" not in highway_geometry_source or "Mesh.PRIMITIVE_TRIANGLES" not in highway_geometry_source or "Mesh.ARRAY_NORMAL" not in highway_geometry_source or "Mesh.ARRAY_TEX_UV" not in highway_geometry_source:
    errors.append("Modular highway road surfaces must use validated ArrayMesh geometry with normals and UVs")
if highway_body is None or "HighwaySystemScript.build" not in highway_body.group(0):
    errors.append("The permanent highway must be owned by the modular HighwaySystem")
road_geometry_source = (ROOT / "scripts/world/roads/RoadGeometry.gd").read_text(encoding="utf-8")
highway_system_source = (ROOT / "scripts/world/roads/HighwaySystem.gd").read_text(encoding="utf-8")
if "LANE_COUNT_PER_CARRIAGEWAY := 4" not in highway_system_source or "TOTAL_LANE_COUNT := LANE_COUNT_PER_CARRIAGEWAY * 2" not in highway_system_source:
    errors.append("The eight-lane permanent highway must define four lanes per carriageway")
gateway_source = (ROOT / "scripts/world/roads/GatewayConnector.gd").read_text(encoding="utf-8")
if "HighwayConcreteMedian" not in highway_system_source or "HighwayEdgeLines" not in highway_system_source or "HighwayCarriageway_Westbound" not in highway_system_source or "HighwayCarriageway_Eastbound" not in highway_system_source:
    errors.append("Modular HighwaySystem must render both carriageways, median and continuous edge lines")
road_system_source = (ROOT / "scripts/systems/RoadSystem.gd").read_text(encoding="utf-8")
land_expansion_source = (ROOT / "scripts/autoload/LandExpansionManager.gd").read_text(encoding="utf-8")
for contract in [
    "func build_ribbon_mesh(",
    "Mesh.ARRAY_NORMAL",
    "Mesh.ARRAY_TEX_UV",
    "HIGHWAY_CENTER_X := -85.0",
    "CARRIAGEWAY_WIDTH := 14.8",
    "CARRIAGEWAY_OFFSET := 7.8",
]:
    if contract not in road_geometry_source + highway_system_source:
        errors.append(f"Modular highway geometry contract is missing: {contract}")
placement_geometry_source = (ROOT / "scripts/systems/BuildingPlacementGeometry.gd").read_text(encoding="utf-8")
road_profile_source = (ROOT / "scripts/systems/RoadProfileCatalog.gd").read_text(encoding="utf-8")
for contract in [
    "CLASS_LEGACY_LOCAL", "CLASS_LOCAL", "CLASS_SECONDARY", "CLASS_MAIN", "CLASS_ARTERIAL", "CLASS_HIGHWAY",
    "static func validate_profile(road_class: String) -> bool:",
    "static func get_lane_center_offsets(road_class: String) -> PackedFloat32Array:",
    "LEGACY_TOTAL_WIDTH: float = 7.40",
    "LEGACY_CARRIAGEWAY_WIDTH: float = 5.84",
]:
    if contract not in road_profile_source:
        errors.append(f"Central road profile catalog contract is missing: {contract}")
for contract in [
    "GATEWAY_ROAD_CELL := Vector2i(-23, -1)",
    "const PlacementGeometryScript = preload(\"res://scripts/systems/BuildingPlacementGeometry.gd\")",
    "const ROAD_WIDTH: float = PlacementGeometryScript.ASPHALT_WIDTH",
    "const APPROACH_WIDTH: float = PlacementGeometryScript.ASPHALT_WIDTH",
    "get_gateway_west_edge()",
]:
    if contract not in gateway_source:
        errors.append(f"Gateway connector contract is missing: {contract}")
if "const ASPHALT_WIDTH: float = RoadProfiles.LEGACY_TOTAL_WIDTH" not in placement_geometry_source:
    errors.append("Shared city asphalt width must remain exactly 7.4 m (two 3.7 m lanes)")
if "const SIDEWALK_WIDTH: float = RoadProfiles.LEGACY_SIDEWALK_WIDTH" not in placement_geometry_source or "const VEHICLE_CARRIAGEWAY_WIDTH: float = RoadProfiles.LEGACY_CARRIAGEWAY_WIDTH" not in placement_geometry_source or "const VEHICLE_HALF_WIDTH: float = VEHICLE_CARRIAGEWAY_WIDTH * 0.5" not in placement_geometry_source:
    errors.append("City road must fit 5.84 m vehicle carriageway, two 0.7 m sidewalks and two 0.08 m curbs inside 7.4 m")
if "CrossingSidewalkLeft" not in gateway_source or "CrossingSidewalkRight" not in gateway_source or "get_shared_sidewalk_material" not in gateway_source:
    errors.append("Gateway crossing must continue the same inset sidewalk and curb cross-section as city roads")
if "static func asphalt_width_for_road_level(_road_level: int) -> float:" not in placement_geometry_source or "var profile := RoadProfiles.get_profile(road_class)" not in road_system_source or "var asphalt_width := float(profile.get(\"total_envelope_width\", PlacementGeometry.ASPHALT_WIDTH))" not in road_system_source:
    errors.append("Every player-built city road level must resolve its fixed two-car asphalt width through the shared road profile")
if "func get_shared_asphalt_material()" not in road_system_source or 'road_system.call("get_shared_asphalt_material")' not in highway_system_source:
    errors.append("Highway and Gateway must reuse the exact RoadSystem asphalt material")
if "connections.append(DIR_LEFT)" not in road_system_source:
    errors.append("RoadSystem must expose the permanent Gateway west connection")
if "HIGHWAY_RESERVED_TILE_MIN_X := -6" not in land_expansion_source or "HIGHWAY_RESERVED_TILE_MAX_X := -4" not in land_expansion_source or "HIGHWAY_RESERVED_CELL_MIN_X := -35" not in land_expansion_source or "HIGHWAY_RESERVED_CELL_MAX_X := -24" not in land_expansion_source:
    errors.append("Land expansion reservation must follow the relocated highway and ramp corridor")
livestock_body = re.search(r"func _build_meadow_livestock\(\).*?(?=\nfunc |\Z)", world_source, re.S)
if livestock_body is None or "SheepWoolBodies" not in livestock_body.group(0) or "CattleBodies" not in livestock_body.group(0):
    errors.append("Natural meadow must contain both sheep and cattle visual groups")
if "SurfaceTool.new()" not in highway_system_source or "HighwayLaneDashes" not in highway_system_source:
    errors.append("Highway lane markings must be batched in the modular HighwaySystem")

starter_world_builder = re.search(r"func _ready\(\).*?(?=\nfunc |\Z)", world_source, re.S)
if starter_world_builder is None:
    errors.append("WorldPresentation must expose its starter-scene composition builder")
else:
    for rural_feature in ["_build_dirt_tracks()", "_build_creek_channel()", "_build_meadow_livestock()"]:
        if rural_feature in starter_world_builder.group(0):
            errors.append(f"Rural feature must not appear in the Pacific coastal starter scene: {rural_feature}")

build_icon_paths = {
    "services": ("ui", "services"),
    "parks": ("ui", "parks"),
    "park": ("ui", "park"),
    "bulldoze": ("ui", "bulldoze"),
}
for icon_name, (category, icon_id) in build_icon_paths.items():
    icon_path = ROOT / "assets" / "icons" / category / f"{icon_id}.png"
    if not icon_path.is_file():
        errors.append(f"Required Build PNG icon is missing: {category}/{icon_id}.png")
        continue
    icon_data = icon_path.read_bytes()
    if len(icon_data) < 26 or icon_data[:8] != b"\x89PNG\r\n\x1a\n":
        errors.append(f"Required Build icon is not a valid PNG: {category}/{icon_id}.png")
        continue
    bit_depth, color_type = struct.unpack(">BB", icon_data[24:26])
    if bit_depth != 8 or color_type != 6:
        errors.append(f"Required Build icon must be PNG-32 RGBA: {category}/{icon_id}.png")

# Road rendering must be neighbor-driven, connected, seamless and independent from gameplay rules.
road_source = (ROOT / "scripts/systems/RoadSystem.gd").read_text(encoding="utf-8")
for road_contract in [
    "func get_road_connections(", "func get_road_tile_kind(",
    "TILE_END", "TILE_STRAIGHT", "TILE_CORNER", "TILE_T", "TILE_CROSS",
    "func _refresh_road_neighborhood(", "func _refresh_road_mesh(",
    "func _create_road_mesh(", "SurfaceTool.new()", "ArrayMesh.new()",
    "func _create_asphalt_textures(", "normal_enabled = true",
    "ROAD_TEXTURE_WORLD_SCALE", "func _add_road_markings(",
    "const ROAD_RENDER_CHUNK_SIZE: int = 8", "func _rebuild_road_render_chunk(",
    "func _refresh_road_render_chunks_for_cells(", "append_from(tile_node.mesh, surface_index, local_transform)",
    "for x in range(chunk_key.x * ROAD_RENDER_CHUNK_SIZE", "for z in range(chunk_key.y * ROAD_RENDER_CHUNK_SIZE",
    "func _add_crosswalk(", "func _get_sidewalk_material(",
    "func _get_curb_material(", "road_placed.emit(grid_pos)",
    "road_removed.emit(grid_pos)", "const ROAD_COST: int = 0",
    "func get_road_placement_error("
]:
    if road_contract not in road_source:
        errors.append(f"Road visual/gameplay contract is missing: {road_contract}")
if "BoxMesh.new()" in road_source or "line_mesh" in road_source:
    errors.append("Road tiles must use the combined neighbor-driven mesh, not isolated BoxMesh strips")
if "func _refresh_road_neighborhood" in road_source:
    refresh_body = re.search(r"func _refresh_road_neighborhood\(.*?(?=\nfunc |\Z)", road_source, re.S)
    if refresh_body is None or "CARDINAL_DIRECTIONS" not in refresh_body.group(0):
        errors.append("Placing/removing a road must refresh all four neighboring road meshes")
if "func _create_asphalt_textures" in road_source:
    asphalt_body = re.search(r"func _create_asphalt_textures\(.*?(?=\nfunc |\Z)", road_source, re.S)
    if asphalt_body is None or "normal_image" not in asphalt_body.group(0) or "fine_grain" not in asphalt_body.group(0) or "image.generate_mipmaps()" not in asphalt_body.group(0) or "normal_image.generate_mipmaps()" not in asphalt_body.group(0):
        errors.append("Asphalt must include natural grain variation and a generated normal map")
gameplay_smoke = (ROOT / "tests/GameplaySmoke.gd").read_text(encoding="utf-8")
performance_monitor_source = (ROOT / "scripts/autoload/PerformanceMonitor.gd").read_text(encoding="utf-8")
for contract in [
    "func _capture_render_metrics()", "func _build_render_metrics_report()",
    "func summarize_numeric_samples(samples: Array[float]) -> Dictionary:",
    '"draw_calls": summarize_numeric_samples(_draw_call_samples)',
    '"rendered_primitives": summarize_numeric_samples(_rendered_primitive_samples)',
    '"graphics_quality": GraphicsSettingsManager.quality',
    '"cpu_metrics": _build_cpu_metrics_report()',
    '"memory_metrics": _build_memory_metrics_report()',
    '"camera_metrics": _build_camera_metrics_report()',
    '"target_30fps_pass": average_fps >= 30.0',
    '"scenario": "manual_camera_pan_and_zoom"',
    '"gpu_timing": {"available": false'
]:
    if contract not in performance_monitor_source:
        errors.append(f"On-device render benchmark contract is missing: {contract}")
for contract in [
    "func _test_performance_monitor_aggregation()",
    "Render metrics must report the arithmetic mean across all frames.",
    "Render metrics must report the nearest-rank p95 across all frames.",
    "An empty render sample set must produce safe zero metrics.",
    "A 30 FPS average with P95 at 33.33 ms must pass the entry-level mobile target.",
    "The benchmark must report the percentage of frames within the 33.33 ms low-end budget."
]:
    if contract not in gameplay_smoke:
        errors.append(f"Performance benchmark regression test is missing: {contract}")
for road_test in [
    "three-neighbor starter-road tile", "must be an End/stub",
    "must produce a Straight tile", "must produce a T-junction",
    "must produce a Cross intersection", "refresh the center to Corner",
    "mesh was not refreshed after deleting the connecting road",
    "Single-tile road placement must be free even with zero Simoleons"
]:
    if road_test not in gameplay_smoke:
        errors.append(f"Road auto-tiling regression test is missing: {road_test}")
# Long-press building relocation must cover every requested buildable type and keep its core contracts.
build_manager_source = (ROOT / "scripts/autoload/BuildManager.gd").read_text(encoding="utf-8")
city_input_source = (ROOT / "scripts/systems/CityInput.gd").read_text(encoding="utf-8")
hud_source = (ROOT / "scripts/ui/HUD.gd").read_text(encoding="utf-8")
move_building_source = (ROOT / "scripts/buildings/Building.gd").read_text(encoding="utf-8")
required_movable_types = {
    "residential_1", "residential_villa", "residential_apartment", "residential_farm", "la_glass_tower", "la_dome_tower", "la_modern_apartment", "la_roof_garden_villa",
    "building_supplies", "shop_chain", "restaurant_traditional", "fast_food",
    "art_supplies", "hardware_store", "farmers_market", "furniture_store", "la_office_tower", "la_commercial_arcade",
    "industrial_1", "industrial_2", "industrial_3",
    "power_wind", "power_coal", "power_wind_deluxe", "power_solar", "power_oil", "power_nuclear",
    "water_tower", "water_pump", "fire_station_small", "fire_station", "fire_station_deluxe", "police_station", "police_small", "police_basic", "police_precinct", "clinic_small", "clinic", "hospital", "sewage_small", "sewage_basic", "sewage_deluxe", "waste_dump_small", "waste_dump", "waste_incinerator", "waste_recycling", "town_hall",
    "park_small", "public_plaza", "botanical_garden", "performing_arts_hall"
}
move_list_match = re.search(r"const MOVABLE_BUILDING_TYPES := \[(.*?)\]", build_manager_source, re.S)
move_types = set(re.findall(r'"([a-z0-9_]+)"', move_list_match.group(1))) if move_list_match else set()
for type_id in sorted(required_movable_types - move_types):
    errors.append(f"Building type is missing from long-press Move whitelist: {type_id}")
for contract in ["func begin_move(", "func can_move_to(", "func preview_move_at(", "func finish_move(", "func cancel_move(", "func invalidate_move_preview(", "ServiceManager.recalculate_from_buildings()"]:
    if contract not in build_manager_source:
        errors.append(f"Building move contract is missing: {contract}")
for contract in ["LONG_PRESS_SECONDS", "_begin_move_from_screen(", "_update_move_from_screen(", "BuildManager.finish_move()", "BuildManager.cancel_move()"]:
    if contract not in city_input_source:
        errors.append(f"Mouse/touch Move input contract is missing: {contract}")
for contract in ["func set_move_preview(", "func _apply_move_transparency(", "TRANSPARENCY_ALPHA", "position.y = 0.55", "FootprintFill", "FootprintCorner", "Color(0.20, 0.92, 0.72, 0.82)", "Color(1.0, 0.38, 0.24, 0.82)"]:
    if contract not in move_building_source:
        errors.append(f"Building move highlight contract is missing: {contract}")
if "var was_moving: bool = BuildManager.is_moving" not in hud_source or "BuildManager.cancel_move()" not in hud_source:
    errors.append("HUD Cancel button does not restore a building during Move mode")
gameplay_smoke = (ROOT / "tests/GameplaySmoke.gd").read_text(encoding="utf-8")
for contract in ["Long press on a completed residential building", "Touch release did not commit the valid building move", "Invalid move should not commit", "Cancel did not restore", "Mouse release did not commit the valid building move", "Move whitelist must include every supported building type in the live catalog."]:
    if contract not in gameplay_smoke:
        errors.append(f"Building move gameplay regression test is missing: {contract}")



# Services menu must expose all nine fixed groups in their prescribed order and every selectable service
# must resolve to a real BuildManager definition with explicit group metadata.
services_hud = hud[hud.find("const SERVICE_GROUPS"):hud.find("const SPECIALIZATION_GROUPS")]
for group_id in ["power", "water", "sewage", "waste", "fire", "police", "health", "government", "trade"]:
    if f'"id":"{group_id}"' not in services_hud:
        errors.append(f"Services group is missing or out of order: {group_id}")

service_menu_ids = set()
for group_match in re.finditer(r'"id":"([a-z0-9_]+)", "label":"[^"]+", "buildings":\[([^\]]*)\]', services_hud):
    group_id, raw_ids = group_match.groups()
    group_building_ids = re.findall(r'"([a-z0-9_]+)"', raw_ids)
    if not group_building_ids:
        errors.append(f"Service group has no selectable buildings: {group_id}")
    for service_id in group_building_ids:
        service_menu_ids.add(service_id)
        definition_match = re.search(r'"' + re.escape(service_id) + r'": \{([^\n]+)\}', build_manager)
        if definition_match is None:
            errors.append(f"Service menu references an undefined building: {service_id}")
            continue
        definition = definition_match.group(1)
        if '"category":"service"' not in definition or f'"service_group":"{group_id}"' not in definition:
            errors.append(f"Service menu/catalog group mismatch: {group_id}/{service_id}")
catalog_service_ids = set(re.findall(r'^\s*"([a-z0-9_]+)": \{[^\n]*"category":"service"', build_manager, re.M))
for service_id in sorted(catalog_service_ids - service_menu_ids):
    errors.append(f"Service catalog item is missing from Services menu: {service_id}")
for service_id in sorted(service_menu_ids - catalog_service_ids):
    errors.append(f"Services menu item is not a service catalog entry: {service_id}")
for building_id in ["power_wind", "power_coal", "power_wind_deluxe", "power_solar", "power_oil", "power_nuclear", "water_tower", "sewage_small", "sewage_basic", "sewage_deluxe",
                    "fire_station_small", "fire_station", "fire_station_deluxe", "police_station", "police_small", "police_basic", "police_precinct", "clinic_small", "clinic", "hospital", "town_hall", "trade_depot", "global_trade_hq", "cargo_port"]:
    if f'"{building_id}": {{"name"' not in build_manager:
        errors.append(f"Services menu building definition is missing: {building_id}")
for service_id in ["power_wind", "power_coal", "power_wind_deluxe", "power_solar", "power_oil", "power_nuclear", "water_tower", "sewage_small", "sewage_basic", "sewage_deluxe",
                   "fire_station_small", "fire_station", "fire_station_deluxe", "police_station", "clinic_small", "clinic", "hospital", "town_hall", "trade_depot", "global_trade_hq", "cargo_port"]:
    definition_line = next((line.strip() for line in build_manager.splitlines() if line.strip().startswith(f'"{service_id}": {{"name"')), "")
    if '"service_group"' not in definition_line:
        errors.append(f"Service building lacks service_group metadata: {service_id}")
health_contracts = {
    "clinic_small": (10, "Vector2i(2,2)", 14000),
    "clinic": (15, "Vector2i(2,2)", 21000),
    "hospital": (24, "Vector2i(4,2)", 58000),
}
for health_id, (expected_coverage, expected_size, expected_cost) in health_contracts.items():
    match = re.search(r'"' + health_id + r'": \{([^\n]+)\}', build_manager)
    if match is None:
        errors.append(f"Health facility definition is missing: {health_id}")
        continue
    definition = match.group(1)
    if f'"coverage_tiles":{expected_coverage}' not in definition or '"level":16' not in definition:
        errors.append(f"Health facility coverage/unlock contract is incorrect: {health_id}")
    if f'"size":{expected_size}' not in definition or f'"cost":{expected_cost}' not in definition:
        errors.append(f"Health facility footprint/cost is incorrect: {health_id}")
    if '"health":1' not in definition or '"service_group":"health"' not in definition or '"category":"service"' not in definition:
        errors.append(f"Health facility must use separate health service metadata: {health_id}")
    if '"fire":' in definition or '"police":' in definition or '"pollution":0' not in definition or '"pollution_radius":0.0' not in definition:
        errors.append(f"Health facility must be distinct from Fire/Police and pollution-free: {health_id}")


# Government is the final Services group and Town Hall is administrative, not an emergency provider.
service_group_section = services_hud
if service_group_section.rfind('"id":"government"') < service_group_section.rfind('"id":"health"'):
    errors.append("Government must be the final Services subgroup")
town_hall_match = re.search(r'"town_hall": \{([^\n]+)\}', build_manager)
if town_hall_match is None:
    errors.append("Town Hall definition is missing")
else:
    town_hall_definition = town_hall_match.group(1)
    if '"government":1' not in town_hall_definition or '"service_group":"government"' not in town_hall_definition:
        errors.append("Town Hall must carry separate government metadata")
    if any(f'"{key}":' in town_hall_definition for key in ["fire", "police", "health", "power", "water"]):
        errors.append("Town Hall must not provide emergency or utility coverage")
    if '"level":1' not in town_hall_definition or '"size":Vector2i(2,2)' not in town_hall_definition:
        errors.append("Town Hall must be available at Level 1 with a 2x2 footprint")

police_contracts = {
    "police_small": (10, "Vector2i(1,1)", 5100),
    "police_basic": (15, "Vector2i(2,2)", 9400),
    "police_precinct": (24, "Vector2i(4,2)", 36000),
}
for police_id, (expected_coverage, expected_size, expected_cost) in police_contracts.items():
    match = re.search(r'"' + police_id + r'": \{([^\n]+)\}', build_manager)
    if match is None:
        errors.append(f"Police station definition is missing: {police_id}")
        continue
    definition = match.group(1)
    if f'"coverage_tiles":{expected_coverage}' not in definition or '"level":12' not in definition:
        errors.append(f"Police station coverage/unlock contract is incorrect: {police_id}")
    if f'"size":{expected_size}' not in definition or f'"cost":{expected_cost}' not in definition:
        errors.append(f"Police station footprint/cost is incorrect: {police_id}")
    if '"police":1' not in definition or '"service_group":"police"' not in definition:
        errors.append(f"Police station must use separate police service metadata: {police_id}")
    if '"fire":' in definition or '"health":' in definition or '"pollution":0' not in definition:
        errors.append(f"Police station must be distinct from Fire/Health and pollution-free: {police_id}")

for fire_id in ["fire_station_small", "fire_station", "fire_station_deluxe"]:
    definition_line = next((line for line in build_manager.splitlines() if f'"{fire_id}"' in line), "")
    if '"fire":1' not in definition_line:
        errors.append(f"Fire station must provide fire coverage: {fire_id}")

fire_contracts = {
    "fire_station_small": (10, "Vector2i(1,1)", 3100),
    "fire_station": (15, "Vector2i(2,2)", 5500),
    "fire_station_deluxe": (22, "Vector2i(4,2)", 21000),
}
for fire_id, (expected_coverage, expected_size, expected_cost) in fire_contracts.items():
    match = re.search(r'"' + fire_id + r'": \{([^\n]+)\}', build_manager)
    if match is None:
        errors.append(f"Fire station definition is missing: {fire_id}")
        continue
    definition = match.group(1)
    if f'"coverage_tiles":{expected_coverage}' not in definition or f'"level":5' not in definition:
        errors.append(f"Fire station coverage/unlock contract is incorrect: {fire_id}")
    if f'"size":{expected_size}' not in definition or f'"cost":{expected_cost}' not in definition:
        errors.append(f"Fire station footprint/cost is incorrect: {fire_id}")
    if '"service_group":"fire"' not in definition or '"category":"service"' not in definition:
        errors.append(f"Fire station lacks Fire service metadata: {fire_id}")
    if '"pollution":0' not in definition:
        errors.append(f"Fire station must be pollution-free: {fire_id}")
fire_manager_source = (ROOT / "scripts/autoload/FireHazardManager.gd").read_text(encoding="utf-8")
ghost_preview_source = (ROOT / "scripts/systems/GhostPreview.gd").read_text(encoding="utf-8")
camera_controller_source = (ROOT / "scripts/systems/CameraController.gd").read_text(encoding="utf-8")
city_input_source = (ROOT / "scripts/systems/CityInput.gd").read_text(encoding="utf-8")
for contract in ["func get_coverage_radius_world(", 'definition.get("coverage_tiles", COVERAGE_TILES)', "ServiceManager.fire_served_ids.has(building_id)"]:
    if contract not in fire_manager_source:
        errors.append(f"FireHazardManager dynamic coverage contract is missing: {contract}")
for contract in [
    "func _process(delta: float) -> void:",
    "_pan(pan_velocity * step_delta)",
    "static func decay_pan_velocity(",
    "pan_inertia_damping",
    "func focus_on(target_position: Vector3, target_zoom: float = -1.0) -> void:",
    "@export var world_min_x: float = -420.0",
    "@export var world_max_x: float = 1100.0",
    "@export var world_min_z: float = -320.0",
    "@export var world_max_z: float = 320.0",
    "@export_range(30.0, 80.0, 1.0) var min_zoom: float = 45.0",
    "@export_range(120.0, 240.0, 1.0) var max_zoom: float = 190.0",
    "static func interpolate_focus(",
    "static func screen_pan_scale(",
    "static func pinch_zoom_delta(",
    "var scale_factor := pow(current_distance / previous_distance, exponent)",
    "static func touch_centroid(",
    "static func apply_orbit_delta(",
    "func _ordered_touch_positions() -> Array:",
    "last_pinch_centroid",
    "PINCH_DEADZONE",
    "set_process(false)",
    "func _refresh_processing() -> void:",
    "MAX_CAMERA_STEP",
]:
    if contract not in camera_controller_source:
        errors.append(f"Camera inertia implementation contract is missing: {contract}")
player_account_manager_source = (ROOT / "scripts/autoload/PlayerAccountManager.gd").read_text(encoding="utf-8")
for contract in ["func should_auto_sign_in() -> bool:", '"google_auto_sign_in"']:
    if contract not in player_account_manager_source:
        errors.append(f"Persistent Google sign-in preference is missing: {contract}")
for contract in [
    "const loadIdentity = function () {",
    'loader.dataset.mshinLoadState = "loading";',
    'loader.dataset.mshinLoadState = "failed";',
    "loader.remove();",
    "window.google.accounts.id.renderButton",
    "func logout() -> bool:",
    "func _wait_for_save_manager_ready() -> bool:",
    "func _restore_authenticated_profile_game_state() -> bool:",
    "static func should_prefer_local_profile_state(local_state: Variant, remote_state: Variant) -> bool:",
    "func _read_local_game_state() -> Variant:",
    "if not await fetch_remote_profile(prefetched_profile):",
    "if not await _restore_authenticated_profile_game_state():",
    "func _clear_failed_session() -> void:",
    "await save_profile_now(current_snapshot)",
    "Cloud sync failed. You are still signed in and your local account save is safe;",
]:
    if contract not in player_account_manager_source:
        errors.append(f"Retryable Google Identity loader contract is missing: {contract}")
hud_settings_source = (ROOT / "scripts/ui/HUD.gd").read_text(encoding="utf-8")
for contract in [
    "city_name_action.disabled = not city_name_unlocked",
    "func _show_change_city_name() -> void:",
    "func _save_city_name_from_form(",
    "SaveManager.save_game(false)",
    "var logout_ok: bool = await PlayerAccountManager.logout()",
]:
    if contract not in hud_settings_source:
        errors.append(f"Google-authenticated city registration contract is missing: {contract}")
save_manager_source = (ROOT / "scripts/autoload/SaveManager.gd").read_text(encoding="utf-8")
for contract in [
    "func save_game(sync_profile: bool = true) -> bool:",
    "\"saved_at\": Time.get_datetime_string_from_system(true)",
    "if sync_profile and has_node",
]:
    if contract not in save_manager_source:
        errors.append(f"Immediate player-profile save contract is missing: {contract}")
launcher_source = (ROOT / "web/launcher.html").read_text(encoding="utf-8")
for contract in [
    "identity-credentials-get",
    "frame.allowFullscreen = false",
    "frame.allowFullscreen = true",
    "fullscreen 'none'",
    "fullscreen 'src'",
    "document.createElement('div')",
    "setAttribute('role', 'dialog')",
    "mshin-google-auth-request",
    "mshin-google-auth-response",
    "mshin-login-ready",
    "mshin-google-auth-unavailable",
    "event.source !== frame.contentWindow",
    "event.origin !== location.origin",
    "437590540762-utd1hbi5pcgvhl7p5u36ivmj9il7q9sm.apps.googleusercontent.com",
    "window.google.accounts.id.renderButton",
    "use_fedcm_for_button: true",
    "document.body.appendChild(overlay)",
    "top-level launcher document",
]:
    if contract not in launcher_source:
        errors.append(f"Top-level Google sign-in bridge contract is missing: {contract}")
if "frame.contentDocument" in launcher_source or "gameDocument.createElement" in launcher_source:
    errors.append("Google account chooser must render in the top-level launcher, not inside the Godot iframe.")
for contract in [
    '<button id="play" type="button">PLAY</button>',
    "Press Play to view the SimCity BuildIt intro",
    "play.addEventListener('click', () => {",
    "pendingGoogleChooser = true",
    "showGoogleChooser()",
    "mshin-authenticated",
    "mshin-auth-failed",
    "playStarted = false",
    "location.reload()",
    "frame.style.opacity = '0'",
    "frame.style.pointerEvents = 'none'",
    "if (landing) landing.remove()",
    "Start loading immediately",
]:
    if contract not in launcher_source:
        errors.append(f"Automatic post-load Google login gate is missing: {contract}")
if 'id="direct-link"' in launcher_source or "OPEN GAME DIRECTLY" in launcher_source:
    errors.append("The launcher must not expose a guest/direct-play bypass around mandatory Google sign-in.")
play_handler_start = launcher_source.find("const beginPlay =")
play_handler_end = launcher_source.find("play.addEventListener", play_handler_start)
play_handler = launcher_source[play_handler_start:play_handler_end] if play_handler_start >= 0 and play_handler_end > play_handler_start else ""
if "startGame();" not in play_handler or "enterRequiredDisplayMode" in launcher_source or "showImmersiveGate" in launcher_source:
    errors.append("Play must start without mandatory fullscreen or landscape gates.")
if "delayMs: 2500" not in launcher_source or "}, 2500);" not in launcher_source:
    errors.append("Remembered Google sign-in must fall back promptly to the account chooser.")
if "}, 10000);" in launcher_source:
    errors.append("A 10-second silent Google prompt delay must not block the account chooser.")
if "if should_show_city_name_onboarding():" in player_account_manager_source or "_show_city_name_onboarding_panel()" in player_account_manager_source:
    errors.append("City-name onboarding must not block authenticated city entry.")
if 'StartupProfiler.mark_playable({"platform": "web", "authenticated": true, "player_id": player_id})' not in player_account_manager_source:
    errors.append("A restored Google-authenticated city must be marked playable regardless of its city name.")
panel_source = (ROOT / "scripts/ui/PlayerAccountPanel.gd").read_text(encoding="utf-8")
if "city_name_onboarding_required.connect(_show_city_name_dialog)" in panel_source or "if PlayerAccountManager.should_show_city_name_onboarding():" in panel_source:
    errors.append("City-name onboarding must not open automatically when the account panel starts.")
bootstrap_source = (ROOT / "scripts/GameBootstrap.gd").read_text(encoding="utf-8")
for contract in [
    "PlayerAccountManager.begin_google_sign_in(PlayerAccountManager.should_auto_sign_in())",
    "StartupProfiler.mark_ready()",
    "mshin-login-ready",
    "Preparing your city and account sign-in",
]:
    if contract not in bootstrap_source:
        errors.append(f"Deferred Google sign-in after city readiness is missing: {contract}")
if bootstrap_source.find("mshin-login-ready") < bootstrap_source.find("StartupProfiler.mark_ready()") or bootstrap_source.find("PlayerAccountManager.begin_google_sign_in(PlayerAccountManager.should_auto_sign_in())") < bootstrap_source.find("mshin-login-ready"):
    errors.append("Google sign-in must begin only after city startup is marked ready.")
for contract in [
    'func _notify_web_login_gate(authenticated: bool) -> void:',
    '"mshin-authenticated" if authenticated else "mshin-auth-failed"',
]:
    if contract not in player_account_manager_source:
        errors.append(f"Google login gate callback is missing: {contract}")
if "mshinCompleteAuthenticatedLoading" not in player_account_manager_source:
    errors.append("Authenticated loading completion must remain in the Google auth callback.")
elif player_account_manager_source.find("mshinCompleteAuthenticatedLoading") < player_account_manager_source.find("_notify_web_login_gate(true)") or player_account_manager_source.find("mshinCompleteAuthenticatedLoading") < player_account_manager_source.find("await essential_world.world_geometry_ready") or "_wait_for_save_manager_ready()" not in player_account_manager_source:
    errors.append("Authenticated loading must complete only after Google identity, local save readiness and essential world geometry.")
for contract in [
    "window.parent.postMessage({",
    'type: "mshin-google-auth-request"',
    'data.type !== "mshin-google-auth-response"',
    "event.source !== window.parent",
    "event.origin !== window.location.origin",
]:
    if contract not in player_account_manager_source:
        errors.append(f"Godot parent-window Google callback contract is missing: {contract}")
for contract in [
    "func rotate_placement() -> bool:",
    "func get_building_size(type_id: String, rotation_quarters: int = 0) -> Vector2i:",
    '"rotation_y": float(applied_rotation) * PI * 0.5',
]:
    if contract not in build_manager:
        errors.append(f"Building placement rotation contract is missing: {contract}")
for contract in [
    "event.keycode == KEY_R and BuildManager.is_placing",
    "BuildManager.rotate_placement()",
    "placement_rotate_pointer",
    "LONG_PRESS_SECONDS",
]:
    if contract not in city_input_source:
        errors.append(f"CityInput placement rotation contract is missing: {contract}")
if "rotation.y = rotation_y" not in ghost_preview_source:
    errors.append("GhostPreview must rotate with the selected building orientation.")
save_manager_rotation_source = (ROOT / "scripts/autoload/SaveManager.gd").read_text(encoding="utf-8")
for contract in [
    '"rotation_quarters": posmod(roundi(building.rotation.y / (PI * 0.5)), 4)',
    'int(saved_building.get("rotation_quarters", 0))',
]:
    if contract not in save_manager_rotation_source:
        errors.append(f"SaveManager rotation persistence contract is missing: {contract}")

camera_scene_source = (ROOT / "scenes/main.tscn").read_text(encoding="utf-8")
camera_controls_source = (ROOT / "scripts/ui/CameraTouchControls.gd").read_text(encoding="utf-8")
for contract in [
    '[node name="OrbitPivot" type="Node3D" parent="CameraRig"]',
    '[node name="TiltPivot" type="Node3D" parent="CameraRig/OrbitPivot"]',
    '[node name="Camera3D" type="Camera3D" parent="CameraRig/OrbitPivot/TiltPivot"]',
    '[node name="CameraTouchControls" type="Control" parent="HUD"]',
]:
    if contract not in camera_scene_source:
        errors.append(f"Camera pivot/HUD scene contract is missing: {contract}")
for contract in [
    "func adjust_orbit(delta_degrees: float) -> void:",
    "func adjust_tilt(delta_degrees: float) -> void:",
    "func reset_view() -> void:",
    "func _on_viewport_size_changed() -> void:",
    "camera_orbit_left",
    "camera_orbit_right",
    "camera_reset",
    "MOUSE_BUTTON_MIDDLE",
]:
    if contract not in camera_controller_source:
        errors.append(f"Camera desktop/angle control contract is missing: {contract}")
for contract in ["func _orbit_left() -> void:", "func _orbit_right() -> void:", "func _reset_camera() -> void:"]:
    if contract not in camera_controls_source:
        errors.append(f"Touch camera HUD control is missing: {contract}")
camera_smoke_source = (ROOT / "tests/CameraControllerSmoke.gd").read_text(encoding="utf-8")
for contract in ["func _run() -> void:", "zoom upper bound", "minimum building-inspection zoom distance", "maximum 65-degree downward-facing tilt bound", "minimum safe downward-facing tilt bound", "camera horizontal bounds include the complete inland-to-offshore world", "oversized viewport footprint is centered safely within the world", "reset yaw target", "maximum permitted city-view angle retains perspective projection", "minimum safe downward-facing angle retains perspective projection"]:
    if contract not in camera_smoke_source:
        errors.append(f"Camera controller regression smoke test is missing: {contract}")

if "camera_rig.focus_on(building.global_position, 18.0)" not in city_input_source:
    errors.append("Selecting a building must smoothly focus the city camera on its world position.")
for contract in [
    "func _test_camera_focus_math()",
    "Camera focus interpolation must move toward the selected building",
    "Camera focus must ease toward the building instead of teleporting instantly",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Camera building-focus regression test is missing: {contract}")

for contract in [
    "func _test_account_profile_restore_isolation() -> void:",
    "Returning Google accounts must load their own remote city before any post-login save can overwrite it.",
    "An account with no cloud or account-local save must initialize a clean starter city.",
    "A later Google account must not inherit the one-time guest migration snapshot.",
    "Switching to a new player must remove every previous player's live building.",
    "A newer offline local snapshot must win over an older cloud game_state.",
    "A newer cloud game_state must replace an older local snapshot.",
    "func _test_camera_inertia_math()",
    "func _test_camera_touch_gesture_integration()",
    "One-finger pan must respond in all four directions.",
    "Two-finger pinch inward must zoom in.",
    "Two-finger pinch outward must zoom out.",
    "Pinch gestures must not accidentally orbit the camera.",
    "The explicit orbit control must update the yaw target.",
    "The explicit tilt control must update the pitch target.",
    "Pinch zoom must preserve the ground focal point under the gesture midpoint.",
    "Camera zoom must clamp at its maximum.",
    "Camera zoom must clamp at its minimum.",
    "Touch cancellation must release all camera pointer state safely.",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Camera inertia regression test is missing: {contract}")



for contract in ["EmergencyCoveragePreview", "CoverageArea", "CoverageBoundary", "FireHazardManager.get_coverage_radius_world(definition)", 'int(definition.get("police", 0)) > 0', 'int(definition.get("health", 0)) > 0', "Color(0.18, 0.38, 0.98, 0.95)", "Color(0.20, 0.96, 0.62, 0.96)"]:
    if contract not in ghost_preview_source:
        errors.append(f"Fire placement coverage preview contract is missing: {contract}")

for contract in [
    'service_group == "sewage" or service_group == "waste"',
    '"network_required": true',
    '"network_scope": "citywide"',
]:
    if contract not in ghost_preview_source:
        errors.append(f"Sewage/Waste city-wide network preview contract is missing: {contract}")
for contract in [
    "ServiceManager.served_fire_homes, ServiceManager.demand_fire_homes",
    "ServiceManager.served_police_homes, ServiceManager.demand_police_homes",
    "ServiceManager.served_health_homes, ServiceManager.demand_health_homes",
    'context_header_subtitle.text.contains("Fire")',
    "context_header_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART",
    "long City Services summary must wrap within the mobile header",
    "Emergency service HUD metrics must report covered homes against all completed homes",
]:
    if contract not in gameplay_smoke_source and contract not in hud:
        errors.append(f"Emergency service coverage UI contract is missing: {contract}")

for contract in [
    "var sewage_preview: Dictionary",
    "var waste_preview: Dictionary",
    "Sewage placement must communicate city-wide road-network service",
    "Waste placement must communicate city-wide road-network service",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Sewage/Waste city-wide network regression test is missing: {contract}")
if city_input_source.count("BuildManager.building_types.get(BuildManager.selected_building_type, {})") < 2:
    errors.append("CityInput must pass selected building metadata to both placement preview paths")

for water_id, expected_water, expected_level, expected_size in [("water_tower", 12, 1, "Vector2i(1,1)"), ("water_pump", 55, 12, "Vector2i(2,3)")]:
    match = re.search(r'"' + water_id + r'": \{([^\n]+)\}', build_manager)
    if match is None:
        errors.append(f"Water facility definition is missing: {water_id}")
        continue
    definition = match.group(1)
    if f'"water":{expected_water}' not in definition or f'"level":{expected_level}' not in definition:
        errors.append(f"Water facility production/unlock contract is incorrect: {water_id}")
    if '"service_group":"water"' not in definition or '"category":"service"' not in definition:
        errors.append(f"Water facility lacks service catalog metadata: {water_id}")
    if f'"size":{expected_size}' not in definition:
        errors.append(f"Water facility footprint is incorrect: {water_id}")
    if '"pollution":0' not in definition:
        errors.append(f"Water facility must not add air pollution: {water_id}")
if 'definition.get("water", 0)' not in service_manager_source:
    errors.append("ServiceManager must identify water providers by positive definition.water, not by building name")

for contract in [
    "if not _has_gateway_road_access(candidate):",
    "if _has_gateway_road_access(building):",
    "if not _has_gateway_road_access(home):",
    "func _has_nearby_emergency_facility(",
    "var fire_served_ids: Dictionary = {}",
    "var police_served_ids: Dictionary = {}",
    "var health_served_ids: Dictionary = {}",
    "DEFAULT_EMERGENCY_COVERAGE_TILES",
    'fire_served_ids[home.building_id] = true',
    'police_served_ids[home.building_id] = true',
    'health_served_ids[home.building_id] = true',
    "func is_home_served_by_group(",
]:
    if contract not in service_manager_source:
        errors.append(f"Power/water Gateway connectivity contract is missing: {contract}")
for contract in [
    "func _test_emergency_service_tier_happiness() -> void:",
    "Emergency service must not serve a home without Gateway road access",
    "Cutting the home's Gateway road must revoke every emergency service.",
    "A fire station disconnected from Gateway must not suppress residential fire hazards.",
    "_test_emergency_service_tier_happiness()",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Emergency service coverage regression test is missing: {contract}")

for contract in [
    "func _test_power_water_gateway_access() -> void:",
    "ServiceManager.total_power == 0 and ServiceManager.total_water == 0",
    "Connected local utility coverage must serve a connected nearby home.",
    "_test_power_water_gateway_access()",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Power/water Gateway regression test is missing: {contract}")

# Sewage facilities are separate catalog entries with generic numeric capacity metadata.
for sewage_id, expected_capacity, expected_level, expected_size, expected_pollution, expected_radius in [
    ("sewage_small", 7, 8, "Vector2i(1,1)", 1, "10.0"),
    ("sewage_basic", 28, 8, "Vector2i(2,2)", 1, "12.0"),
    ("sewage_deluxe", 55, 14, "Vector2i(2,3)", 0, "0.0"),
]:
    match = re.search(r'"' + sewage_id + r'": \{([^\n]+)\}', build_manager)
    if match is None:
        errors.append(f"Sewage facility definition is missing: {sewage_id}")
        continue
    definition = match.group(1)
    if f'"sewage":{expected_capacity}' not in definition or f'"level":{expected_level}' not in definition:
        errors.append(f"Sewage facility capacity/unlock contract is incorrect: {sewage_id}")
    if '"service_group":"sewage"' not in definition or '"category":"service"' not in definition:
        errors.append(f"Sewage facility lacks separate service catalog metadata: {sewage_id}")
    if f'"size":{expected_size}' not in definition:
        errors.append(f"Sewage facility footprint is incorrect: {sewage_id}")
    if f'"pollution":{expected_pollution}' not in definition or f'"pollution_radius":{expected_radius}' not in definition:
        errors.append(f"Sewage facility pollution metadata is incorrect: {sewage_id}")
if '"sewage_pipe":' in build_manager or '"sewage_pipe"' in hud or '"sewage_pipe"' in happiness_manager_source:
    errors.append("Obsolete sewage_pipe ID must not remain in building, HUD or happiness logic")
for contract in [
    "func _nearby_sewage_service(home: Node3D",
    "ServiceManager.sewage_served_ids.has(home.building_id)",
    "GameManager.level >= CityRules.SEWAGE_UNLOCK_LEVEL",
]:
    if contract not in happiness_manager_source:
        errors.append(f"Sewage city-wide service contract is missing: {contract}")
for contract in [
    "func get_city_service_warnings() -> Dictionary:",
    "func _service_group_is_unlocked(service_group: String) -> bool:",
    'counts["power"] += 1',
    'counts["water"] += 1',
    'counts["sewage"] += 1',
    'counts["waste"] += 1',
    'counts["fire"] += 1',
    'counts["police"] += 1',
    'counts["health"] += 1',
]:
    if contract not in happiness_manager_source:
        errors.append(f"Persistent city service-warning contract is missing: {contract}")
for contract in [
    "HappinessManager.happiness_recalculated.connect(_on_city_happiness_recalculated)",
    "func _build_service_warning_banner() -> void:",
    "func _update_service_warning_banner() -> void:",
    "service_warning_panel.visible = not summary.is_empty()",
]:
    if contract not in hud:
        errors.append(f"Persistent HUD service-warning contract is missing: {contract}")
for contract in [
    "HappinessManager.get_city_service_warnings()",
    'get("counts", {}).get("power", 0)',
    "Persistent city service warnings must count completed homes missing available power coverage.",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Persistent city service-warning regression test is missing: {contract}")

for contract in [
    "func _test_sewage_service_happiness()",
    "ServiceManager.total_sewage == expected_capacity",
    "ServiceManager.demand_sewage == 9",
    "ServiceManager.used_sewage == 3",
    "A sewage facility disconnected from the Gateway must not contribute capacity",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Sewage capacity/demand regression test is missing: {contract}")

# Every Fire, Police and Health catalog tier must feed the same service-group
# happiness lookup; checking only a single legacy building ID misses valid tiers.
for service_group, service_ids in {
    "fire": ["fire_station_small", "fire_station", "fire_station_deluxe"],
    "police": ["police_station", "police_small", "police_basic", "police_precinct"],
    "health": ["clinic_small", "clinic", "hospital"],
}.items():
    for service_id in service_ids:
        match = re.search(r'"' + service_id + r'": \{([^\n]+)\}', build_manager)
        if match is None or f'"service_group":"{service_group}"' not in match.group(1):
            errors.append(f"{service_group} service tier is missing its catalog group: {service_id}")
for contract in [
    "func _nearby_service_group(",
    '_nearby_service_group(home, FIRE_SERVICE_GROUP, CityRules.MSHIN_FIRE_COVERAGE_RADIUS)',
    '_nearby_service_group(home, POLICE_SERVICE_GROUP, CityRules.MSHIN_POLICE_COVERAGE_RADIUS)',
    '_nearby_service_group(home, HEALTH_SERVICE_GROUP, CityRules.MSHIN_HEALTH_COVERAGE_RADIUS)',
]:
    if contract not in happiness_manager_source:
        errors.append(f"Emergency service-group happiness contract is missing: {contract}")
for contract in [
    "GATEWAY_ROAD_CELL",
    "func get_gateway_connected_roads()",
    "func is_road_connected_to_gateway(",
    "func invalidate_road_connectivity_cache()",
    "func clear_roads()",
    "func restore_road(grid_pos: Vector2i, level: int = 1) -> bool:",
    "Road must connect to the active highway network.",
    "func is_starter_access_cell(grid_pos: Vector2i) -> bool:",
    "func is_system_seeded_gateway_entrance_cell(grid_pos: Vector2i) -> bool:",
    "if is_system_seeded_gateway_entrance_cell(grid_pos) or not roads.has(grid_pos):",
]:
    if contract not in road_system_source:
        errors.append(f"Road gateway connectivity contract is missing: {contract}")
if "road_system.is_road_connected_to_gateway(" not in build_manager:
    errors.append("Building road access must require a path-connected road tile.")
for contract in [
    "func _test_road_gateway_connectivity(",
    "must disconnect the far road segment from the highway gateway",
    "must not extend a disconnected road segment",
    "Restoring the bridge must reconnect the far road segment",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Road gateway connectivity regression test is missing: {contract}")

for contract in [
    "func _test_emergency_service_tier_happiness() -> void:",
    "Every connected emergency service tier must serve a connected home inside its catalog radius",
    "Emergency service must not serve a home without Gateway road access",
    "An emergency facility under construction must not provide coverage",
    "An emergency facility outside its tier coverage radius must not serve a home",
    "An emergency facility disconnected from Gateway must not serve a nearby home",
    "Cutting the home's Gateway road must revoke every emergency service.",
    "Restoring Gateway road access must restore Fire coverage.",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Emergency service-tier regression test is missing: {contract}")

# City-wide base-service demand uses the SimCity BuildIt low/medium/high units.
for residential_id, expected_demand in [
    ("residential_1", 1),
    ("residential_2", 2),
    ("residential_villa", 1),
    ("residential_apartment", 2),
    ("residential_farm", 1),
]:
    match = re.search(r'"' + residential_id + r'": \{([^\n]+)\}', build_manager)
    if match is None or f'"service_demand":{expected_demand}' not in match.group(1):
        errors.append(f"Residential service-demand tier is incorrect: {residential_id}")
for contract in [
    "func get_home_service_demand(home: Node3D)",
    "func get_home_utility_demand(home: Node3D, utility_key: String)",
    "var total_sewage: int",
    "var demand_sewage: int",
    "var total_waste: int",
    "var demand_waste: int",
    "used_waste = 0",
    "func _has_gateway_road_access(building: Node3D)",
    "demand_sewage += get_home_utility_demand(building, \"sewage\")",
    "demand_waste += get_home_utility_demand(building, \"waste\")",
    "if sewage_demand > 0 and sewage_remaining >= sewage_demand",
    "if waste_demand > 0 and waste_remaining >= waste_demand",
]:
    if contract not in service_manager_source:
        errors.append(f"City-wide service capacity/demand contract is missing: {contract}")

for contract in [
    "func get_feature_unlock_level(id: String) -> int",
    "func get_service_unlock_level(id: String) -> int:",
    "func is_service_building_unlocked(type_id: String, level_override: int = -1) -> bool:",
    "func _sync_service_unlocks(level: int) -> void:",
]:
    if contract not in level_progression_source:
        errors.append(f"Catalog-driven service unlock contract is missing: {contract}")
if '"police_station", "police_small", "police_basic", "police_precinct"' not in hud_source:
    errors.append("Police service group must expose every police station tier")

for contract in [
    "Level 1 starter homes must not consume household Power and Water.",
    "All completed starter homes begin consuming Power and Water at Level 2.",
    "Power group must be unlocked in Services at Level 1.",
    "Fire group must display its Level 5 lock at Level 1.",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Household utility progression regression test is missing: {contract}")

# A real 3D vehicle must traverse the connected Gateway graph and return.
if traffic_manager_source.count("func _select_junction_approach(") != 1:
    errors.append("TrafficManager must declare exactly one junction approach selector")

for contract in [
    "func build_gateway_round_trip_route() -> Array[Vector2i]",
    "func _build_round_trip_route_from(start: Vector2i) -> Array[Vector2i]",
    "func get_road_cell_vehicle_load(grid_cell: Vector2i) -> int:",
    "func get_road_cell_travel_cost(grid_cell: Vector2i) -> float:",
    "func build_route_between(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:",
    "func _build_low_cost_route(start: Vector2i, goal: Vector2i, connected_roads: Dictionary) -> Array[Vector2i]:",
    "func spawn_vehicle_now() -> TrafficVehicle:",
    "func spawn_emergency_vehicle(station: Node3D) -> TrafficVehicle:",
    "func build_station_patrol_route(station: Node3D) -> Array[Vector2i]",
    "func get_safe_vehicle_speed(vehicle: TrafficVehicle, desired_speed: float) -> float:",
    "func is_junction_cell(grid_cell: Vector2i) -> bool:",
    "func _junction_queue_counts(junction_cell: Vector2i) -> Dictionary:",
    "func _select_junction_approach(counts: Dictionary, waiting: Dictionary) -> Vector2i:",
    "func _update_junction_controllers(delta: float) -> void:",
    "func _junction_movements_conflict(from_a: Vector2i, to_a: Vector2i, from_b: Vector2i, to_b: Vector2i, junction_cell: Vector2i) -> bool:",
    "const JUNCTION_EXIT_CLEARANCE_CELLS: int = 2",
    "const JUNCTION_MOVEMENT_CURVE_SAMPLES: int = 8",
    "for index_a in range(path_a.size() - 1):",
    "for offset in range(JUNCTION_EXIT_CLEARANCE_CELLS):",
    "not _blocked_road_cells.has(neighbour)",
    "func _is_junction_exit_clear(vehicle: TrafficVehicle, junction_cell: Vector2i, exit_cell: Vector2i) -> bool:",
    "func _approach_has_right_of_way(approach: Vector2i, counts: Dictionary) -> bool:",

    "func set_road_cell_blocked(grid_cell: Vector2i, blocked: bool) -> bool:",
    "func set_road_cell_blocked_by_source(grid_cell: Vector2i, source_id: String, blocked: bool) -> bool:",
    "var _road_block_sources: Dictionary = {}",
    "func _nearest_connected_road(target: Vector2i, connected_roads: Dictionary) -> Vector2i:",
    "func _validate_active_vehicle_routes(connected_roads: Dictionary) -> void:",
    "func request_junction_entry(vehicle: TrafficVehicle, junction_cell: Vector2i, from_cell: Vector2i = Vector2i.ZERO) -> bool:",
    "JUNCTION_YELLOW_SECONDS: float = 1.0",
    "JUNCTION_ALL_RED_SECONDS: float = 0.5",
    "JUNCTION_RIGHT_OF_WAY_MAX_WAIT_SECONDS: float = 8.0",
    "func release_junction_entry(vehicle: TrafficVehicle, junction_cell: Vector2i) -> void:",
    "CITY_SPEED_MULTIPLIER: float = 4.0",
    "HIGHWAY_SPEED_MULTIPLIER: float = 16.0",
    "RESIDENTS_PER_ADDITIONAL_TRAFFIC_VEHICLE: int = 5000",
    "HIGHWAY_LANE_OFFSETS: Array[float] = [5.55, 1.85, -1.85, -5.55]",
    "func _get_active_lane_index(vehicle: TrafficVehicle) -> int:",
    "func get_road_cell_vehicle_load(grid_cell: Vector2i) -> int:",
    "LANE_CENTER_OFFSET: float = RoadProfiles.LEGACY_TRAFFIC_LANE_OFFSET",
    "CITY_OVERTAKE_LANE_OFFSET: float = RoadProfiles.LEGACY_OVERTAKE_LANE_OFFSET",
    "func _is_city_traffic_segment(vehicle: TrafficVehicle) -> bool:",
    "func _can_overtake_on_right(vehicle: TrafficVehicle, leader: TrafficVehicle) -> bool:",
    "func _city_lane_change_clear(vehicle: TrafficVehicle, target_passing_lane: bool, rear_clearance: float, front_clearance: float) -> bool:",
    "HIGHWAY_GRID_X: int = -42",
    "HIGHWAY_MIN_GRID_Z: int = -225",
    "HIGHWAY_MAX_GRID_Z: int = 224",
    "HIGHWAY_WORLD_X: float = -85.0",
    "func build_highway_route(northbound: bool) -> Array[Vector2i]",
    "func spawn_highway_vehicle_now() -> TrafficVehicle:",
    "func _update_emergency_dispatch(delta: float) -> void:",
    "func _validate_active_vehicle_routes(connected_roads: Dictionary) -> void:",
]:
    if contract not in traffic_manager_source:
        errors.append(f"Road traffic and emergency fleet contract is missing: {contract}")
for contract in [
    "class_name TrafficVehicle",
    "extends Node3D",
    "func replace_route(new_route: Array[Vector2i]) -> void:",
    "signal route_completed",
    "func _process(delta: float) -> void:",
    "route_distance += step",
    "TrafficManager.get_safe_vehicle_speed(self, desired_speed)",
    "TrafficManager.request_junction_entry(self, to_cell, from_cell)",
    "var junction_entry_denied := false",
    "if junction_entry_denied:",
    "TrafficManager.release_junction_entry(self, from_cell)",
    "TrafficManager.get_speed_for_segment(from_cell, to_cell, vehicle_kind)",
    "var lane_offset: float = RoadProfiles.LEGACY_TRAFFIC_LANE_OFFSET",
    "var city_overtake_active: bool = false",
    "var current_speed: float = -1.0",
    "var ground_height: float = 0.05",
    '"EmergencyLightbar"',
]:
    if contract not in traffic_vehicle_source:
        errors.append(f"3D traffic vehicle movement contract is missing: {contract}")
for contract in [
    "func _test_gateway_vehicle_route(",
    "The simulated vehicle route must start and finish at the permanent Gateway",
    "The simulated vehicle must advance along its road route",
    "The city route planner must find a valid path between connected road destinations",
    "The city traffic network must count vehicles currently occupying a road segment",
    "Route planning must divert around a heavily occupied road when a connected alternative has lower travel cost",
    "func _test_traffic_lane_rules_and_emergency_fleet(",
    "City vehicles must use the required 4x speed multiplier",
    "External highway vehicles must use the required 16x speed multiplier",
    "The independent motorway fleet must contain twenty-four continuously circulating vehicles",
    "The motorway must maintain twelve vehicles in each direction",
    "Motorway traffic must use four fixed lanes on each carriageway",
    "The rendered motorway must have four physical lanes per carriageway",
    "An empty city must not create city traffic without residents",
    "The city traffic counter must exclude the independent motorway fleet",
    "City traffic capacity must grow from real population only",
    "The city traffic manager must not spawn or own motorway vehicles",
    "Northbound motorway traffic must run only toward the north exit",
    "Southbound motorway traffic must run only toward the south exit",
    "Only the frontmost stopped vehicle may resume controlled crawl after four seconds",
    "A queued junction approach must receive an initial green phase",
    "A missing junction controller phase must never be treated as implicit green permission",
    "A vehicle already admitted to a junction must retain permission to clear after yellow begins",
    "A fully yielding four-way queue must resume after one approach reaches the eight-second fairness override",
    "A conflicting approach must not enter during another approach",
    "No new vehicle may enter during yellow clearance",
    "Yellow must be followed by an all-red clearance interval",
    "The longest-waiting competing approach must receive the next green phase to prevent starvation",
    "A downstream exit cell already being occupied by another vehicle must be rejected",
    "A connected road cell must accept a temporary traffic blockage",
    "The permanent highway Gateway must never be marked as blocked",
    "A blocked two-lane road tile must be removed from effective traffic capacity",
    "Clearing a temporary blockage must restore the road tile's traffic capacity",
    "Vehicles must recalculate their route when an incident marks a road cell blocked",
    "An active vehicle must reroute through the surviving parallel road after its planned road cell is closed",
    "Opposing straight-through movements on separated right-hand lanes must be compatible",
    "Crossing straight-through movements must be classified as conflicting",
    "A left turn must conflict with an opposing straight-through movement",
    "Turning paths must be sampled as curved swept centre-lines rather than a single straight chord",
    "A junction entry must be denied when the second downstream storage cell is occupied",
    "New city trips must remain buildable while avoiding a temporarily blocked road cell",
    "Clearing one incident must not reopen a road that remains blocked by another incident",
    "The road must reopen only after every incident source clears its closure",
    "A vehicle must yield to queued traffic approaching from its right",
    "Right-hand priority must select the approach that has right of way",
    "The eight-second fairness override must prevent permanent starvation under right-hand yielding",
    "A fully yielding four-way queue must remain all-red until the eight-second fairness override",
    "An exit without Gateway-connected road space must be rejected",
    "The maximum frontmost stopped-vehicle wait must be exactly four seconds",
    "A follower must never bypass its stopped leader",
    "same-lane vehicle ahead is inside the minimum safe gap",
    "An operational police station must automatically dispatch a police vehicle",
    "An operational fire station must automatically dispatch a fire engine",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Road traffic/emergency fleet regression test is missing: {contract}")

# Road tier changes must alter the network's traffic capacity and city happiness.
for contract in [
    "RESIDENTS_PER_TRAFFIC_UNIT: int = 50",
    "var traffic_demand: int = 0",
    "var road_capacity: int = 0",
    "func recalculate_from_roads()",
    "var lane_count: int = road_system.get_road_level(road_cell) * 2",
    "func get_happiness_penalty() -> float:",
    "if congestion_ratio >= 1.0:",
]:
    if contract not in traffic_manager_source:
        errors.append(f"Road traffic-capacity contract is missing: {contract}")
for contract in [
    "TrafficManager.traffic_changed.connect(_on_traffic_changed)",
    "TrafficManager.traffic_demand, TrafficManager.road_capacity",
    "TrafficManager.get_congestion_percent()",
]:
    if contract not in hud:
        errors.append(f"Traffic demand/capacity UI contract is missing: {contract}")
for contract in [
    "func _test_road_traffic_capacity(",
    "Fifty connected two-lane road tiles must provide 100 traffic units of capacity",
    "Five Avenue tiles must add 30 traffic-capacity units to the Gateway network",
    "Road capacity upgrades must remove the traffic happiness penalty",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Road traffic-capacity regression test is missing: {contract}")

# Solid-waste facilities remain distinct from sewage and expose generic numeric capacity.
for waste_id, expected_capacity, expected_level, expected_size, expected_pollution, expected_radius in [
    ("waste_dump_small", 15, 14, "Vector2i(2,2)", 1, "10.0"),
    ("waste_dump", 31, 14, "Vector2i(2,3)", 1, "12.0"),
    ("waste_incinerator", 40, 14, "Vector2i(2,2)", 1, "16.0"),
    ("waste_recycling", 70, 20, "Vector2i(3,2)", 0, "0.0"),
]:
    match = re.search(r'"' + waste_id + r'": \{([^\n]+)\}', build_manager)
    if match is None:
        errors.append(f"Waste facility definition is missing: {waste_id}")
        continue
    definition = match.group(1)
    if f'"waste":{expected_capacity}' not in definition or f'"level":{expected_level}' not in definition:
        errors.append(f"Waste facility capacity/unlock contract is incorrect: {waste_id}")
    if '"service_group":"waste"' not in definition or '"category":"service"' not in definition:
        errors.append(f"Waste facility lacks separate service catalog metadata: {waste_id}")
    if f'"size":{expected_size}' not in definition:
        errors.append(f"Waste facility footprint is incorrect: {waste_id}")
    if f'"pollution":{expected_pollution}' not in definition or f'"pollution_radius":{expected_radius}' not in definition:
        errors.append(f"Waste facility pollution metadata is incorrect: {waste_id}")
if '"pollution_severity":"heavy"' not in build_manager or '"pollution_label":"Heavy pollution"' not in build_manager:
    errors.append("Incinerator must carry an explicit heavy-pollution UI label")
if '"waste_omega":' in build_manager:
    errors.append("OMEGA waste facility is outside the current scope and must not be exposed")
for contract in [
    "func _nearby_waste_service(home: Node3D",
    "ServiceManager.waste_served_ids.has(home.building_id)",
    "GameManager.level >= CityRules.WASTE_UNLOCK_LEVEL",
]:
    if contract not in happiness_manager_source:
        errors.append(f"Waste city-wide service contract is missing: {contract}")
for contract in [
    "func _test_waste_service_happiness()",
    "ServiceManager.total_waste == expected_capacity",
    "ServiceManager.demand_waste == 19",
    "ServiceManager.used_waste == 15",
    "ServiceManager.waste_served_ids.size() == 13",
    "A waste facility disconnected from the Gateway must not contribute capacity",
]:
    if contract not in gameplay_smoke_source:
        errors.append(f"Waste capacity/demand regression test is missing: {contract}")


for power_id, expected_power, expected_level in [("power_wind", 12, 1), ("power_coal", 12, 1), ("power_wind_deluxe", 22, 10), ("power_solar", 35, 15), ("power_oil", 40, 18), ("power_nuclear", 60, 22)]:
    match = re.search(r'"' + power_id + r'": \{([^\n]+)\}', build_manager)
    if match is None:
        errors.append(f"Power plant definition is missing: {power_id}")
        continue
    definition = match.group(1)
    if f'"power":{expected_power}' not in definition or f'"level":{expected_level}' not in definition:
        errors.append(f"Power plant production/unlock contract is incorrect: {power_id}")
    if '"service_group":"power"' not in definition or '"category":"service"' not in definition:
        errors.append(f"Power plant lacks service catalog metadata: {power_id}")
    if '"size":Vector2i(' not in definition:
        errors.append(f"Power plant footprint is missing: {power_id}")
for polluting_id in ["power_coal", "power_oil", "power_nuclear"]:
    line = next((line for line in build_manager.splitlines() if f'"{polluting_id}"' in line), "")
    if '"pollution":1' not in line or '"pollution_radius":' not in line:
        errors.append(f"Polluting power plant needs pollution and radius metadata: {polluting_id}")


# Land ownership and livestock movement are gameplay contracts, not visual-only promises.
city_rules_path = ROOT / "scripts/autoload/CityRules.gd"
if not city_rules_path.is_file() or "LAND_EXPANSION_UNLOCK_LEVEL := 10" not in city_rules_path.read_text(encoding="utf-8"):
    errors.append("Central CityRules land expansion unlock must remain Mayor Level 10")
land_expansion_path = ROOT / "scripts/autoload/LandExpansionManager.gd"
livestock_path = ROOT / "scripts/world/MeadowLivestock.gd"
if not land_expansion_path.is_file() or not livestock_path.is_file():
    errors.append("Land expansion or meadow livestock controller script is missing")
else:
    land_expansion = land_expansion_path.read_text(encoding="utf-8")
    livestock = livestock_path.read_text(encoding="utf-8")
    for contract in [
        "MIN_EXPANSION_LEVEL := CityRules.LAND_EXPANSION_UNLOCK_LEVEL",
        "TILE_CELLS := 8",
        "EXPANSION_MIN_TILE_X := -26",
        "EXPANSION_MAX_TILE_X := 5",
        "EXPANSION_MIN_TILE_Y := -20",
        "EXPANSION_MAX_TILE_Y := 19",
        "TERRAIN_LEFT := -416.0",
        "TERRAIN_HALF_DEPTH := 320.0",
        "MIN_CELL_X := -208",
        "MAX_CELL_X_EXCLUSIVE := 48",
        "MIN_CELL_Y := -160",
        "MAX_CELL_Y_EXCLUSIVE := 160",
        "BUILDABLE_COAST_MARGIN := 8.0",
        "func is_cell_inside_coastal_build_boundary(cell: Vector2i) -> bool:",
        "func get_available_expansion_tiles()",
        "func get_owned_tiles() -> Array[Vector2i]",
        "func get_tile_cost(tile: Vector2i) -> Dictionary",
        "func get_expansion_item_definition(item_id: String) -> Dictionary",
        "func migrate_legacy_land(road_data: Array, building_data: Array) -> void:",
        "func is_cell_buildable(cell: Vector2i) -> bool:",
        "func is_cell_road_buildable(cell: Vector2i) -> bool:",
        "func expand_tile(tile: Vector2i) -> bool",
        "StorageManager.has_items(cost)",
        "StorageManager.remove_items(cost)",
        "func to_save_dict() -> Dictionary",
        "func from_save_dict(data: Dictionary) -> void",
        "land_changed.emit()",
    ]:
        if contract not in land_expansion:
            errors.append(f"Land expansion manager contract is missing: {contract}")
    for contract in [
        "func is_valid_grazing_position(position: Vector3) -> bool",
        "PASTURE_MIN_X := -88.0",
        "PASTURE_MIN_ABS_Z := 82.0",
        "ASPHALT_MIN_X := -68.5",
        "LandExpansionManager.is_world_position_unlocked(position)",
        "road_system.has_road(cell + Vector2i(x, y))",
        "multimesh.set_instance_transform(instance_index, Transform3D(basis, origin))",
        "animate_legs: bool = false",
        "sin(_elapsed * 6.5",
    ]:
        if contract not in livestock:
            errors.append(f"Livestock movement boundary contract is missing: {contract}")
for contract in [
    'LandExpansionManager="*res://scripts/autoload/LandExpansionManager.gd"',
    "LandExpansionPanelScript = preload",
]:
    if contract not in project and contract not in hud:
        errors.append(f"Land expansion UI/autoload integration is missing: {contract}")
for contract in [
    "not LandExpansionManager.is_cell_buildable(cell)",
    "allow_reserved_restore: bool = false",
    '"land_expansion": LandExpansionManager.to_save_dict()',
    'LandExpansionManager.from_save_dict(land_expansion_data)',
    'LandExpansionManager.get_owned_tiles()',
    '_build_city_grid()',
    "func _build_city_grid() -> void:",
    "for tile in LandExpansionManager.get_owned_tiles():",
]:
    if contract not in build_manager and contract not in save_manager_source and contract not in world_source:
        errors.append(f"Land ownership persistence/visual contract is missing: {contract}")
land_restore_start = world_source.find("func _on_land_expansion_changed() -> void:")
land_restore_end = world_source.find("\n\nfunc ", land_restore_start + 1) if land_restore_start >= 0 else -1
if land_restore_start < 0 or land_restore_end < 0:
    errors.append("WorldPresentation must define the saved-city land-change restore handler")
else:
    land_restore_handler = world_source[land_restore_start:land_restore_end]
    initial_guard_start = land_restore_handler.find("if not is_world_geometry_ready:")
    restore_guard_start = land_restore_handler.find("if SaveManager.is_loading:")
    full_rebuild_start = land_restore_handler.find('for node_name in ["NaturalTerrain"')
    if initial_guard_start < 0 or restore_guard_start < initial_guard_start or "return" not in land_restore_handler[initial_guard_start:restore_guard_start]:
        errors.append("Saved-city land changes must defer scene mutation until initial world geometry is ready")
    if restore_guard_start < 0 or full_rebuild_start < restore_guard_start:
        errors.append("Saved-city restore must preserve the live terrain mesh and refresh ownership overlays only")
    else:
        restore_guard = land_restore_handler[restore_guard_start:full_rebuild_start]
        if "_build_city_grid()" not in restore_guard or "_build_terrain" in restore_guard:
            errors.append("Saved-city restore must preserve the live terrain mesh and refresh ownership overlays only")
    if "saved_restore_skip_terrain_rebuild=true" not in land_restore_handler:
        errors.append("Saved-city restore must emit the terrain-preservation diagnostic used by WebGL acceptance")
    if "fullscreen_canvas_overlays" not in world_source or "camera_world3d_matches_presentation" not in world_source:
        errors.append("Saved-city WebGL diagnostics must report full-screen overlays and camera/world viewport identity")
region_refresh_start = world_source.find("func refresh_region_appearance() -> void:")
region_refresh_end = world_source.find("\n\nfunc _on_land_expansion_changed", region_refresh_start + 1) if region_refresh_start >= 0 else -1
if region_refresh_start < 0 or region_refresh_end < 0 or "if not is_world_geometry_ready:" not in world_source[region_refresh_start:region_refresh_end]:
    errors.append("Region appearance refresh must defer geometry rebuilds during initial world construction")

browser_acceptance_path = Path(__file__).resolve().parent / "webgl_browser_acceptance.mjs"
if not browser_acceptance_path.is_file():
    errors.append("WebGL browser acceptance script is required for saved-city restore verification")
else:
    browser_acceptance_source = browser_acceptance_path.read_text(encoding="utf-8")
    for contract in [
        "const syntheticRestoreLevels = [1, 3, 5, 10, 60]",
        "SavedCityRestoreWebGLAudit",
        "mshin_world_restore_diagnostics",
        "world_mean_luminance >= 35",
        "world_near_black_ratio <= 0.15",
    ]:
        if contract not in browser_acceptance_source:
            errors.append("WebGL saved-city restore acceptance contract missing: " + contract)

for contract in [
    "The initial central city plots must be owned and buildable.",
    "A happy citizen opinion bubble must be able to award a Dozer expansion item from Mayor Level 8.",
    "Global Trade must surface all three land expansion parts after Mayor Level 10.",
    "Land expansion special items must not appear as factory-manufacturable raw materials.",
    "A fully funded adjacent plot must be claimable.",
    "Expansion choices must span the inland landmass while excluding the motorway and following the curved sandy coastline.",
    "New roads must not be placed over the permanent highway asphalt.",
    "Legacy saved roads on the reserved asphalt edge must still restore without using the new placement action.",
    "Claimed land must survive LandExpansionManager save/load serialization.",
    "The real region save snapshot must include newly claimed land ownership.",
    "Claimed land must be included in the rendered owned-plot grid source.",
    "A version 3 save must migrate legacy road/building plots to owned land before restoring the city.",
    "New building placement must reject the permanent highway asphalt corridor.",
    "Legacy saved buildings on the reserved highway edge must remain restorable after their old plots are migrated.",
    "Livestock must never enter the external highway asphalt corridor.",
    "Livestock must never enter unlocked city plots.",
]:
    if contract not in gameplay_smoke:
        errors.append(f"Land expansion/livestock regression test is missing: {contract}")

ground_material_start = world_presentation_source.find("func _create_natural_ground_material()")
ground_material_end = world_presentation_source.find("\nfunc ", ground_material_start + 1)
ground_material_block = world_presentation_source[ground_material_start:ground_material_end if ground_material_end >= 0 else len(world_presentation_source)]
for meadow_contract in ("shader_type spatial;", "uniform float snow_coverage", "uniform float wetness", "meadow_noise", "ALBEDO = grass"):
    if meadow_contract not in ground_material_block:
        errors.append(f"Natural city meadow shader contract is missing: {meadow_contract}")
if "NoiseTexture2D.new()" in ground_material_block or "ImageTexture.create_from_image" in ground_material_block:
    errors.append("Natural city ground must keep procedural detail in the shader, not generate runtime textures.")
if "NoiseTexture2D.new()" in biome_source or "albedo_texture" in biome_source:
    errors.append("Coastal perimeter ground must remain free of generated runtime textures.")

if errors:
    print("VALIDATION FAILED")
    for error in errors:
        print(error)
    sys.exit(1)

print("Static project and icon-atlas validation passed.")

# Fire hazard coverage and web-safe black-smoke particle contracts.
fire_manager_path = ROOT / "scripts/autoload/FireHazardManager.gd"
if not fire_manager_path.is_file():
    errors.append("FireHazardManager autoload script is missing")
else:
    fire_manager = fire_manager_path.read_text(encoding="utf-8")
    for contract in [
        "WARNING_DELAY: float = 20.0", "COVERAGE_TILES: int = 15",
        "BuildManager.GRID_SIZE", "global_position.distance_to",
        'definition.get("fire", 0)', "func on_city_changed(",
        "func _evaluate_hazards(", "func reset_for_city_load(", "smoking_ids"
    ]:
        if contract not in fire_manager:
            errors.append(f"Fire hazard manager contract is missing: {contract}")
if 'FireHazardManager="*res://scripts/autoload/FireHazardManager.gd"' not in project:
    errors.append("FireHazardManager is not registered as an autoload")
if '"fire":1' not in build_manager:
    errors.append("Fire Station definition must expose the numeric fire coverage key")
save_manager_source = (ROOT / "scripts/autoload/SaveManager.gd").read_text(encoding="utf-8")
if "road_system.clear_roads()" not in save_manager_source or "RoadSystemScript.GATEWAY_ROAD_CELL" not in save_manager_source:
    errors.append("City load must clear the old road network and restore its gateway before other road tiles")
if "FireHazardManager.reset_for_city_load()" not in save_manager_source:
    errors.append("City load must restart fire warning timers from zero")
if "func set_fire_smoke(active: bool)" not in building_source or "CPUParticles3D.new()" not in building_source:
    errors.append("Building must expose the web-compatible black smoke particle API")
for fire_test in [
    "must not smoke before 20 seconds", "must start smoking after 20 seconds",
    "exactly 15 tiles away", "full 20-second warning timer",
    "Homes still under construction", "all fire hazard state cleared"
]:
    if fire_test not in gameplay_smoke:
        errors.append(f"Fire hazard gameplay regression test is missing: {fire_test}")


# Citizen feedback bubbles are world-anchored hints, not modal UI. They must
# render below the default HUD CanvasLayer and the account onboarding layer.
citizen_feedback_source = (ROOT / "scripts/ui/CitizenFeedbackBubbles.gd").read_text(encoding="utf-8")
player_account_panel_source = (ROOT / "scripts/ui/PlayerAccountPanel.gd").read_text(encoding="utf-8")
main_scene_source = (ROOT / "scenes/main.tscn").read_text(encoding="utf-8")
overlay_layer_errors = []
if "layer = 0" not in citizen_feedback_source or "layer = 90" in citizen_feedback_source:
    overlay_layer_errors.append("Citizen feedback hints must render below interactive HUD and modal layers")
if "layer = 127" not in player_account_panel_source or "process_mode = Node.PROCESS_MODE_ALWAYS" not in player_account_panel_source:
    overlay_layer_errors.append("Account onboarding must own the highest CanvasLayer and remain active during scene pauses")
if "scroll.mouse_filter = Control.MOUSE_FILTER_STOP" not in player_account_panel_source:
    overlay_layer_errors.append("The full-screen account modal must stop pointer events outside its card")
if '[node name="HUD" type="CanvasLayer" parent="."]' not in main_scene_source:
    overlay_layer_errors.append("Main HUD CanvasLayer ordering contract is missing")
if "should_prompt_for_city_name" not in (ROOT / "scripts/autoload/PlayerAccountManager.gd").read_text(encoding="utf-8"):
    overlay_layer_errors.append("First-entry city-name onboarding gate is missing")
if "set_city_updates_enabled(false)" not in player_account_panel_source:
    overlay_layer_errors.append("World citizen hints must be suspended while the city-name modal is active")
hud_source = (ROOT / "scripts/ui/HUD.gd").read_text(encoding="utf-8")
if 'account_modal.call("handle_native_modal_touch", event)' not in hud_source:
    overlay_layer_errors.append("HUD must route native mobile touches to the root-hosted city-name modal before scene UI hit-testing")
if "func handle_native_modal_touch(event: InputEvent) -> bool:" not in player_account_panel_source:
    overlay_layer_errors.append("City-name onboarding must own an explicit native touch router because it is outside current_scene")
if overlay_layer_errors:
    print("UI LAYER VALIDATION FAILED")
    for error in overlay_layer_errors:
        print(error)
    sys.exit(1)

# Shared UI symbol-font coverage: scan every UI script, the native touch UI
# router, and the main scene so newly introduced symbols cannot silently
# escape the vendored font's required-glyph contract.
symbol_font_errors = []
symbol_font_path = ROOT / "scripts/ui/SymbolFont.gd"
symbol_font_source = symbol_font_path.read_text(encoding="utf-8") if symbol_font_path.is_file() else ""
bootstrap_source = (ROOT / "scripts/GameBootstrap.gd").read_text(encoding="utf-8")
city_banner_source = (ROOT / "scripts/ui/CityNameBanner.gd").read_text(encoding="utf-8")
hud_city_banner_source = (ROOT / "scripts/ui/HUD.gd").read_text(encoding="utf-8")
for city_banner_contract in [
    'var display_name := clean_name if not clean_name.is_empty() else "no name"',
    'visible = true',
    '_city_label.text = display_name',
]:
    if city_banner_contract not in city_banner_source:
        symbol_font_errors.append(f"Persistent top-center city-name banner contract is missing: {city_banner_contract}")
for hud_city_banner_contract in [
    'registered_city = PlayerAccountManager.city_name.strip_edges()',
    'registered_city = GameManager.city_name.strip_edges()',
    '_city_name_banner.set_city_name(registered_city)',
]:
    if hud_city_banner_contract not in hud_city_banner_source:
        symbol_font_errors.append(f"City-name banner must resolve the active profile/save name: {hud_city_banner_contract}")
font_assets = [
    ROOT / "assets/fonts/NotoSansSymbols2-Regular.ttf",
    ROOT / "assets/fonts/DejaVuSans-Symbols.ttf",
    ROOT / "assets/fonts/OFL-NotoSansSymbols2.txt",
    ROOT / "assets/fonts/NotoSansSymbols2-SOURCE.txt",
]
for asset in font_assets:
    if not asset.is_file() or asset.stat().st_size == 0:
        symbol_font_errors.append(f"Shared UI symbol-font asset or license is missing: {asset.relative_to(ROOT)}")
for contract in [
    "const REQUIRED_UI_GLYPHS: Array[int]",
    "static func install_global_fallback() -> bool:",
    "static func add_fallback_to_font(target_font: Font) -> bool:",
    "target_font.set_fallbacks(fallbacks)",
    "ThemeDB.fallback_font",
]:
    if contract not in symbol_font_source:
        symbol_font_errors.append(f"Shared UI symbol-font contract is missing: {contract}")
if "SymbolFontScript.install_global_fallback()" not in bootstrap_source:
    symbol_font_errors.append("Global symbol fallback must be installed in GameBootstrap._enter_tree before UI children enter the tree")
if "SymbolFontScript.add_fallback_to_font(CITY_CALLIGRAPHY_FONT)" not in city_banner_source:
    symbol_font_errors.append("The independent Persian/Arabic city-name font must retain symbol fallback support")
symbol_codepoints = {
    int(value, 16)
    for value in re.findall(r"0x([0-9A-Fa-f]{4,6})", symbol_font_source)
}
# Any explicit per-control font override bypasses ThemeDB's default font.
# Require such overrides to opt into the shared symbol chain or explicitly add
# it to their language font before assigning the font.
for script_path in (ROOT / "scripts").rglob("*.gd"):
    for line in script_path.read_text(encoding="utf-8").splitlines():
        if 'add_theme_font_override("font"' in line and "SYMBOL_FONT.get_font()" not in line and "CITY_CALLIGRAPHY_FONT" not in line:
            symbol_font_errors.append(f"Custom UI font override must include the shared symbol fallback: {script_path.relative_to(ROOT)}")

ui_source_paths = list((ROOT / "scripts/ui").glob("*.gd")) + [
    ROOT / "scripts/systems/CityInput.gd",
    ROOT / "scenes/main.tscn",
]
used_ui_symbols = set()
for ui_path in ui_source_paths:
    if not ui_path.is_file():
        continue
    for character in ui_path.read_text(encoding="utf-8"):
        if ord(character) > 127 and unicodedata.category(character)[0] in ("S", "P"):
            used_ui_symbols.add(ord(character))
missing_ui_symbols = sorted(used_ui_symbols - symbol_codepoints)
if missing_ui_symbols:
    symbol_font_errors.append("UI symbol font contract does not cover every symbol used by forms/HUD: " + ", ".join(f"U+{value:04X}" for value in missing_ui_symbols))
if symbol_font_errors:
    print("UI SYMBOL FONT VALIDATION FAILED")
    for error in symbol_font_errors:
        print(error)
    sys.exit(1)

