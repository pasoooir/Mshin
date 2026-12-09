extends Node3D

var _road_system_cache: Node
var _expansion_preview_active := false
var _selected_expansion_tile := Vector2i(999, 999)
var is_presentation_ready := false
var _startup_stage_started_msec := 0
signal presentation_ready
var _permanent_highway_centerline := PackedVector3Array()

const CargoShipVisualScript = preload("res://scripts/world/CargoShipVisual.gd")
const CoastalPierScript = preload("res://scripts/world/CoastalPier.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const MeadowLivestockScript = preload("res://scripts/world/MeadowLivestock.gd")
const StylizedFoliageSystemScript = preload("res://scripts/world/StylizedFoliageSystem.gd")
const HighwayLandmarkDistrictScript = preload("res://scripts/world/HighwayLandmarkDistrict.gd")

# Cover the complete mobile pan/zoom envelope with continuous terrain.
# The old 238 x 288 m patch was narrower than the 844x390 overview frustum,
# exposing the clear colour as a hard green void when users zoomed or panned.
const TERRAIN_HALF_DEPTH := 320.0
const TERRAIN_LEFT := -420.0
const TERRAIN_DIVISIONS := 192
# Keep the gateway's downstream terrain flat across at least two low-quality
# terrain cells. The terrain is a coarse triangulated mesh, so a vertex-only
# zero-height boundary can still interpolate a raised triangle over the asphalt.
const TERRAIN_INTERPOLATION_MARGIN := 12.0
const OWNED_PLOT_TERRAIN_BLEND_WIDTH := 3.0
const CITY_HALF_EXTENT := 40
# Ownership tint and parcel borders must remain safely below road asphalt.
const PLOT_FILL_SURFACE_Y: float = 0.012
const PLOT_BORDER_SURFACE_Y: float = 0.020

# Permanent six-lane divided motorway at the city entrance. Keep the access
# opening aligned with the seeded Gateway connector and outside the build grid.
const HIGHWAY_CENTER_X := HighwaySystemScript.HIGHWAY_CENTER_X
const HIGHWAY_LAMP_COUNT := 0
const MEADOW_SHEEP_COUNT := 12
const MEADOW_CATTLE_COUNT := 3
const ENVIRONMENT_SMALL_DETAIL_END := 145.0
const ENVIRONMENT_SMALL_DETAIL_MARGIN := 22.0
const TREE_BELT_DETAIL_END := 420.0
const TREE_BELT_DETAIL_MARGIN := 36.0
const COASTAL_GREEN_PALETTE := [
	Color("#587B43"), Color("#6C8C4C"), Color("#8F9357"),
	Color("#4D7040"), Color("#9A8A58"), Color("#7B8050")
]
const COASTLINE_BASE_X := 110.0
const BEACH_WIDTH := 8.0
const PROMENADE_OFFSET := 12.0
const PALM_COUNT := 24

func _is_low_graphics() -> bool:
	return GraphicsSettingsManager.quality == "low"


func _quality_preset() -> Dictionary:
	return GraphicsSettingsManager.get_quality_preset(GraphicsSettingsManager.quality)


func _ready() -> void:
	# Headless CI validates simulation and placement logic, not GPU geometry.
	# Preserve the stable scene contract with lightweight Node3D markers while
	# skipping all procedural meshes and MultiMesh resources.
	if DisplayServer.get_name() == "headless":
		_add_headless_test_markers()
		_mark_presentation_ready()
		print("[WorldPresentation] Procedural visuals skipped in headless test mode")
		return
	RegionManager.region_changed.connect(_on_region_changed)
	LandExpansionManager.land_changed.connect(_on_land_expansion_changed)
	GraphicsSettingsManager.quality_changed.connect(_on_quality_changed)
	BuildManager.placement_mode_changed.connect(_refresh_build_grid_visibility)
	_road_system_cache = get_parent().get_node_or_null("RoadSystem")
	if is_instance_valid(_road_system_cache) and _road_system_cache.has_signal("road_mode_changed"):
		_road_system_cache.connect("road_mode_changed", Callable(self, "_on_road_mode_changed"))
	_build_environment()
	await _yield_startup_frame("environment")
	_build_terrain()
	await _yield_startup_frame("terrain")
	# Apply the authored ownership textures on first launch as well as after
	# later land changes. Transparent pixels reveal the continuous lawn below.
	_build_plot_ground_texture_layers()
	await _yield_startup_frame("land-ground")
	_build_land_expansion_markers()
	await _yield_startup_frame("land-expansion")
	_build_city_grid()
	await _yield_startup_frame("city-grid")
	_build_coastal_highway()
	await _yield_startup_frame("highway")
	_build_highway_landmark_district()
	await _yield_startup_frame("landmarks")
	_build_sandy_beach()
	await _yield_startup_frame("beach")
	# Keep the playable city visually clear and avoid hundreds of decorative
	# MultiMesh instances on low-end phones. Beach palms remain as coastal landmarks.
	# Retire the isolated timber strip; render a proper surf edge instead.
	_build_shoreline_foam()
	await _yield_startup_frame("shoreline")
	_build_beach_palms()
	_build_shoreline_details()
	await _yield_startup_frame("coastal-details")
	_build_cargo_ship_visual()
	_build_sunlight()
	_refresh_quality_scaled_nature()
	await _yield_startup_frame("foliage")
	_mark_presentation_ready()

func _yield_startup_frame(stage: String) -> void:
	# Record per-stage CPU time so future startup regressions can be attributed
	# to a concrete world subsystem instead of guessing from the total wait.
	var now_msec := Time.get_ticks_msec()
	if _startup_stage_started_msec > 0:
		print("[WorldPresentation] Startup stage %s: %d ms" % [stage, now_msec - _startup_stage_started_msec])
	_startup_stage_started_msec = now_msec
	# Let the renderer present the loading overlay between expensive procedural
	# batches instead of blocking the browser/mobile main thread for the full build.
	await get_tree().process_frame

func _mark_presentation_ready() -> void:
	is_presentation_ready = true
	presentation_ready.emit()

func _build_environment() -> void:
	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.12, 0.34, 0.55)
	sky_material.sky_horizon_color = Color(0.72, 0.84, 0.91)
	sky_material.ground_bottom_color = Color(0.13, 0.19, 0.17)
	sky_material.ground_horizon_color = Color(0.55, 0.63, 0.61)
	_apply_region_climate(sky_material, environment)
	sky_material.sun_angle_max = 18.0
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.68
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.96
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.72, 0.82, 0.82)
	environment.fog_density = 0.00065
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	world_environment.environment = environment
	add_child(world_environment)


func _apply_region_climate(sky_material: ProceduralSkyMaterial, environment: Environment) -> void:
	var climate := str(RegionManager.get_active_region().get("climate", "temperate"))
	match climate:
		"tropical":
			sky_material.sky_top_color = Color("#176A9A")
			sky_material.sky_horizon_color = Color("#A7DCE7")
			sky_material.ground_bottom_color = Color("#285B4B")
			sky_material.ground_horizon_color = Color("#6C9B84")
			environment.fog_light_color = Color("#A9D5D5")
		"arctic":
			sky_material.sky_top_color = Color("#405A79")
			sky_material.sky_horizon_color = Color("#D4E2EB")
			sky_material.ground_bottom_color = Color("#899BA7")
			sky_material.ground_horizon_color = Color("#C0D0D8")
			environment.fog_light_color = Color("#C4D4DF")
		"desert":
			sky_material.sky_top_color = Color("#9A603A")
			sky_material.sky_horizon_color = Color("#F0C88E")
			sky_material.ground_bottom_color = Color("#8B6B43")
			sky_material.ground_horizon_color = Color("#C7A36B")
			environment.fog_light_color = Color("#E6C89D")
		"lush":
			sky_material.sky_top_color = Color("#226A75")
			sky_material.sky_horizon_color = Color("#B7D9A8")
			sky_material.ground_bottom_color = Color("#244C32")
			sky_material.ground_horizon_color = Color("#6E9860")
			environment.fog_light_color = Color("#B9D4AE")
		"mediterranean":
			sky_material.sky_top_color = Color("#3977A5")
			sky_material.sky_horizon_color = Color("#E8D0A3")
			sky_material.ground_bottom_color = Color("#596342")
			sky_material.ground_horizon_color = Color("#A9A078")
			environment.fog_light_color = Color("#D9D0B7")
		"temperate":
			# Pacific coastal climate: clear blue sky, luminous horizon and rich green land.
			sky_material.sky_top_color = Color("#287BB0")
			sky_material.sky_horizon_color = Color("#B8D9D1")
			sky_material.ground_bottom_color = Color("#245A35")
			sky_material.ground_horizon_color = Color("#A4C98D")
			environment.fog_light_color = Color("#C7E5D5")
		_:
			sky_material.sky_top_color = Color("#287BB0")
			sky_material.sky_horizon_color = Color("#B8D9D1")
			sky_material.ground_bottom_color = Color("#315B39")
			sky_material.ground_horizon_color = Color("#83A96F")
			environment.fog_light_color = Color("#C0D8C4")

func _on_region_changed(_region_id: String) -> void:
	refresh_region_appearance()

func refresh_region_appearance() -> void:
	var world_environment := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if is_instance_valid(world_environment) and world_environment.environment != null and world_environment.environment.sky != null:
		var sky_material := world_environment.environment.sky.sky_material as ProceduralSkyMaterial
		if is_instance_valid(sky_material):
			_apply_region_climate(sky_material, world_environment.environment)
	for node_name in ["NaturalTerrain", "MeadowBiomePatches", "CoastalWater", "ShallowWater", "LandExpansionMarkers", "PlotGroundTextureLayers", "BuildablePlotGrid", "RoadPlacementGrid"]:
		var old_node := get_node_or_null(node_name)
		if is_instance_valid(old_node):
			old_node.free()
	_build_terrain()
	_build_plot_ground_texture_layers()
	_build_meadow_biome_overlays()
	_build_land_expansion_markers()
	_build_city_grid()
	_refresh_quality_scaled_nature()


func _on_land_expansion_changed() -> void:
	# Headless UI/gameplay tests intentionally use marker-only world nodes.
	# Never rebuild renderer resources from save/ownership signals in this mode.
	if DisplayServer.get_name() == "headless":
		return
	for node_name in ["NaturalTerrain", "MeadowBiomePatches", "LandExpansionMarkers", "PlotGroundTextureLayers", "BuildablePlotGrid", "RoadPlacementGrid"]:
		var old_node := get_node_or_null(node_name)
		if is_instance_valid(old_node):
			old_node.free()
	# The coastline is immutable across land purchases. Rebuild only the
	# terrain/ownership meshes; keep both expensive water meshes alive.
	_build_terrain(false)
	_build_plot_ground_texture_layers()
	_build_meadow_biome_overlays()
	_build_land_expansion_markers()
	_build_city_grid()
	_refresh_quality_scaled_nature()


func _on_quality_changed(_quality: String, _settings: Dictionary) -> void:
	_refresh_quality_scaled_nature()


func _refresh_quality_scaled_nature() -> void:
	# Rebuild optional natural detail and authored ground-cover tiers. Low uses
	# fewer transparent texture instances; denser mesh foliage stays quality-scaled.
	for node_name in ["TreeRootBases", "TreeContactShadows", "StylizedFoliageSystem", "CoastalMeadowShrubClusters", "ColorfulGrassDetail", "AuthoredGrassTextureCover"]:
		var old_node := get_node_or_null(node_name)
		if is_instance_valid(old_node):
			old_node.free()
	var preset := _quality_preset()
	if float(preset.get("tree_density", 0.0)) > 0.0:
		_build_tree_belts()
	if int(preset.get("shrub_clusters", 0)) > 0:
		_build_shrubland_detail()
	if int(preset.get("grass_instances", 0)) > 0:
		_build_grass_detail()
	_build_authored_grass_texture_cover()


func _build_terrain(rebuild_coastal_water: bool = true) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var divisions := int(_quality_preset().get("terrain_divisions", TERRAIN_DIVISIONS))
	for z_index in range(divisions):
		var z0 := -TERRAIN_HALF_DEPTH + (float(z_index) / divisions) * TERRAIN_HALF_DEPTH * 2.0
		var z1 := -TERRAIN_HALF_DEPTH + (float(z_index + 1) / divisions) * TERRAIN_HALF_DEPTH * 2.0
		var coast0 := _coastline(z0)
		var coast1 := _coastline(z1)
		for x_index in range(divisions):
			var u0 := float(x_index) / divisions
			var u1 := float(x_index + 1) / divisions
			var x00 := lerpf(TERRAIN_LEFT, coast0, u0)
			var x10 := lerpf(TERRAIN_LEFT, coast0, u1)
			var x01 := lerpf(TERRAIN_LEFT, coast1, u0)
			var x11 := lerpf(TERRAIN_LEFT, coast1, u1)
			_add_terrain_vertex(surface, Vector3(x00, 0.0, z0))
			_add_terrain_vertex(surface, Vector3(x01, 0.0, z1))
			_add_terrain_vertex(surface, Vector3(x10, 0.0, z0))
			_add_terrain_vertex(surface, Vector3(x10, 0.0, z0))
			_add_terrain_vertex(surface, Vector3(x01, 0.0, z1))
			_add_terrain_vertex(surface, Vector3(x11, 0.0, z1))
	surface.generate_normals()
	var terrain := MeshInstance3D.new()
	terrain.name = "NaturalTerrain"
	terrain.mesh = surface.commit()
	var terrain_material := _create_natural_ground_material()
	terrain.material_override = terrain_material
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(terrain)
	if not rebuild_coastal_water:
		return

	# Both water bands follow the exact sampled coastline instead of using
	# fixed rectangles. This keeps the beach and sea aligned to the sampled coastline
	# without exposing terrain slivers or burying the shoreline.
	var water := MeshInstance3D.new()
	water.name = "CoastalWater"
	var water_rows := int(_quality_preset().get("water_rows", 180))
	var water_columns := int(_quality_preset().get("water_columns", 48))
	water.mesh = _create_coastal_water_mesh(32.0, 1100.0, water_rows, water_columns, 0.015)
	water.material_override = _create_water_material()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)

	var shallow_water := MeshInstance3D.new()
	shallow_water.name = "ShallowWater"
	shallow_water.mesh = _create_coastal_water_mesh(0.16, 34.0, water_rows, maxi(12, int(water_columns / 2)), 0.008)
	shallow_water.material_override = _create_shallow_water_material()
	shallow_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shallow_water)


func _create_coastal_water_mesh(shore_offset: float, far_edge: float, rows: int, columns: int, water_y: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(rows):
		var z0 := lerpf(-TERRAIN_HALF_DEPTH, TERRAIN_HALF_DEPTH, float(row) / float(rows))
		var z1 := lerpf(-TERRAIN_HALF_DEPTH, TERRAIN_HALF_DEPTH, float(row + 1) / float(rows))
		var coast_x0 := _coastline(z0)
		var coast_x1 := _coastline(z1)
		var near_x0 := coast_x0 + shore_offset
		var near_x1 := coast_x1 + shore_offset
		# Values up to 100 m are coast-relative shallow-water widths; larger values are fixed offshore bounds.
		var far_x0 := coast_x0 + far_edge if far_edge <= 100.0 else far_edge
		var far_x1 := coast_x1 + far_edge if far_edge <= 100.0 else far_edge
		for column in range(columns):
			var u0 := float(column) / float(columns)
			var u1 := float(column + 1) / float(columns)
			var x00 := lerpf(near_x0, far_x0, u0)
			var x10 := lerpf(near_x0, far_x0, u1)
			var x01 := lerpf(near_x1, far_x1, u0)
			var x11 := lerpf(near_x1, far_x1, u1)
			var uv00 := Vector2(u0, float(row) / rows)
			var uv10 := Vector2(u1, float(row) / rows)
			var uv01 := Vector2(u0, float(row + 1) / rows)
			var uv11 := Vector2(u1, float(row + 1) / rows)
			surface.set_uv(uv00)
			surface.add_vertex(Vector3(x00, water_y, z0))
			surface.set_uv(uv01)
			surface.add_vertex(Vector3(x01, water_y, z1))
			surface.set_uv(uv10)
			surface.add_vertex(Vector3(x10, water_y, z0))
			surface.set_uv(uv10)
			surface.add_vertex(Vector3(x10, water_y, z0))
			surface.set_uv(uv01)
			surface.add_vertex(Vector3(x01, water_y, z1))
			surface.set_uv(uv11)
			surface.add_vertex(Vector3(x11, water_y, z1))
	surface.generate_normals()
	return surface.commit()


func _build_sandy_beach() -> void:
	# A dedicated, continuous sand ribbon guarantees a readable beach in the
	# Compatibility renderer even when terrain shader detail is distance-culled.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var z_segments := 128 if _is_low_graphics() else 176
	var x_segments := 5 if _is_low_graphics() else 8
	for row in range(z_segments):
		var z0 := lerpf(-TERRAIN_HALF_DEPTH, TERRAIN_HALF_DEPTH, float(row) / float(z_segments))
		var z1 := lerpf(-TERRAIN_HALF_DEPTH, TERRAIN_HALF_DEPTH, float(row + 1) / float(z_segments))
		var coast0 := _coastline(z0)
		var coast1 := _coastline(z1)
		for column in range(x_segments):
			var u0 := float(column) / float(x_segments)
			var u1 := float(column + 1) / float(x_segments)
			var x00 := lerpf(coast0 - BEACH_WIDTH, coast0 + 0.42, u0)
			var x10 := lerpf(coast0 - BEACH_WIDTH, coast0 + 0.42, u1)
			var x01 := lerpf(coast1 - BEACH_WIDTH, coast1 + 0.42, u0)
			var x11 := lerpf(coast1 - BEACH_WIDTH, coast1 + 0.42, u1)
			var p00 := Vector3(x00, _terrain_height(x00, z0) + 0.045, z0)
			var p10 := Vector3(x10, _terrain_height(x10, z0) + 0.045, z0)
			var p01 := Vector3(x01, _terrain_height(x01, z1) + 0.045, z1)
			var p11 := Vector3(x11, _terrain_height(x11, z1) + 0.045, z1)
			var grain := sin(z0 * 0.31 + u0 * 17.0) * 0.035 + cos(z1 * 0.19 - u1 * 13.0) * 0.025
			var dry_sand := Color(0.79, 0.69, 0.51).lerp(Color(0.91, 0.82, 0.64), 0.5 + grain)
			var wetness0 := smoothstep(0.78, 1.0, u0)
			var wetness1 := smoothstep(0.78, 1.0, u1)
			var c00 := dry_sand.lerp(Color(0.55, 0.52, 0.42), wetness0 * 0.52)
			var c10 := dry_sand.lerp(Color(0.55, 0.52, 0.42), wetness1 * 0.52)
			var c01 := dry_sand.lerp(Color(0.55, 0.52, 0.42), wetness0 * 0.52)
			var c11 := dry_sand.lerp(Color(0.55, 0.52, 0.42), wetness1 * 0.52)
			surface.set_color(c00)
			surface.set_uv(Vector2(u0 * 3.0, float(row) / z_segments * 8.0))
			surface.add_vertex(p00)
			surface.set_color(c01)
			surface.set_uv(Vector2(u0 * 3.0, float(row + 1) / z_segments * 8.0))
			surface.add_vertex(p01)
			surface.set_color(c10)
			surface.set_uv(Vector2(u1 * 3.0, float(row) / z_segments * 8.0))
			surface.add_vertex(p10)
			surface.set_color(c10)
			surface.set_uv(Vector2(u1 * 3.0, float(row) / z_segments * 8.0))
			surface.add_vertex(p10)
			surface.set_color(c01)
			surface.set_uv(Vector2(u0 * 3.0, float(row + 1) / z_segments * 8.0))
			surface.add_vertex(p01)
			surface.set_color(c11)
			surface.set_uv(Vector2(u1 * 3.0, float(row + 1) / z_segments * 8.0))
			surface.add_vertex(p11)
	surface.generate_normals()
	var beach := MeshInstance3D.new()
	beach.name = "ContinuousSandyBeach"
	beach.mesh = surface.commit()
	var beach_shader := Shader.new()
	beach_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
varying vec3 beach_world;
void vertex() {
	beach_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float grain = sin(beach_world.x * 1.31 + beach_world.z * 0.87) * 0.018
		+ cos(beach_world.x * 0.47 - beach_world.z * 1.19) * 0.012;
	float wet = smoothstep(0.80, 1.0, UV.x);
	vec3 dry_sand = vec3(0.70, 0.55, 0.37) + vec3(grain);
	vec3 damp_sand = vec3(0.43, 0.37, 0.27) + vec3(grain * 0.35);
	ALBEDO = mix(dry_sand, damp_sand, wet * 0.78);
	ROUGHNESS = 0.98;
	SPECULAR = 0.06;
}
"""
	var material := ShaderMaterial.new()
	material.shader = beach_shader
	beach.material_override = material
	beach.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beach)


func _build_meadow_biome_overlays() -> void:
	# Broad biome fields are baked into the terrain itself. Retire scattered
	# island overlays: real WebGL captures showed a camouflage-like result.
	return
	# The compatibility renderer can flatten subtle procedural shader variation
	# at the mobile overview distance. Add a single deterministic, vertex-colour
	# patch mesh so meadow/soil/olive fields remain visibly distinct in WebGL.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261122
	var palette: Array[Color] = [
		Color("#8E9568"), Color("#A18C61"), Color("#7E8C5D"),
		Color("#6F8258"), Color("#9A795C"), Color("#B09A6B"),
		Color("#879064")
	]
	var base_edge := Color("#89916D")
	var patch_count := 190
	for patch_index in range(patch_count):
		var center_x := rng.randf_range(-112.0, 88.0)
		var center_z := rng.randf_range(-136.0, 136.0)
		if center_x > _coastline(center_z) - BEACH_WIDTH - 14.0:
			continue
		if _is_permanent_highway_footprint(center_x, center_z) or _is_city_road_footprint(center_x, center_z):
			continue
		var in_starter_city := absf(center_x) < 34.0 and absf(center_z) < 34.0
		var radius_x := rng.randf_range(1.5, 2.8) if in_starter_city else rng.randf_range(5.5, 10.5)
		var radius_z := radius_x * rng.randf_range(0.62, 1.42)
		var rotation := rng.randf_range(0.0, TAU)
		var patch_color: Color = palette[patch_index % palette.size()].lerp(base_edge, 0.12)
		if in_starter_city:
			# Keep future building plots readable: subtle sage and dry-grass
			# islands add texture without looking like prebuilt landscaping.
			patch_color = Color("#829064").lerp(Color("#B09A6B"), rng.randf_range(0.16, 0.48)).lerp(base_edge, 0.24)
		var ring_levels := [0.0, 0.34, 0.68, 1.0]
		var segments := 16
		var ring_points: Array = []
		for ring_value in ring_levels:
			var ring: Array[Vector3] = []
			for segment in range(segments):
				var angle := TAU * float(segment) / float(segments)
				var edge_noise := 1.0 + sin(angle * 2.0 + float(patch_index) * 0.71) * 0.20 + cos(angle * 5.0 - float(patch_index) * 0.37) * 0.14 + sin(angle * 9.0 + float(patch_index) * 0.23) * 0.075 + cos(angle * 13.0 - float(patch_index) * 0.19) * 0.045
				var local_x := cos(angle) * radius_x * float(ring_value) * edge_noise
				var local_z := sin(angle) * radius_z * float(ring_value) * edge_noise
				var rotated_x := local_x * cos(rotation) - local_z * sin(rotation)
				var rotated_z := local_x * sin(rotation) + local_z * cos(rotation)
				var point_x := center_x + rotated_x
				var point_z := center_z + rotated_z
				ring.append(Vector3(point_x, _terrain_height(point_x, point_z) + 0.052, point_z))
			ring_points.append(ring)
		for ring_index in range(ring_levels.size() - 1):
			var inner_ring: Array = ring_points[ring_index]
			var outer_ring: Array = ring_points[ring_index + 1]
			var inner_mix := float(ring_index) / float(ring_levels.size() - 1)
			var outer_mix := float(ring_index + 1) / float(ring_levels.size() - 1)
			for segment in range(segments):
				var next_segment := (segment + 1) % segments
				var angle := TAU * float(segment) / float(segments)
				var tone := 1.0 + sin(float(patch_index) * 0.41 + float(ring_index) * 0.7 + angle * 3.0) * 0.045 + cos(angle * 7.0 - float(patch_index) * 0.37) * 0.025
				var inner_color := (patch_color * tone).lerp(base_edge, inner_mix)
				var outer_color := (patch_color * tone).lerp(base_edge, outer_mix)
				var p00: Vector3 = inner_ring[segment]
				var p01: Vector3 = inner_ring[next_segment]
				var p10: Vector3 = outer_ring[segment]
				var p11: Vector3 = outer_ring[next_segment]
				surface.set_color(inner_color)
				surface.add_vertex(p00)
				surface.set_color(outer_color)
				surface.add_vertex(p10)
				surface.set_color(inner_color)
				surface.add_vertex(p01)
				surface.set_color(inner_color)
				surface.add_vertex(p01)
				surface.set_color(outer_color)
				surface.add_vertex(p10)
				surface.set_color(outer_color)
				surface.add_vertex(p11)
	surface.generate_normals()
	var patches := MeshInstance3D.new()
	patches.name = "MeadowBiomePatches"
	patches.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	patches.material_override = material
	patches.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patches.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(patches)


func _add_terrain_vertex(surface: SurfaceTool, point: Vector3) -> void:
	# A continuous, opaque lawn is the ground substrate. Authored parcel PNGs
	# contain transparent cut-outs and must not be repeated once per parcel:
	# doing so exposes the beige terrain between square texture islands.
	# Keep variation in world space so the grass never forms visible tile seams.
	surface.set_uv(Vector2(point.x * 0.16, point.z * 0.16))
	var coast := _coastline(point.z)
	var macro_field := sin(point.x * 0.019 + point.z * 0.015) * cos(point.z * 0.022 - point.x * 0.017)
	var secondary_field := sin(point.x * 0.043 - point.z * 0.037) * cos(point.z * 0.051 + point.x * 0.029)
	var medium_noise := sin(point.x * 0.19 - point.z * 0.16) * cos(point.z * 0.21 + point.x * 0.13)
	var fine_noise := sin(point.x * 0.73 + point.z * 0.91) * cos(point.z * 0.67 - point.x * 0.58)
	var field_mix := clampf(0.50 + macro_field * 0.43 + secondary_field * 0.07 + medium_noise * 0.035, 0.0, 1.0)
	var meadow_sage := Color("#89966D")
	var healthy_lawn := Color("#638E49")
	var sunlit_grass := Color("#83A95A")
	var sunlit_straw := Color("#B5A071")
	var deep_lawn := Color("#47723D")
	var color := deep_lawn.lerp(healthy_lawn, smoothstep(0.08, 0.68, field_mix))
	color = color.lerp(meadow_sage, smoothstep(0.28, 0.76, field_mix) * 0.22)
	color = color.lerp(sunlit_grass, smoothstep(0.62, 0.94, field_mix) * 0.12)
	color = color.lerp(sunlit_straw, smoothstep(0.88, 0.99, field_mix) * 0.035)
	color = color.lerp(color * (0.94 + fine_noise * 0.06), 0.22)
	var soil_field := sin(point.x * 0.057 + point.z * 0.041) * cos(point.z * 0.073 - point.x * 0.049)
	var biome_soil_mask := smoothstep(0.58, 0.88, soil_field) * (0.68 + smoothstep(-0.1, 0.85, macro_field) * 0.32)
	# Keep soil contribution nearly imperceptible: the lawn remains continuous and opaque.
	color = color.lerp(Color("#987B5D"), biome_soil_mask * 0.012)

	# A soft, noisy coastal transition blends the maintained lawn into the
	# existing continuous sandy ribbon. The transition is world-space, not tiled.
	var shore_distance := coast - point.x
	var shore_noise := sin(point.z * 0.21 + point.x * 0.08) * 0.85 + cos(point.z * 0.09 - point.x * 0.13) * 0.55
	var shore_blend := 1.0 - smoothstep(BEACH_WIDTH - 2.0 + shore_noise, BEACH_WIDTH + 2.0 + shore_noise, shore_distance)
	var coastal_grass := Color("#73945A")
	color = color.lerp(coastal_grass, shore_blend * 0.28)

	var climate := str(RegionManager.get_active_region().get("climate", "temperate"))
	match climate:
		"arctic":
			color = color.lerp(Color("#DCE7EC"), 0.58)
		"desert":
			color = color.lerp(Color("#B58B55"), 0.42)
		"tropical":
			color = color.lerp(Color("#8FB65B"), 0.18)
		"lush":
			color = color.lerp(Color("#7FAE58"), 0.22)
		"mediterranean":
			color = color.lerp(Color("#A1A05D"), 0.20)

	# Roads retain a maintained verge; parcel ownership remains indicated by
	# the dedicated, subtle ownership overlay rather than rectangular turf cards.
	if _is_permanent_highway_footprint(point.x, point.z):
		var verge_variation := 0.5 + 0.5 * sin(point.z * 0.037 + point.x * 0.021)
		color = Color("#587B43").lerp(Color("#789253"), verge_variation * 0.34)

	var terrain_point := point
	terrain_point.y = _terrain_height(point.x, point.z)
	color *= _terrain_vertex_ao(point.x, point.z)
	surface.set_color(color)
	surface.add_vertex(terrain_point)


func _terrain_vertex_ao(x: float, z: float) -> float:
	# Four height samples approximate local cavity darkening without SSAO/SSIL.
	# This is evaluated once while building the terrain mesh, not per frame.
	const SAMPLE_DISTANCE := 1.5
	var center := _terrain_height(x, z)
	var north := _terrain_height(x, z - SAMPLE_DISTANCE)
	var south := _terrain_height(x, z + SAMPLE_DISTANCE)
	var west := _terrain_height(x - SAMPLE_DISTANCE, z)
	var east := _terrain_height(x + SAMPLE_DISTANCE, z)
	var average_neighbour_height := (north + south + west + east) * 0.25
	var cavity := maxf(0.0, average_neighbour_height - center)
	var slope_x := (east - west) / (SAMPLE_DISTANCE * 2.0)
	var slope_z := (south - north) / (SAMPLE_DISTANCE * 2.0)
	var slope := Vector2(slope_x, slope_z).length()
	return clampf(1.0 - cavity * 0.10 - slope * 0.012, 0.86, 1.0)


func _owned_plot_edge_distance(x: float, z: float) -> float:
	# Return the shortest distance to an owned plot edge from an unowned point.
	# Include diagonal neighbors so four-plot corners do not expose tiny terrain
	# spikes. Negative coordinates are handled with floor-based tile mapping.
	var cell := Vector2i(floori(x / BuildManager.GRID_SIZE), floori(z / BuildManager.GRID_SIZE))
	var tile := LandExpansionManager.get_tile_for_cell(cell)
	if LandExpansionManager.is_tile_owned(tile):
		return -1.0
	var plot_world_size := float(LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
	var local_x := fposmod(x, plot_world_size)
	var local_z := fposmod(z, plot_world_size)
	var left_distance := local_x
	var right_distance := plot_world_size - local_x
	var north_distance := local_z
	var south_distance := plot_world_size - local_z
	var blend_width := OWNED_PLOT_TERRAIN_BLEND_WIDTH
	# Most terrain samples are well inside a plot. Avoid allocating a neighbor
	# Array or doing dictionary lookups unless a sample is actually near an edge.
	if left_distance > blend_width and right_distance > blend_width and north_distance > blend_width and south_distance > blend_width:
		return -1.0
	var nearest_distance := INF
	if left_distance <= blend_width:
		if LandExpansionManager.is_tile_owned(tile + Vector2i(-1, 0)):
			nearest_distance = minf(nearest_distance, left_distance)
		if north_distance <= blend_width and LandExpansionManager.is_tile_owned(tile + Vector2i(-1, -1)):
			nearest_distance = minf(nearest_distance, Vector2(left_distance, north_distance).length())
		if south_distance <= blend_width and LandExpansionManager.is_tile_owned(tile + Vector2i(-1, 1)):
			nearest_distance = minf(nearest_distance, Vector2(left_distance, south_distance).length())
	if right_distance <= blend_width:
		if LandExpansionManager.is_tile_owned(tile + Vector2i(1, 0)):
			nearest_distance = minf(nearest_distance, right_distance)
		if north_distance <= blend_width and LandExpansionManager.is_tile_owned(tile + Vector2i(1, -1)):
			nearest_distance = minf(nearest_distance, Vector2(right_distance, north_distance).length())
		if south_distance <= blend_width and LandExpansionManager.is_tile_owned(tile + Vector2i(1, 1)):
			nearest_distance = minf(nearest_distance, Vector2(right_distance, south_distance).length())
	if north_distance <= blend_width and LandExpansionManager.is_tile_owned(tile + Vector2i(0, -1)):
		nearest_distance = minf(nearest_distance, north_distance)
	if south_distance <= blend_width and LandExpansionManager.is_tile_owned(tile + Vector2i(0, 1)):
		nearest_distance = minf(nearest_distance, south_distance)
	if nearest_distance <= blend_width:
		return nearest_distance
	return -1.0


func _is_owned_plot_or_terrain_buffer(x: float, z: float) -> bool:
	if LandExpansionManager.is_world_position_unlocked(Vector3(x, 0.0, z)):
		return true
	return _owned_plot_edge_distance(x, z) >= 0.0


func _terrain_mesh_surface_height(x: float, z: float) -> float:
	# Match the exact coarse terrain triangles used by _build_terrain rather
	# than placing foliage on the unsampled analytic height field. This keeps
	# crossed-card roots seated on the rendered surface at every terrain LOD.
	var divisions := int(_quality_preset().get("terrain_divisions", TERRAIN_DIVISIONS))
	var row_position := clampf((z + TERRAIN_HALF_DEPTH) / (TERRAIN_HALF_DEPTH * 2.0) * float(divisions), 0.0, float(divisions) - 0.0001)
	var row_index := floori(row_position)
	var v := row_position - float(row_index)
	var z0 := -TERRAIN_HALF_DEPTH + (float(row_index) / float(divisions)) * TERRAIN_HALF_DEPTH * 2.0
	var z1 := -TERRAIN_HALF_DEPTH + (float(row_index + 1) / float(divisions)) * TERRAIN_HALF_DEPTH * 2.0
	var coast0 := _coastline(z0)
	var coast1 := _coastline(z1)
	var coast_at_z := lerpf(coast0, coast1, v)
	var u := clampf((x - TERRAIN_LEFT) / maxf(coast_at_z - TERRAIN_LEFT, 0.001), 0.0, 1.0)
	var x00 := lerpf(TERRAIN_LEFT, coast0, 0.0)
	var x10 := lerpf(TERRAIN_LEFT, coast0, 1.0)
	var x01 := lerpf(TERRAIN_LEFT, coast1, 0.0)
	var x11 := lerpf(TERRAIN_LEFT, coast1, 1.0)
	var h00 := _terrain_height(x00, z0)
	var h10 := _terrain_height(x10, z0)
	var h01 := _terrain_height(x01, z1)
	var h11 := _terrain_height(x11, z1)
	if u + v <= 1.0:
		return h00 * (1.0 - u - v) + h01 * v + h10 * u
	return h10 * (1.0 - v) + h01 * (1.0 - u) + h11 * (u + v - 1.0)


func _terrain_height(x: float, z: float) -> float:
	# Every purchased plot is a level construction surface. The transition
	# outside its boundary fades back to the natural terrain over three metres,
	# preventing a hard vertical lip where the coarse terrain mesh samples the
	# owned/unowned cell boundary.
	if LandExpansionManager.is_world_position_unlocked(Vector3(x, 0.0, z)):
		return 0.0
	if _is_permanent_highway_footprint(x, z):
		return 0.0
	var distance_from_city := maxf(absf(x) - 24.0, absf(z) - 24.0)
	var relief_mask := smoothstep(-1.0, 9.0, distance_from_city)
	var broad := sin(x * 0.071 + z * 0.049) * 1.62
	var cross := cos(z * 0.113 - x * 0.087) * 0.82
	var rolling := sin(x * 0.19 - z * 0.16) * cos(z * 0.21 + x * 0.13) * 0.34
	var fine := sin(x * 0.61 + z * 0.47) * 0.13
	var natural_relief := (broad + cross + rolling + fine) * relief_mask
	var beach_fade := smoothstep(0.0, 30.0, _coastline(z) - x)
	var natural_height := natural_relief * beach_fade
	var edge_distance := _owned_plot_edge_distance(x, z)
	if edge_distance >= 0.0:
		natural_height *= smoothstep(0.0, OWNED_PLOT_TERRAIN_BLEND_WIDTH, edge_distance)
	return natural_height

func _coastline(z: float) -> float:
	return COASTLINE_BASE_X + sin(z * 0.032) * 7.0 + sin(z * 0.071) * 3.2 + sin(z * 0.013) * 4.0


func _build_land_expansion_markers() -> void:
	# Keep a subtle ownership tint on the terrain at all times: owned land is
	# brighter, while every unowned expansion parcel is visibly darker. The same
	# batched mesh is reused for the optional expansion preview.
	var available_started_usec := Time.get_ticks_usec()
	var available: Dictionary = {}
	var available_tiles := LandExpansionManager.get_available_expansion_tiles()
	for tile in available_tiles:
		available[tile] = true
	print("[WorldPresentation] Land overlay availability: %d tiles in %d ms" % [available_tiles.size(), int((Time.get_ticks_usec() - available_started_usec) / 1000)])

	var mesh_started_usec := Time.get_ticks_usec()
	var fills := SurfaceTool.new()
	fills.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_LINES)
	var candidate_count := 0
	var rendered_count := 0
	fills.set_normal(Vector3.UP)
	for x in range(LandExpansionManager.EXPANSION_MIN_TILE_X, LandExpansionManager.EXPANSION_MAX_TILE_X + 1):
		for y in range(LandExpansionManager.EXPANSION_MIN_TILE_Y, LandExpansionManager.EXPANSION_MAX_TILE_Y + 1):
			candidate_count += 1
			var tile := Vector2i(x, y)
			if not LandExpansionManager._is_tile_in_bounds(tile) or LandExpansionManager._is_reserved_highway_tile(tile):
				continue
			rendered_count += 1
			var is_owned := LandExpansionManager.is_tile_owned(tile)
			var is_available := available.has(tile) and GameManager.level >= LandExpansionManager.MIN_EXPANSION_LEVEL
			var is_level_locked := available.has(tile) and not is_available
			# Normal city view: owned plots stay naturally bright; locked plots
			# receive a muted deep-green veil (never brown/black). Amber is reserved
			# for the explicit expansion preview and only marks purchasable plots.
			var tint := Color(0.12, 0.24, 0.17, 0.25)
			var border := Color(0.28, 0.43, 0.32, 0.18)
			if is_owned:
				tint = Color(0.78, 0.96, 0.72, 0.075)
				border = Color(0.68, 0.84, 0.60, 0.22)
			if _expansion_preview_active and is_available:
				tint = Color(1.0, 0.69, 0.20, 0.19)
				border = Color(1.0, 0.76, 0.30, 0.92)
			elif _expansion_preview_active and is_level_locked:
				tint = Color(0.30, 0.38, 0.25, 0.30)
				border = Color(0.62, 0.72, 0.51, 0.42)

			var x0 := float(tile.x * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
			var z0 := float(tile.y * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
			var x1 := x0 + float(LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
			var z1 := z0 + float(LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
			# Keep the translucent ownership tint close to the terrain surface.
			# Road tops are at Y=0.08 m; the previous Y=0.052 m overlay sat
			# unnecessarily close to road geometry and could show through at
			# grazing angles / depth precision boundaries.
			var a := Vector3(x0, PLOT_FILL_SURFACE_Y, z0)
			var b := Vector3(x1, PLOT_FILL_SURFACE_Y, z0)
			var c := Vector3(x1, PLOT_FILL_SURFACE_Y, z1)
			var d := Vector3(x0, PLOT_FILL_SURFACE_Y, z1)
			# Avoid per-parcel temporary Arrays: these loops run for every
			# visible expansion tile and otherwise create thousands of short-lived
			# Variant containers during the first frame.
			fills.set_color(tint)
			fills.add_vertex(a)
			fills.add_vertex(b)
			fills.add_vertex(c)
			fills.add_vertex(a)
			fills.add_vertex(c)
			fills.add_vertex(d)

			# Parcel borders also stay below the asphalt top surface (Y=0.08 m).
			var line_a := Vector3(x0, PLOT_BORDER_SURFACE_Y, z0)
			var line_b := Vector3(x1, PLOT_BORDER_SURFACE_Y, z0)
			var line_c := Vector3(x1, PLOT_BORDER_SURFACE_Y, z1)
			var line_d := Vector3(x0, PLOT_BORDER_SURFACE_Y, z1)
			lines.set_color(border)
			lines.add_vertex(line_a)
			lines.add_vertex(line_b)
			lines.add_vertex(line_b)
			lines.add_vertex(line_c)
			lines.add_vertex(line_c)
			lines.add_vertex(line_d)
			lines.add_vertex(line_d)
			lines.add_vertex(line_a)
	print("[WorldPresentation] Land overlay mesh: %d/%d parcels, build %d ms" % [rendered_count, candidate_count, int((Time.get_ticks_usec() - mesh_started_usec) / 1000)])

	var commit_started_usec := Time.get_ticks_usec()
	var marker_root := Node3D.new()
	marker_root.name = "LandExpansionMarkers"
	var fill_instance := MeshInstance3D.new()
	fill_instance.name = "PlotOwnershipOverlay"
	fill_instance.mesh = fills.commit()
	var fill_material := StandardMaterial3D.new()
	fill_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fill_material.vertex_color_use_as_albedo = true
	fill_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fill_material.no_depth_test = false
	fill_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	fill_instance.material_override = fill_material
	fill_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker_root.add_child(fill_instance)

	var border_instance := MeshInstance3D.new()
	border_instance.name = "PlotOwnershipBorders"
	border_instance.mesh = lines.commit()
	var border_material := StandardMaterial3D.new()
	border_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	border_material.vertex_color_use_as_albedo = true
	border_material.no_depth_test = false
	border_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	border_instance.material_override = border_material
	border_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker_root.add_child(border_instance)
	marker_root.visible = true
	add_child(marker_root)
	print("[WorldPresentation] Land overlay commit and attach: %d ms" % int((Time.get_ticks_usec() - commit_started_usec) / 1000))

func set_expansion_preview_visible(active: bool) -> void:
	# UI tests may open the expansion panel under the dummy renderer. Keep the
	# preview state inert there; _ready() deliberately creates marker-only nodes.
	if DisplayServer.get_name() == "headless":
		_expansion_preview_active = active
		return
	if _expansion_preview_active == active:
		return
	_expansion_preview_active = active
	var marker := get_node_or_null("LandExpansionMarkers")
	if is_instance_valid(marker):
		marker.free()
	_build_land_expansion_markers()


func set_selected_expansion_tile(tile: Vector2i) -> void:
	_selected_expansion_tile = tile
	if DisplayServer.get_name() == "headless":
		return
	var previous := get_node_or_null("SelectedExpansionPlot")
	if is_instance_valid(previous):
		# Remove synchronously so rapid taps cannot leave duplicate nodes with
		# the same name or a stale outline for the previously selected parcel.
		previous.free()
	if tile == Vector2i(999, 999) or not LandExpansionManager._is_tile_in_bounds(tile) or LandExpansionManager.is_tile_owned(tile):
		return
	var x0 := float(tile.x * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
	var z0 := float(tile.y * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
	var extent := float(LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
	var selected := Node3D.new()
	selected.name = "SelectedExpansionPlot"
	var fill := MeshInstance3D.new()
	fill.name = "SelectedPlotTint"
	var quad := QuadMesh.new()
	quad.size = Vector2(extent, extent)
	fill.mesh = quad
	fill.rotation_degrees.x = -90.0
	fill.position = Vector3(x0 + extent * 0.5, PLOT_FILL_SURFACE_Y + 0.035, z0 + extent * 0.5)
	var tint := StandardMaterial3D.new()
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.albedo_color = Color(0.10, 0.76, 1.0, 0.34)
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.no_depth_test = true
	tint.cull_mode = BaseMaterial3D.CULL_DISABLED
	fill.material_override = tint
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	selected.add_child(fill)
	# Use raised, thick box edges instead of one-pixel GL line primitives.
	# Thin lines disappear at mobile zoom levels and can be missed on GL Compatibility.
	var outline := Node3D.new()
	outline.name = "SelectedPlotOutline"
	var outline_material := StandardMaterial3D.new()
	outline_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outline_material.albedo_color = Color(0.18, 0.92, 1.0, 1.0)
	outline_material.no_depth_test = true
	var edge_height := 0.16
	var edge_width := 0.24
	var edge_y := PLOT_BORDER_SURFACE_Y + edge_height * 0.5 + 0.04
	var edge_specs := [
		{"size": Vector3(extent + edge_width, edge_height, edge_width), "position": Vector3(x0 + extent * 0.5, edge_y, z0)},
		{"size": Vector3(extent + edge_width, edge_height, edge_width), "position": Vector3(x0 + extent * 0.5, edge_y, z0 + extent)},
		{"size": Vector3(edge_width, edge_height, extent + edge_width), "position": Vector3(x0, edge_y, z0 + extent * 0.5)},
		{"size": Vector3(edge_width, edge_height, extent + edge_width), "position": Vector3(x0 + extent, edge_y, z0 + extent * 0.5)}
	]
	for edge_index in range(edge_specs.size()):
		var edge := MeshInstance3D.new()
		edge.name = "SelectedPlotEdge_%d" % edge_index
		var edge_mesh := BoxMesh.new()
		var edge_spec: Dictionary = edge_specs[edge_index]
		edge_mesh.size = edge_spec["size"]
		edge.mesh = edge_mesh
		edge.position = edge_spec["position"]
		edge.material_override = outline_material
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		outline.add_child(edge)
	selected.add_child(outline)
	add_child(selected)

func _build_city_grid() -> void:
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_LINES)
	var road_lines := SurfaceTool.new()
	road_lines.begin(Mesh.PRIMITIVE_LINES)
	for tile in LandExpansionManager.get_owned_tiles():
		var x0 := float(tile.x * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
		var z0 := float(tile.y * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
		var x1 := x0 + float(LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
		var z1 := z0 + float(LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
		for cell_step in range(0, LandExpansionManager.TILE_CELLS + 1, 4):
			var x := x0 + float(cell_step) * BuildManager.GRID_SIZE
			var z := z0 + float(cell_step) * BuildManager.GRID_SIZE
			lines.set_color(Color(0.57, 0.70, 0.55, 0.17))
			lines.add_vertex(Vector3(x, 0.035, z0))
			lines.add_vertex(Vector3(x, 0.035, z1))
			lines.add_vertex(Vector3(x0, 0.035, z))
			lines.add_vertex(Vector3(x1, 0.035, z))
		# Road placement uses the actual 2 m road cell size (one half-width
		# of the standard 2x2-cell starter home), not the coarser 8 m plot grid.
		for cell_step in range(0, LandExpansionManager.TILE_CELLS + 1):
			var road_x := x0 + float(cell_step) * BuildManager.GRID_SIZE
			var road_z := z0 + float(cell_step) * BuildManager.GRID_SIZE
			road_lines.set_color(Color(0.88, 0.92, 0.82, 0.30))
			road_lines.add_vertex(Vector3(road_x, 0.041, z0))
			road_lines.add_vertex(Vector3(road_x, 0.041, z1))
			road_lines.add_vertex(Vector3(x0, 0.041, road_z))
			road_lines.add_vertex(Vector3(x1, 0.041, road_z))
	var grid_material := StandardMaterial3D.new()
	grid_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_material.vertex_color_use_as_albedo = true
	grid_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grid_material.no_depth_test = false
	var grid_instance := MeshInstance3D.new()
	grid_instance.name = "BuildablePlotGrid"
	grid_instance.mesh = lines.commit()
	grid_instance.material_override = grid_material
	add_child(grid_instance)
	var road_grid_instance := MeshInstance3D.new()
	road_grid_instance.name = "RoadPlacementGrid"
	road_grid_instance.mesh = road_lines.commit()
	road_grid_instance.material_override = grid_material
	add_child(road_grid_instance)
	_refresh_build_grid_visibility()


func _on_road_mode_changed(_active: bool) -> void:
	_refresh_build_grid_visibility()


func _refresh_build_grid_visibility(_active: bool = false) -> void:
	var grid_instance := get_node_or_null("BuildablePlotGrid")
	var road_grid_instance := get_node_or_null("RoadPlacementGrid")
	var road_mode := is_instance_valid(_road_system_cache) and bool(_road_system_cache.get("is_road_mode"))
	if is_instance_valid(grid_instance):
		grid_instance.visible = _is_build_overlay_active() and not road_mode
	if is_instance_valid(road_grid_instance):
		road_grid_instance.visible = road_mode


func _is_build_overlay_active() -> bool:
	if BuildManager.is_placing:
		return true
	if not is_instance_valid(_road_system_cache):
		return false
	return bool(_road_system_cache.get("is_road_mode")) or bool(_road_system_cache.get("is_road_upgrade_mode"))


func _build_highway_landmark_district() -> void:
	# Reuse locally authored LA showcase tower archetypes in a permanent 3D campus.
	HighwayLandmarkDistrictScript.build(self)


func _build_coastal_highway() -> void:
	# The modular highway owns its meshes. RoadSystem retains ownership of the
	# seeded Gateway tile and only exposes its western visual connection.
	if get_node_or_null("CoastalHighway") != null:
		return
	HighwaySystemScript.build(self, _create_asphalt_material(), _road_system_cache)



func _make_world_multimesh(node_name: String, mesh: Mesh, positions: Array[Vector3], material: Material) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = positions.size()
	for index in range(positions.size()):
		multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY, positions[index]))
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	instance.material_override = material
	return instance



func _add_sidewalk_segment(center_z: float, length_z: float) -> void:
	var sidewalk := MeshInstance3D.new()
	sidewalk.name = "RoadsideSidewalk"
	var sidewalk_mesh := BoxMesh.new()
	sidewalk_mesh.size = Vector3(1.05, 0.12, length_z)
	sidewalk.mesh = sidewalk_mesh
	sidewalk.position = Vector3(-42.92, 0.075, center_z)
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.57, 0.59, 0.56)
	concrete.roughness = 1.0
	sidewalk.material_override = concrete
	add_child(sidewalk)

	var curb := MeshInstance3D.new()
	curb.name = "RoadsideCurb"
	var curb_mesh := BoxMesh.new()
	curb_mesh.size = Vector3(0.18, 0.20, length_z)
	curb.mesh = curb_mesh
	curb.position = Vector3(-43.53, 0.12, center_z)
	var curb_material := StandardMaterial3D.new()
	curb_material.albedo_color = Color(0.73, 0.75, 0.70)
	curb_material.roughness = 0.95
	curb.material_override = curb_material
	add_child(curb)

func _add_road_marking(position: Vector3, size: Vector3, color: Color) -> void:
	var marking := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	marking.mesh = mesh
	marking.position = position
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marking.material_override = material
	add_child(marking)

func _is_natural_detail_position_allowed(x: float, z: float, coast_clearance: float = 8.0) -> bool:
	var cell := Vector2i(floori(x / BuildManager.GRID_SIZE), floori(z / BuildManager.GRID_SIZE))
	if not LandExpansionManager.is_cell_inside_coastal_build_boundary(cell):
		return false
	if _is_owned_plot_or_terrain_buffer(x, z):
		return false
	if _is_permanent_highway_footprint(x, z) or _is_city_road_footprint(x, z):
		return false
	return x <= _coastline(z) - BEACH_WIDTH - coast_clearance


func _build_tree_belts() -> void:
	var positions: Array[Vector3] = []
	for x in [-84.0, -76.0, -62.0, -48.0, -30.0, -14.0, 8.0, 26.0, 42.0]:
		var south_z := -68.0 + sin(x * 0.1) * 4.0
		if _is_natural_detail_position_allowed(x, south_z):
			positions.append(Vector3(x, _terrain_height(x, south_z), south_z))
		var north_x: float = float(x) + 3.0
		var north_z := 68.0 + cos(x * 0.12) * 4.0
		if _is_natural_detail_position_allowed(north_x, north_z):
			positions.append(Vector3(north_x, _terrain_height(north_x, north_z), north_z))
	for z in [-78.0, -56.0, -34.0, 28.0, 52.0, 76.0]:
		var west_x := -78.0 + sin(z * 0.7) * 3.0
		if _is_natural_detail_position_allowed(west_x, z):
			positions.append(Vector3(west_x, _terrain_height(west_x, z), z))
		var east_x := 43.0 + sin(z * 0.08) * 2.0
		if _is_natural_detail_position_allowed(east_x, z):
			positions.append(Vector3(east_x, _terrain_height(east_x, z), z))
	# Extra irregular gum trees create a broken, natural edge rather than a fence-like row.
	for index in range(20):
		var x := -74.0 + fposmod(float(index) * 17.3, 116.0)
		var z := -58.0 + fposmod(float(index) * 29.1, 116.0)
		if not _is_natural_detail_position_allowed(x, z):
			continue
		positions.append(Vector3(x, _terrain_height(x, z), z))
	# A broader landscaped urban greenbelt replaces the old sparse rural fringe.
	# Keep all foliage outside owned plots and away from roads and the beach.
	for index in range(216):
		var x := -116.0 + fposmod(float(index) * 29.17, 188.0)
		var z := -86.0 + fposmod(float(index) * 43.71, 172.0)
		if _is_owned_plot_or_terrain_buffer(x, z):
			continue
		if _is_permanent_highway_footprint(x, z) or x > _coastline(z) - BEACH_WIDTH - 8.0:
			continue
		if _is_city_road_footprint(x, z):
			continue
		positions.append(Vector3(x, _terrain_height(x, z), z))
	# Irregular woodland groves with open gaps between them, not a perimeter fence.
	var grove_centers := [Vector2(-94.0, -112.0), Vector2(-28.0, -112.0), Vector2(54.0, -108.0), Vector2(-92.0, 112.0), Vector2(-18.0, 108.0), Vector2(62.0, 104.0)]
	for grove_index in range(grove_centers.size()):
		var center: Vector2 = grove_centers[grove_index]
		for tree_index in range(30):
			var angle := float(tree_index) * 2.399963 + float(grove_index) * 0.73
			var radius := 5.0 + sqrt(float(tree_index) / 30.0) * 23.0
			var x := center.x + cos(angle) * radius
			var z := center.y + sin(angle) * radius * 0.82
			var point := Vector3(x, 0.0, z)
			if _is_owned_plot_or_terrain_buffer(x, z) or _is_permanent_highway_footprint(x, z):
				continue
			if x > _coastline(z) - BEACH_WIDTH - 10.0 or _is_city_road_footprint(x, z):
				continue
			positions.append(Vector3(x, _terrain_height(x, z), z))


	# Dense secondary woodland layer fills the large empty lawn between the
	# perimeter belts and the starter-city boundary. Deterministic low-discrepancy
	# placement avoids clumps while preserving clear roads, beach and owned plots.
	for index in range(420):
		var x := -118.0 + fposmod(float(index) * 31.73, 194.0)
		var z := -132.0 + fposmod(float(index) * 47.91, 264.0)
		if absf(x) < 29.0 and absf(z) < 29.0:
			continue
		if _is_permanent_highway_footprint(x, z):
			continue
		if x > _coastline(z) - BEACH_WIDTH - 12.0:
			continue
		if _is_city_road_footprint(x, z):
			continue
		var candidate := Vector3(x, 0.0, z)
		if _is_owned_plot_or_terrain_buffer(x, z):
			continue
		positions.append(Vector3(x, _terrain_height(x, z), z))

	var tree_density := clampf(float(_quality_preset().get("tree_density", 1.0)), 0.1, 1.0)
	if tree_density < 0.999:
		var reduced_positions: Array[Vector3] = []
		for index in range(positions.size()):
			var sample := fposmod(float(index) * 0.61803398875, 1.0)
			if sample < tree_density:
				reduced_positions.append(positions[index])
		positions = reduced_positions

	var root_mesh := CylinderMesh.new()
	root_mesh.top_radius = 0.24
	root_mesh.bottom_radius = 0.34
	root_mesh.height = 0.16
	var bark_material := StandardMaterial3D.new()
	bark_material.vertex_color_use_as_albedo = true
	bark_material.albedo_texture = _create_bark_texture()
	bark_material.roughness = 1.0
	root_mesh.material = bark_material
	# Keep roots and contact shadows as single inexpensive batches. Trunks are
	# generated inside the foliage renderer so each one shares the exact seeded
	# species scale and crown height used by its corresponding canopy.
	if not _is_low_graphics():
		var tree_shadows := _create_tree_shadow_multimesh(positions)
		add_child(tree_shadows)
	var roots := _create_tree_multimesh("TreeRootBases", root_mesh, positions, 0.08)

	var foliage_system := StylizedFoliageSystemScript.new()
	foliage_system.name = "StylizedFoliageSystem"
	foliage_system.configure_tree_positions(positions, 2026, bark_material.albedo_texture, _is_low_graphics())
	add_child(foliage_system)
	add_child(roots)


func _create_branched_tree_trunk_mesh(bark_material: Material) -> ArrayMesh:
	# One reusable low-poly trunk mesh with four tapered primary branches.
	# Branches are merged into the same surface to avoid extra draw calls.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(bark_material)

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.13
	trunk.bottom_radius = 0.25
	trunk.height = 2.8
	trunk.radial_segments = 8
	surface.append_from(trunk, 0, Transform3D.IDENTITY)

	for branch_index in range(4):
		var yaw := TAU * float(branch_index) / 4.0 + 0.28
		var branch := CylinderMesh.new()
		branch.top_radius = 0.045
		branch.bottom_radius = 0.095
		branch.height = 1.25
		branch.radial_segments = 6
		var tilt := deg_to_rad(31.0 + float(branch_index % 2) * 7.0)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3(0.0, 0.0, 1.0), tilt)
		var origin := Vector3(cos(yaw) * 0.20, 0.82 + float(branch_index % 2) * 0.25, sin(yaw) * 0.20)
		surface.append_from(branch, 0, Transform3D(basis, origin))

	return surface.commit()


func _create_conifer_canopy_mesh() -> ArrayMesh:
	# Three overlapping tapered tiers create a readable evergreen silhouette.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tier in range(3):
		var cone := CylinderMesh.new()
		cone.top_radius = 0.035
		cone.bottom_radius = 1.0 - float(tier) * 0.16
		cone.height = 1.65
		cone.radial_segments = 10
		cone.rings = 3
		var scale := Vector3(1.0 - float(tier) * 0.17, 1.0, 1.0 - float(tier) * 0.17)
		var offset := Vector3(0.0, -0.42 + float(tier) * 0.66, 0.0)
		surface.append_from(cone, 0, Transform3D(Basis.IDENTITY.scaled(scale), offset))
	return surface.commit()


func _create_umbrella_canopy_mesh() -> ArrayMesh:
	# Broad flattened crown with offset lobes, visually distinct from the round gum tree.
	var lobe := SphereMesh.new()
	lobe.radius = 1.0
	lobe.height = 1.25
	lobe.radial_segments = 14
	lobe.rings = 8
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lobes := [
		[Vector3(0.0, 0.0, 0.0), Vector3(1.25, 0.68, 1.12)],
		[Vector3(-0.78, -0.12, 0.02), Vector3(0.78, 0.58, 0.78)],
		[Vector3(0.76, -0.10, 0.04), Vector3(0.82, 0.62, 0.76)],
		[Vector3(0.02, -0.08, -0.76), Vector3(0.84, 0.60, 0.78)],
		[Vector3(-0.02, -0.06, 0.74), Vector3(0.82, 0.58, 0.78)]
	]
	for lobe_data in lobes:
		var offset: Vector3 = lobe_data[0]
		var scale: Vector3 = lobe_data[1]
		surface.append_from(lobe, 0, Transform3D(Basis.IDENTITY.scaled(scale), offset))
	return surface.commit()

func _create_clustered_canopy_mesh() -> ArrayMesh:
	# Low-poly ellipsoids intersect deliberately to form a single coherent
	# broadleaf crown. The mesh is authored once and instanced across the belt.
	var lobe := SphereMesh.new()
	lobe.radius = 1.0
	lobe.height = 1.9
	lobe.radial_segments = 16
	lobe.rings = 10
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lobes := [
		[Vector3(0.0, 0.0, 0.0), Vector3(1.00, 0.82, 0.92)],
		[Vector3(-0.68, -0.12, 0.02), Vector3(0.72, 0.70, 0.78)],
		[Vector3(0.66, -0.08, 0.08), Vector3(0.76, 0.72, 0.82)],
		[Vector3(0.02, 0.12, -0.66), Vector3(0.78, 0.74, 0.70)],
		[Vector3(-0.04, 0.18, 0.64), Vector3(0.76, 0.76, 0.72)],
		[Vector3(0.02, 0.68, -0.02), Vector3(0.66, 0.72, 0.66)]
	]
	for lobe_data in lobes:
		var offset: Vector3 = lobe_data[0]
		var scale: Vector3 = lobe_data[1]
		var transform := Transform3D(Basis.IDENTITY.scaled(scale), offset)
		surface.append_from(lobe, 0, transform)
	return surface.commit()


func _tree_instance_transform(index: int, position: Vector3, height_offset: float) -> Transform3D:
	# Gentle individual lean, variable trunk/crown proportions and asymmetry.
	var scale := 1.35 + float((index * 7) % 7) * 0.105
	var width_variation := 0.82 + float((index * 3) % 6) * 0.085
	var height_variation := 0.82 + float((index * 7) % 6) * 0.105
	var depth_variation := 0.78 + float((index * 11) % 6) * 0.10
	var yaw := float((index * 37) % 360) * PI / 180.0
	var lean := deg_to_rad(-9.0 + float((index * 13) % 19))
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3(0.0, 0.0, 1.0), lean)
	basis = basis.scaled(Vector3(scale * width_variation, scale * height_variation, scale * depth_variation))
	var origin := position + Vector3(0.0, height_offset * scale * height_variation, 0.0)
	return Transform3D(basis, origin)

func _create_tree_multimesh(node_name: String, mesh: Mesh, positions: Array[Vector3], height_offset: float) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.use_colors = true
	multimesh.instance_count = positions.size()
	var trunk_palette: Array[Color] = [
		Color(0.43, 0.27, 0.16), Color(0.52, 0.34, 0.21),
		Color(0.36, 0.23, 0.15), Color(0.58, 0.39, 0.25)
	]
	var root_palette: Array[Color] = [
		Color(0.42, 0.29, 0.19), Color(0.50, 0.35, 0.23),
		Color(0.36, 0.25, 0.17), Color(0.55, 0.39, 0.26)
	]
	var foliage_palette: Array[Color] = [
		Color(0.39, 0.59, 0.43), Color(0.47, 0.64, 0.49),
		Color(0.55, 0.66, 0.48), Color(0.31, 0.52, 0.43),
		Color(0.62, 0.70, 0.54), Color(0.42, 0.57, 0.45)
	]
	for index in range(positions.size()):
		multimesh.set_instance_transform(index, _tree_instance_transform(index, positions[index], height_offset))
		if node_name == "TreeCanopies":
			multimesh.set_instance_color(index, foliage_palette[index % foliage_palette.size()])
		elif node_name == "TreeTrunks":
			multimesh.set_instance_color(index, trunk_palette[index % trunk_palette.size()])
		else:
			multimesh.set_instance_color(index, root_palette[index % root_palette.size()])
	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	# The tree belt already has one batched, soft contact-shadow pass. Rendering
	# every root/trunk/canopy into the directional shadow map multiplies shadow
	# caster work without a visible quality gain at the camera's normal distance.
	# Keep the detailed geometry and its baked-style contact shadows; skip only
	# the three redundant real-time shadow-caster batches.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = TREE_BELT_DETAIL_END
	instance.visibility_range_end_margin = TREE_BELT_DETAIL_MARGIN
	instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return instance


func _create_tree_shadow_multimesh(positions: Array[Vector3]) -> MultiMeshInstance3D:
	# One batched radial alpha mesh gives each tree a soft, stable contact shadow.
	# It is deliberately unlit and does not cast shadows, so the mobile cost is one draw.
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var p := Vector2((float(x) + 0.5) / 63.0 * 2.0 - 1.0, (float(y) + 0.5) / 63.0 * 2.0 - 1.0)
			var radius := p.length()
			var alpha := 0.0
			if radius < 1.0:
				alpha = pow(1.0 - radius * radius, 2.2) * 0.62
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	var shadow_texture := ImageTexture.create_from_image(image)
	var shadow_material := StandardMaterial3D.new()
	shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shadow_material.albedo_color = Color(0.13, 0.105, 0.075, 0.34)
	shadow_material.albedo_texture = shadow_texture
	shadow_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	shadow_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	shadow_material.no_depth_test = false
	shadow_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	var shadow_mesh := PlaneMesh.new()
	shadow_mesh.size = Vector2(3.8, 2.8)
	shadow_mesh.material = shadow_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = shadow_mesh
	multimesh.instance_count = positions.size()
	for index in range(positions.size()):
		var scale := 0.82 + float((index * 7) % 5) * 0.09
		var basis := Basis.IDENTITY.scaled(Vector3(scale, scale, scale))
		multimesh.set_instance_transform(index, Transform3D(basis, positions[index] + Vector3(0.0, 0.018, 0.0)))
	var shadows := MultiMeshInstance3D.new()
	shadows.name = "TreeContactShadows"
	shadows.multimesh = multimesh
	shadows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadows.visibility_range_end = TREE_BELT_DETAIL_END
	shadows.visibility_range_end_margin = TREE_BELT_DETAIL_MARGIN
	shadows.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return shadows


func _create_bark_texture() -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var grain := fposmod(sin(float(x) * 12.9898 + float(y) * 78.233) * 43758.5453, 1.0)
			var ridge := 0.5 + 0.5 * sin(float(x) * 0.82 + sin(float(y) * 0.19) * 1.4)
			var shade := clampf(0.70 + ridge * 0.20 + grain * 0.10, 0.0, 1.0)
			image.set_pixel(x, y, Color(shade, shade, shade, 1.0))
	return ImageTexture.create_from_image(image)


func _create_foliage_texture() -> Texture2D:
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in range(64):
		for x in range(64):
			var broad := sin(float(x) * 0.31 + float(y) * 0.17) * cos(float(y) * 0.27 - float(x) * 0.13)
			var fine := fposmod(sin(float(x) * 91.7 + float(y) * 37.3) * 19341.7, 1.0)
			var shade := clampf(0.76 + broad * 0.12 + fine * 0.12, 0.0, 1.0)
			image.set_pixel(x, y, Color(shade, shade, shade, 1.0))
	return ImageTexture.create_from_image(image)


# Procedural textures are generated locally at startup: no CDN, external asset or runtime download.
func _create_grass_texture() -> Texture2D:
	# Subtle green/olive mottling and sparse dry-grass flecks modulate the
	# vertex palette. This is a small local tile, not a flat green overlay.
	const TEXTURE_SIZE := 128
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(TEXTURE_SIZE):
		var angle_y := TAU * float(y) / float(TEXTURE_SIZE)
		for x in range(TEXTURE_SIZE):
			var angle_x := TAU * float(x) / float(TEXTURE_SIZE)
			var broad := sin(angle_x * 2.0 + cos(angle_y * 3.0)) * cos(angle_y * 2.0 - sin(angle_x * 3.0))
			var fine := sin(angle_x * 31.0 + angle_y * 23.0) * 0.5 + cos(angle_x * 43.0 - angle_y * 37.0) * 0.5
			var speckle := sin(angle_x * 79.0 + cos(angle_y * 67.0)) * cos(angle_y * 71.0 - sin(angle_x * 83.0))
			var value := clampf(0.66 + broad * 0.10 + fine * 0.055, 0.42, 0.82)
			var green := clampf(value * 1.16 + 0.035, 0.0, 1.0)
			var blue := clampf(value * 0.72, 0.0, 1.0)
			var texel := Color(value * 0.88, green, blue, 1.0)
			if speckle > 0.975:
				texel = texel.lerp(Color("#B0A16A"), 0.18)
			image.set_pixel(x, y, texel)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)



func _create_ground_detail_texture() -> Texture2D:
	# Fine-scale soil/grass grain adds close-camera surface detail without
	# replacing the large, continuous biome colors baked into terrain vertices.
	# A near-neutral tile modulates the palette instead of tinting it green.
	const TEXTURE_SIZE := 128
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(TEXTURE_SIZE):
		var angle_y := TAU * float(y) / float(TEXTURE_SIZE)
		for x in range(TEXTURE_SIZE):
			var angle_x := TAU * float(x) / float(TEXTURE_SIZE)
			var broad := sin(angle_x * 2.0 + cos(angle_y * 3.0)) * cos(angle_y * 2.0 - sin(angle_x * 3.0))
			var fine := sin(angle_x * 29.0 + angle_y * 37.0) * 0.5 + cos(angle_x * 47.0 - angle_y * 31.0) * 0.5
			var grain := fposmod(sin(float(x) * 127.1 + float(y) * 311.7) * 43758.5453, 1.0)
			var value := clampf(0.965 + broad * 0.025 + fine * 0.018 + (grain - 0.5) * 0.012, 0.91, 1.0)
			var texel := Color(value, value, value, 1.0)
			if grain > 0.994:
				texel = texel.lerp(Color(0.98, 0.93, 0.80, 1.0), 0.10)
			image.set_pixel(x, y, texel)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _create_natural_ground_material() -> StandardMaterial3D:
	# Use authored biome vertex colors plus a restrained local detail tile.
	# Compatibility/WebGL previously rendered the procedural terrain shader as
	# a dark green carpet on mobile GPUs; this deterministic material preserves
	# the intended palette while restoring visible grass/soil grain up close.
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.albedo_color = Color.WHITE
	material.albedo_texture = _create_ground_detail_texture()
	material.roughness = 0.98
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return material


func _create_sand_texture() -> Texture2D:
	const TEXTURE_SIZE := 256
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(TEXTURE_SIZE):
		var angle_y := TAU * float(y) / float(TEXTURE_SIZE)
		for x in range(TEXTURE_SIZE):
			var angle_x := TAU * float(x) / float(TEXTURE_SIZE)
			# Periodic multi-scale grain keeps the fallback seamless at tile edges.
			var dune := sin(angle_x * 2.0 + cos(angle_y * 3.0)) * 0.5 + cos(angle_y * 2.0 - sin(angle_x * 3.0)) * 0.5
			var grain := sin(angle_x * 31.0 + angle_y * 23.0) * 0.5 + cos(angle_x * 43.0 - angle_y * 37.0) * 0.5
			var fine := sin(angle_x * 79.0 + cos(angle_y * 67.0)) * cos(angle_y * 71.0 - sin(angle_x * 83.0))
			var value := clampf(0.68 + dune * 0.055 + grain * 0.035 + fine * 0.018, 0.54, 0.82)
			image.set_pixel(x, y, Color(value * 1.0, value * 0.91, value * 0.73, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _create_asphalt_material() -> StandardMaterial3D:
	# Medium charcoal-gray asphalt with several scales of aggregate grain.
	# Periodic noise layers keep the texture seamless across the long motorway.
	const TEXTURE_SIZE := 256
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var heights := PackedFloat32Array()
	heights.resize(TEXTURE_SIZE * TEXTURE_SIZE)
	for y in range(TEXTURE_SIZE):
		var angle_y := TAU * float(y) / float(TEXTURE_SIZE)
		for x in range(TEXTURE_SIZE):
			var angle_x := TAU * float(x) / float(TEXTURE_SIZE)
			var broad := sin(angle_x * 2.0 + cos(angle_y * 3.0)) * 0.55 + cos(angle_y * 2.0 - sin(angle_x * 3.0)) * 0.45
			var medium := sin(angle_x * 7.0 + angle_y * 5.0) * 0.5 + cos(angle_x * 11.0 - angle_y * 9.0) * 0.5
			var grain := sin(angle_x * 37.0 + angle_y * 29.0) * 0.5 + cos(angle_x * 53.0 - angle_y * 47.0) * 0.5
			var fine_grain := sin(angle_x * 83.0 + angle_y * 71.0) * 0.5 + cos(angle_x * 97.0 - angle_y * 89.0) * 0.5
			var aggregate_signal := sin(angle_x * 61.0 + cos(angle_y * 73.0)) * cos(angle_y * 67.0 - sin(angle_x * 59.0))
			var aggregate := 0.018 if aggregate_signal > 0.985 else (-0.018 if aggregate_signal < -0.985 else 0.0)
			var height_value := clampf(0.235 + broad * 0.032 + medium * 0.018 + grain * 0.009 + fine_grain * 0.004 + aggregate, 0.12, 0.34)
			heights[y * TEXTURE_SIZE + x] = height_value
			image.set_pixel(x, y, Color(height_value * 0.92, height_value * 0.96, height_value * 1.02, 1.0))
	var normal_image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(TEXTURE_SIZE):
		for x in range(TEXTURE_SIZE):
			var left := heights[y * TEXTURE_SIZE + posmod(x - 1, TEXTURE_SIZE)]
			var right := heights[y * TEXTURE_SIZE + posmod(x + 1, TEXTURE_SIZE)]
			var up := heights[posmod(y - 1, TEXTURE_SIZE) * TEXTURE_SIZE + x]
			var down := heights[posmod(y + 1, TEXTURE_SIZE) * TEXTURE_SIZE + x]
			var dx := (right - left) * 4.0
			var dy := (down - up) * 4.0
			normal_image.set_pixel(x, y, Color(0.5 - dx, 0.5 - dy, 1.0, 1.0))
	image.generate_mipmaps()
	normal_image.generate_mipmaps()
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.normal_enabled = true
	material.normal_texture = ImageTexture.create_from_image(normal_image)
	material.normal_scale = 0.24
	material.roughness = 0.97
	material.metallic = 0.0
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return material

func _create_water_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
varying vec3 world_position;
varying float wave_normal_x;
varying float wave_normal_z;
void vertex() {
	vec3 p = VERTEX;
	float phase_a = p.x * 0.041 + p.z * 0.033 + TIME * 0.72;
	float phase_b = p.x * 0.019 - p.z * 0.057 + TIME * 0.43;
	float phase_c = p.x * 0.13 + p.z * 0.105 + TIME * 1.18;
	float wave_a = sin(phase_a);
	float wave_b = cos(phase_b);
	float wave_c = sin(phase_c);
	p.y += (wave_a * 0.52 + wave_b * 0.34 + wave_c * 0.14) * 0.32;
	wave_normal_x = cos(phase_a) * 0.018 + sin(phase_b) * 0.010 + cos(phase_c) * 0.006;
	wave_normal_z = cos(phase_a) * 0.014 - sin(phase_b) * 0.014 + cos(phase_c) * 0.005;
	VERTEX = p;
	world_position = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}
void fragment() {
	float u = clamp(UV.x, 0.0, 1.0);
	vec3 coastal_teal = vec3(0.015, 0.16, 0.22);
	vec3 coastal_blue = vec3(0.009, 0.09, 0.22);
	vec3 mediterranean_blue = vec3(0.005, 0.04, 0.17);
	vec3 pacific_blue = vec3(0.002, 0.014, 0.085);
	vec3 water_color = mix(coastal_teal, coastal_blue, smoothstep(0.0, 0.055, u));
	water_color = mix(water_color, mediterranean_blue, smoothstep(0.07, 0.34, u));
	water_color = mix(water_color, pacific_blue, smoothstep(0.34, 0.96, u));
	float long_swell = sin(world_position.x * 0.024 + world_position.z * 0.018 + TIME * 0.25);
	float cross_swell = cos(world_position.x * 0.052 - world_position.z * 0.037 + TIME * 0.39);
	float fine_ripple = sin(world_position.x * 0.29 + world_position.z * 0.21 + TIME * 1.1);
	float wave_light = long_swell * 0.006 + cross_swell * 0.0035 + fine_ripple * 0.0015;
	NORMAL = normalize(vec3(-wave_normal_x, 1.0, -wave_normal_z));
	float view_facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float fresnel = pow(1.0 - view_facing, 5.0);
	float crest = pow(max(0.0, sin(world_position.x * 0.18 + world_position.z * 0.14 + TIME * 0.62)), 24.0);
	float sun_glint = crest * 0.025 * (0.35 + 0.65 * fresnel);
	ALBEDO = max(vec3(0.0), water_color + vec3(wave_light + sun_glint));
	ALBEDO = mix(ALBEDO, vec3(0.30, 0.48, 0.62), fresnel * 0.08);
	ROUGHNESS = mix(0.30, 0.43, u);
	METALLIC = 0.0;
	SPECULAR = 0.48;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _create_shallow_water_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
varying float shallow_wave_x;
varying float shallow_wave_z;
void vertex() {
	vec3 p = VERTEX;
	float phase_a = p.x * 0.42 + p.z * 0.27 + TIME * 0.85;
	float phase_b = p.x * 0.23 - p.z * 0.51 + TIME * 0.58;
	float phase_c = p.x * 0.96 + p.z * 0.72 + TIME * 1.35;
	p.y += (sin(phase_a) * 0.52 + cos(phase_b) * 0.33 + sin(phase_c) * 0.15) * 0.16;
	shallow_wave_x = cos(phase_a) * 0.060 + sin(phase_b) * 0.035 + cos(phase_c) * 0.020;
	shallow_wave_z = cos(phase_a) * 0.040 - sin(phase_b) * 0.070 + cos(phase_c) * 0.018;
	VERTEX = p;
}
void fragment() {
	float broad = sin(UV.x * 23.0 + UV.y * 7.0 + TIME * 0.20);
	float ripple = sin(UV.x * 86.0 + TIME * 1.05) * cos(UV.y * 39.0 - TIME * 0.68);
	float caustic = pow(max(0.0, sin(UV.x * 29.0 + sin(UV.y * 19.0 + TIME * 0.24) * 1.6) * cos(UV.y * 25.0 - TIME * 0.28)), 6.0);
	vec3 shallow_teal = vec3(0.018, 0.15, 0.23);
	vec3 shallow_azure = vec3(0.012, 0.09, 0.23);
	vec3 water = mix(shallow_teal, shallow_azure, smoothstep(0.12, 0.94, UV.x));
	water += vec3(caustic * 0.020 + broad * 0.003 + ripple * 0.001);
	NORMAL = normalize(vec3(-shallow_wave_x, 1.0, -shallow_wave_z));
	ALBEDO = water;
	ROUGHNESS = 0.30;
	SPECULAR = 0.50;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _get_permanent_highway_centerline() -> PackedVector3Array:
	if _permanent_highway_centerline.is_empty():
		var gateway_edge := GatewayConnectorScript.get_gateway_west_edge()
		var crossing_start := Vector3(
			GatewayConnectorScript.CROSSING_START_X,
			GatewayConnectorScript.HIGHWAY_SURFACE_Y,
			gateway_edge.z
		)
		_permanent_highway_centerline = PackedVector3Array([crossing_start, gateway_edge])
	return _permanent_highway_centerline


func _is_permanent_highway_footprint(x: float, z: float) -> bool:
	# Keep the complete seven-lane-per-direction asphalt, gravel shoulders and a terrain-mesh
	# interpolation margin perfectly level. Derive the footprint from the same
	# dimensions used by HighwaySystem so future width changes cannot expose
	# raised desert terrain through the outer motorway lanes.
	const TERRAIN_EDGE_MARGIN := 4.0
	var highway_flat_half_width := HighwaySystemScript.CARRIAGEWAY_OFFSET + HighwaySystemScript.CARRIAGEWAY_WIDTH * 0.5 + HighwaySystemScript.SHOULDER_WIDTH + TERRAIN_EDGE_MARGIN
	if absf(x - HIGHWAY_CENTER_X) < highway_flat_half_width:
		return true
	var gateway_center := GatewayConnectorScript.get_gateway_center()
	var gateway_z := gateway_center.z
	var gateway_east_edge_x := gateway_center.x + GatewayConnectorScript.GRID_SIZE * 0.5
	# Extend the flat terrain beyond the Gateway tile by multiple terrain cells.
	# Without this buffer, the last sloped terrain triangle can interpolate
	# westward across the asphalt even though its sampled vertices are outside it.
	var gateway_flat_end_x := gateway_east_edge_x + TERRAIN_INTERPOLATION_MARGIN
	if x < GatewayConnectorScript.CROSSING_START_X - TERRAIN_EDGE_MARGIN or x > gateway_flat_end_x:
		return false
	if absf(z - gateway_z) > GatewayConnectorScript.ROAD_WIDTH * 0.5 + TERRAIN_EDGE_MARGIN:
		return false
	var sample := Vector2(x, z)
	var points := _get_permanent_highway_centerline()
	for index in range(points.size() - 1):
		var start := Vector2(points[index].x, points[index].z)
		var finish := Vector2(points[index + 1].x, points[index + 1].z)
		if index == points.size() - 2:
			# Extend only the Gateway end of the final centreline segment; do not
			# widen the whole corridor or flatten unrelated meadow terrain.
			finish.x = gateway_flat_end_x
		var segment := finish - start
		var t := clampf((sample - start).dot(segment) / maxf(segment.length_squared(), 0.0001), 0.0, 1.0)
		var closest := start + segment * t
		if sample.distance_to(closest) <= GatewayConnectorScript.ROAD_WIDTH * 0.5 + TERRAIN_EDGE_MARGIN:
			return true
	return false


func _is_city_road_footprint(x: float, z: float) -> bool:
	# RoadSystem is a scene node, not an autoload singleton. Resolve it from
	# the active scene once, then reuse the reference for scatter placement.
	var cell := Vector2i(floori(x / BuildManager.GRID_SIZE), floori(z / BuildManager.GRID_SIZE))
	if not is_instance_valid(_road_system_cache):
		var scene := get_tree().current_scene
		if scene == null:
			return false
		_road_system_cache = scene.find_child("RoadSystem", true, false)
	if not is_instance_valid(_road_system_cache):
		return false
	# Keep decorative ground-cover out of the complete visible street corridor.
	if _road_system_cache.has_method("is_cell_covered_by_road_surface"):
		return bool(_road_system_cache.call("is_cell_covered_by_road_surface", cell))
	return bool(_road_system_cache.call("has_road", cell)) if _road_system_cache.has_method("has_road") else false


func _build_shrubland_detail() -> void:
	# A clustered, irregular shrub layer breaks up the remaining flat meadow
	# while keeping the entire ground-cover pass to one MultiMesh draw call.
	var shrub_mesh := _create_shrub_cluster_mesh()
	var shrub_material := StandardMaterial3D.new()
	shrub_material.vertex_color_use_as_albedo = true
	shrub_material.roughness = 0.96
	shrub_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261123
	var positions: Array[Vector3] = []
	var colors: Array[Color] = []
	var transforms: Array[Transform3D] = []
	var palette: Array[Color] = [
		Color("#496C3C"), Color("#64864A"), Color("#82975A"),
		Color("#A0A36A"), Color("#55764B"), Color("#71875A"),
		Color("#9B9860"), Color("#3F6240")
	]
	# Cluster centers are distributed across the natural meadow, with deliberate
	# breathing gaps. A cluster contains several low shrubs rather than one ball.
	var cluster_count := int(_quality_preset().get("shrub_clusters", 240))
	for cluster_index in range(cluster_count):
		var center_x := rng.randf_range(-116.0, 88.0)
		var center_z := rng.randf_range(-136.0, 136.0)
		if _is_owned_plot_or_terrain_buffer(center_x, center_z):
			continue
		if absf(center_x) < 31.0 and absf(center_z) < 31.0:
			continue
		if center_x > _coastline(center_z) - BEACH_WIDTH - 18.0:
			continue
		if absf(center_x - HIGHWAY_CENTER_X) < 17.0 or _is_city_road_footprint(center_x, center_z):
			continue
		var creek_x := 36.0 + sin(center_z * 0.045) * 2.0
		if absf(center_x - creek_x) < 6.0:
			continue
		var cluster_size := rng.randi_range(3, 6)
		for shrub_index in range(cluster_size):
			var angle := rng.randf_range(0.0, TAU)
			var radius := rng.randf_range(0.0, 3.8)
			var x := center_x + cos(angle) * radius
			var z := center_z + sin(angle) * radius * 0.78
			if _is_owned_plot_or_terrain_buffer(x, z):
				continue
			if x > _coastline(z) - BEACH_WIDTH - 15.0 or _is_city_road_footprint(x, z):
				continue
			if absf(x) < 27.0 and absf(z) < 27.0:
				continue
			var scale_value := rng.randf_range(0.76, 1.30)
			var yaw := rng.randf_range(0.0, TAU)
			var basis := Basis(Vector3.UP, yaw).scaled(Vector3(scale_value, scale_value, scale_value))
			transforms.append(Transform3D(basis, Vector3(x, _terrain_height(x, z) + 0.035, z)))
			var color_index := rng.randi_range(0, palette.size() - 1)
			var color := palette[color_index]
			var sun_variation := rng.randf_range(0.92, 1.08)
			colors.append(Color(color.r * sun_variation, color.g * sun_variation, color.b * sun_variation, 1.0))

	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = shrub_mesh
	multimesh.instance_count = transforms.size()
	for index in range(transforms.size()):
		multimesh.set_instance_transform(index, transforms[index])
		multimesh.set_instance_color(index, colors[index])
	var shrubs := MultiMeshInstance3D.new()
	shrubs.name = "CoastalMeadowShrubClusters"
	shrubs.multimesh = multimesh
	shrubs.material_override = shrub_material
	shrubs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shrubs.visibility_range_end = ENVIRONMENT_SMALL_DETAIL_END + 35.0
	shrubs.visibility_range_end_margin = ENVIRONMENT_SMALL_DETAIL_MARGIN
	shrubs.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(shrubs)


func _create_shrub_cluster_mesh() -> ArrayMesh:
	# Three overlapping, differently-sized lobes create a hand-shaped shrub
	# silhouette with visible volume; the mesh is shared by every instance.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lobes: Array[Dictionary] = [
		{"center": Vector3(-0.30, 0.43, 0.02), "radii": Vector3(0.55, 0.48, 0.48), "tone": 0.88},
		{"center": Vector3(0.28, 0.48, -0.08), "radii": Vector3(0.58, 0.54, 0.52), "tone": 1.05},
		{"center": Vector3(0.02, 0.67, 0.30), "radii": Vector3(0.43, 0.48, 0.42), "tone": 1.12}
	]
	for lobe in lobes:
		var center: Vector3 = lobe["center"]
		var radii: Vector3 = lobe["radii"]
		var tone: float = lobe["tone"]
		const RINGS := 7
		const SEGMENTS := 10
		for ring in range(RINGS):
			var v0 := float(ring) / float(RINGS)
			var v1 := float(ring + 1) / float(RINGS)
			var phi0 := PI * v0
			var phi1 := PI * v1
			for segment in range(SEGMENTS):
				var u0 := TAU * float(segment) / float(SEGMENTS)
				var u1 := TAU * float(segment + 1) / float(SEGMENTS)
				var p00 := center + Vector3(sin(phi0) * cos(u0) * radii.x, cos(phi0) * radii.y, sin(phi0) * sin(u0) * radii.z)
				var p01 := center + Vector3(sin(phi1) * cos(u0) * radii.x, cos(phi1) * radii.y, sin(phi1) * sin(u0) * radii.z)
				var p10 := center + Vector3(sin(phi0) * cos(u1) * radii.x, cos(phi0) * radii.y, sin(phi0) * sin(u1) * radii.z)
				var p11 := center + Vector3(sin(phi1) * cos(u1) * radii.x, cos(phi1) * radii.y, sin(phi1) * sin(u1) * radii.z)
				var normal00 := Vector3((p00.x - center.x) / radii.x, (p00.y - center.y) / radii.y, (p00.z - center.z) / radii.z).normalized()
				var normal01 := Vector3((p01.x - center.x) / radii.x, (p01.y - center.y) / radii.y, (p01.z - center.z) / radii.z).normalized()
				var normal10 := Vector3((p10.x - center.x) / radii.x, (p10.y - center.y) / radii.y, (p10.z - center.z) / radii.z).normalized()
				var normal11 := Vector3((p11.x - center.x) / radii.x, (p11.y - center.y) / radii.y, (p11.z - center.z) / radii.z).normalized()
				var base_color := Color("#719052") * tone
				for vertex in [{"p":p00,"n":normal00,"c":base_color.darkened(0.12)}, {"p":p01,"n":normal01,"c":base_color}, {"p":p10,"n":normal10,"c":base_color.lightened(0.06)}, {"p":p10,"n":normal10,"c":base_color.lightened(0.06)}, {"p":p01,"n":normal01,"c":base_color}, {"p":p11,"n":normal11,"c":base_color.lightened(0.10)}]:
					surface.set_normal(vertex["n"])
					surface.set_color(vertex["c"])
					surface.add_vertex(vertex["p"])
	return surface.commit()


func _build_grass_detail() -> void:
	# Each instance is a multi-blade tussock, not a single rectangular stalk.
	var blade_mesh := _create_meadow_grass_clump_mesh()
	var blade_material := StandardMaterial3D.new()
	blade_material.vertex_color_use_as_albedo = true
	blade_material.roughness = 0.98
	blade_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var positions: Array[Vector3] = []
	var grass_instance_count := int(_quality_preset().get("grass_instances", 3600))
	for index in range(grass_instance_count):
		var x := -118.0 + fposmod(float(index) * 19.37, 194.0)
		var z := -88.0 + fposmod(float(index) * 31.73, 176.0)
		if _is_owned_plot_or_terrain_buffer(x, z):
			continue
		if absf(x) < 26.0 and absf(z) < 26.0:
			continue
		if _is_permanent_highway_footprint(x, z) or _is_city_road_footprint(x, z):
			continue
		var creek_x := 36.0 + sin(z * 0.045) * 2.0
		if absf(x - creek_x) < 5.0 or x > _coastline(z) - 13.0:
			continue
		positions.append(Vector3(x, _terrain_height(x, z) + 0.025, z))
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = blade_mesh
	multimesh.instance_count = positions.size()
	var grass_palette: Array[Color] = [
		Color("#426C35"), Color("#71934A"), Color("#A0A05A"),
		Color("#557D43"), Color("#879B58"), Color("#355D35")
	]
	for index in range(positions.size()):
		var scale := 0.72 + float((index * 13) % 11) * 0.09
		var tilt := deg_to_rad(-12.0 + float((index * 7) % 25))
		var yaw := float(index % 12) * 0.5236
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3(0.0, 0.0, 1.0), tilt)
		basis = basis.scaled(Vector3(scale, scale, scale))
		multimesh.set_instance_transform(index, Transform3D(basis, positions[index]))
		multimesh.set_instance_color(index, grass_palette[index % grass_palette.size()])
	var grass := MultiMeshInstance3D.new()
	grass.name = "ColorfulGrassDetail"
	grass.multimesh = multimesh
	grass.material_override = blade_material
	grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grass.visibility_range_end = ENVIRONMENT_SMALL_DETAIL_END
	grass.visibility_range_end_margin = ENVIRONMENT_SMALL_DETAIL_MARGIN
	grass.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(grass)


func _is_authored_grass_texture_position_allowed(x: float, z: float) -> bool:
	# Reuse the canonical natural-meadow contract so parcels, owned plots,
	# roads, highway, coastal boundary and beach are excluded consistently.
	if not _is_natural_detail_position_allowed(x, z, 14.0):
		return false
	if absf(x) < 29.0 and absf(z) < 29.0:
		return false
	var creek_x := 36.0 + sin(z * 0.045) * 2.0
	return absf(x - creek_x) >= 7.0


func _populate_authored_vegetation_groups(groups: Array[Array], first_texture_index: int, texture_count: int, target_total: int, is_tree: bool, rng: RandomNumberGenerator) -> int:
	# Scan the complete meadow first. Selecting from the full eligible set avoids
	# the row-major early-exit bias that can leave later inactive parcels empty.
	var per_texture_target := int(ceil(float(target_total) / float(texture_count)))
	var x_origin := LandExpansionManager.TERRAIN_LEFT
	var x_span := LandExpansionManager.COASTLINE_BASE_X + 18.0 - x_origin
	var z_span := TERRAIN_HALF_DEPTH * 2.0
	var candidate_budget := maxi(target_total * 14, 1)
	var spacing := sqrt((x_span * z_span) / float(candidate_budget))
	var columns := ceili(x_span / spacing)
	var rows := ceili(z_span / spacing)
	var x_step := x_span / float(columns)
	var z_step := z_span / float(rows)
	var eligible_positions: Array[Vector2] = []
	for row in range(rows):
		for column in range(columns):
			var x := x_origin + (float(column) + 0.5) * x_step + rng.randf_range(-x_step * 0.28, x_step * 0.28)
			var z := -z_span * 0.5 + (float(row) + 0.5) * z_step + rng.randf_range(-z_step * 0.28, z_step * 0.28)
			if _is_authored_grass_texture_position_allowed(x, z):
				eligible_positions.append(Vector2(x, z))

	var placed := mini(target_total, eligible_positions.size())
	for placement_index in range(placed):
		# Evenly sample the complete eligible set so all valid meadow regions
		# contribute, even when some regions contain more excluded footprints.
		var sample_index := mini(
			int(floor((float(placement_index) + 0.5) * float(eligible_positions.size()) / float(placed))),
			eligible_positions.size() - 1
		)
		var sample_position := eligible_positions[sample_index]
		var chosen_texture := -1
		var preferred_texture := rng.randi_range(0, texture_count - 1)
		for offset in range(texture_count):
			var candidate_texture := first_texture_index + (preferred_texture + offset) % texture_count
			if groups[candidate_texture].size() < per_texture_target:
				chosen_texture = candidate_texture
				break
		if chosen_texture < 0:
			continue
		var x := sample_position.x
		var z := sample_position.y
		var height_scale := rng.randf_range(9.0, 15.0) if is_tree else rng.randf_range(2.8, 6.0)
		if is_tree:
			height_scale *= 1.0 + float(chosen_texture - first_texture_index) * 0.075
		groups[chosen_texture].append({
			"position": Vector3(x, _terrain_mesh_surface_height(x, z) + 0.003, z),
			"height": height_scale,
			"rotation": rng.randf_range(0.0, TAU),
			"width_variation": rng.randf_range(0.82, 1.18)
		})
	return placed


func _build_authored_grass_texture_cover() -> void:
	# All nine user-supplied transparent PNGs are rendered as upright 3D
	# crossed cards. Ground ownership textures remain a separate horizontal layer.
	# Existing placement rules exclude purchased plots, roads, the city core,
	# creek and beach, so these cards only populate unpurchased/deactive land.
	var texture_paths: Array[String] = [
		"res://assets/texture/Gras_new.png",
		"res://assets/texture/Grass1.png",
		"res://assets/texture/Grass2.png",
		"res://assets/texture/Grass3.png",
		"res://assets/texture/Grassnew.png",
		"res://assets/texture/Tree1.png",
		"res://assets/texture/Tree2.png",
		"res://assets/texture/Tree3.png",
		"res://assets/texture/Tree4.png"
	]
	var quality := str(GraphicsSettingsManager.quality)
	var grass_count := 21600 if quality == "low" else (32400 if quality == "balanced" else 43200)
	var tree_count := 300 if quality == "low" else (480 if quality == "balanced" else 720)
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261209
	var groups: Array[Array] = []
	for texture_index in range(texture_paths.size()):
		groups.append([])
	var placed_grass := _populate_authored_vegetation_groups(groups, 0, 5, grass_count, false, rng)
	var placed_trees := _populate_authored_vegetation_groups(groups, 5, 4, tree_count, true, rng)
	if placed_grass < grass_count or placed_trees < tree_count:
		push_warning("[WorldPresentation] Authored vegetation placement reached %d/%d grass and %d/%d trees after applying terrain exclusions" % [placed_grass, grass_count, placed_trees, tree_count])

	var cover_root := Node3D.new()
	cover_root.name = "AuthoredGrassTextureCover"
	add_child(cover_root)
	for texture_index in range(texture_paths.size()):
		var texture := load(texture_paths[texture_index]) as Texture2D
		if texture == null or groups[texture_index].is_empty():
			continue
		var is_tree := texture_index >= 5
		var image_aspect := float(texture.get_width()) / maxf(1.0, float(texture.get_height()))
		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 1.0)
		var material := StandardMaterial3D.new()
		material.albedo_texture = texture
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
		material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		material.roughness = 1.0
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		quad.material = material
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = quad
		multimesh.instance_count = groups[texture_index].size() * 2
		for instance_index in range(groups[texture_index].size()):
			var patch: Dictionary = groups[texture_index][instance_index]
			var position: Vector3 = patch["position"]
			var height_scale: float = patch["height"]
			var yaw: float = patch["rotation"]
			var width_variation: float = patch["width_variation"]
			var width_scale := height_scale * clampf(image_aspect, 0.48, 1.35) * width_variation
			if not is_tree:
				width_scale *= 1.42
			for cross_index in range(2):
				var crossed_basis := Basis(Vector3.UP, yaw + float(cross_index) * PI * 0.5)
				crossed_basis = crossed_basis.scaled(Vector3(width_scale, height_scale, 1.0))
				var card_position := position + Vector3(0.0, height_scale * 0.5, 0.0)
				multimesh.set_instance_transform(instance_index * 2 + cross_index, Transform3D(crossed_basis, card_position))
		var cover := MultiMeshInstance3D.new()
		cover.name = "AuthoredVegetation_%s" % texture_paths[texture_index].get_file().get_basename()
		cover.multimesh = multimesh
		cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cover.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		cover_root.add_child(cover)
	print("[WorldPresentation] Authored 3D vegetation: %d grass cards and %d tree cards" % [grass_count, tree_count])


func _build_plot_ground_texture_layers() -> void:
	# Ownership PNGs are soft overlays over the continuous lawn, not separate
	# square ground cards. World-space UVs prevent each parcel restarting the
	# same texture pattern; a vertex-alpha perimeter fade hides tile boundaries.
	var active_surface := SurfaceTool.new()
	active_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var deactive_surface := SurfaceTool.new()
	deactive_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var active_tiles := 0
	var deactive_tiles := 0
	const SUBDIVISIONS := 8
	var tile_world_size := float(LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
	var texture_world_span := tile_world_size * 4.0
	for tile_x in range(LandExpansionManager.EXPANSION_MIN_TILE_X, LandExpansionManager.EXPANSION_MAX_TILE_X + 1):
		for tile_z in range(LandExpansionManager.EXPANSION_MIN_TILE_Y, LandExpansionManager.EXPANSION_MAX_TILE_Y + 1):
			var tile := Vector2i(tile_x, tile_z)
			if not LandExpansionManager._is_tile_in_bounds(tile) or LandExpansionManager._is_reserved_highway_tile(tile):
				continue
			var owned := LandExpansionManager.is_tile_owned(tile)
			var target_surface: SurfaceTool = active_surface if owned else deactive_surface
			if owned:
				active_tiles += 1
			else:
				deactive_tiles += 1
			var x0 := float(tile.x * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
			var z0 := float(tile.y * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
			for iz in range(SUBDIVISIONS):
				for ix in range(SUBDIVISIONS):
					var u0 := float(ix) / float(SUBDIVISIONS)
					var u1 := float(ix + 1) / float(SUBDIVISIONS)
					var v0 := float(iz) / float(SUBDIVISIONS)
					var v1 := float(iz + 1) / float(SUBDIVISIONS)
					var x_a := x0 + u0 * tile_world_size
					var x_b := x0 + u1 * tile_world_size
					var z_a := z0 + v0 * tile_world_size
					var z_b := z0 + v1 * tile_world_size
					var p00 := Vector3(x_a, _terrain_height(x_a, z_a) + 0.012, z_a)
					var p01 := Vector3(x_a, _terrain_height(x_a, z_b) + 0.012, z_b)
					var p10 := Vector3(x_b, _terrain_height(x_b, z_a) + 0.012, z_a)
					var p11 := Vector3(x_b, _terrain_height(x_b, z_b) + 0.012, z_b)
					var uv00 := Vector2(x_a / texture_world_span, z_a / texture_world_span)
					var uv01 := Vector2(x_a / texture_world_span, z_b / texture_world_span)
					var uv10 := Vector2(x_b / texture_world_span, z_a / texture_world_span)
					var uv11 := Vector2(x_b / texture_world_span, z_b / texture_world_span)
					_add_parcel_overlay_vertex(target_surface, p00, uv00, u0, v0, tile_world_size)
					_add_parcel_overlay_vertex(target_surface, p01, uv01, u0, v1, tile_world_size)
					_add_parcel_overlay_vertex(target_surface, p10, uv10, u1, v0, tile_world_size)
					_add_parcel_overlay_vertex(target_surface, p10, uv10, u1, v0, tile_world_size)
					_add_parcel_overlay_vertex(target_surface, p01, uv01, u0, v1, tile_world_size)
					_add_parcel_overlay_vertex(target_surface, p11, uv11, u1, v1, tile_world_size)
	var root := Node3D.new()
	root.name = "PlotGroundTextureLayers"
	for layer in [
		{"name": "OwnedActiveGround", "surface": active_surface, "path": "res://assets/texture/active.png", "count": active_tiles},
		{"name": "UnownedDeactiveGround", "surface": deactive_surface, "path": "res://assets/texture/deactive.png", "count": deactive_tiles}
	]:
		if int(layer["count"]) == 0:
			continue
		var texture := load(str(layer["path"])) as Texture2D
		if texture == null:
			push_warning("[WorldPresentation] Could not load parcel ground texture: " + str(layer["path"]))
			continue
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = str(layer["name"])
		mesh_instance.mesh = (layer["surface"] as SurfaceTool).commit()
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_texture = texture
		material.albedo_color = Color(1.0, 1.0, 1.0, 0.20)
		material.vertex_color_use_as_albedo = true
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.roughness = 1.0
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		mesh_instance.material_override = material
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh_instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(mesh_instance)
	add_child(root)
	print("[WorldPresentation] Parcel turf overlays: %d active, %d unpurchased" % [active_tiles, deactive_tiles])


func _add_parcel_overlay_vertex(surface: SurfaceTool, point: Vector3, uv: Vector2, u: float, v: float, tile_world_size: float) -> void:
	# Fade 2.4 world units back to the continuous meadow so adjacent parcel
	# textures never form hard rectangular borders.
	var edge_distance := minf(minf(u, 1.0 - u), minf(v, 1.0 - v)) * tile_world_size
	var edge_alpha := smoothstep(0.0, 2.4, edge_distance)
	surface.set_uv(uv)
	surface.set_color(Color(1.0, 1.0, 1.0, edge_alpha))
	surface.add_vertex(point)


func _create_meadow_grass_clump_mesh() -> ArrayMesh:
	# Five crossed tapered blades give every instance a readable tuft silhouette.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade_index in range(5):
		var angle := TAU * float(blade_index) / 5.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var tangent := Vector3(-direction.z, 0.0, direction.x)
		var blade_height := 0.78 + float((blade_index * 7) % 4) * 0.13
		var lean := direction * (0.18 + float(blade_index % 3) * 0.07)
		var base := Vector3.ZERO
		var tip := lean + Vector3(0.0, blade_height, 0.0)
		var left := base - tangent * 0.085
		var right := base + tangent * 0.085
		var color := Color("#4B7439").lerp(Color("#91A956"), float(blade_index) * 0.09)
		surface.set_color(color)
		surface.add_vertex(left)
		surface.add_vertex(right)
		surface.add_vertex(tip)
		surface.add_vertex(tip)
		surface.add_vertex(right)
		surface.add_vertex(left)
	surface.generate_normals()
	return surface.commit()

func _build_meadow_livestock() -> void:
	# Livestock stays in two sandy grazing strips beyond the playable city boundary.
	# The controller refuses asphalt, connected roads and any land later unlocked by the player.
	var sheep_positions: Array[Vector3] = []
	for index in range(MEADOW_SHEEP_COUNT):
		var column := index % 6
		var north := index < 6
		var x := -34.0 + float(column) * 13.2
		if index < 3:
			x = -84.0 + float(index) * 5.0
		var z := -85.0 if north else 85.0
		sheep_positions.append(Vector3(x, 0.0, z))
	var cattle_positions: Array[Vector3] = [
		Vector3(-80.0, 0.0, -85.0), Vector3(1.0, 0.0, 85.0), Vector3(27.0, 0.0, -85.0)
	]

	var flock := MeadowLivestockScript.new()
	flock.name = "MeadowLivestock"
	flock.configure(sheep_positions, cattle_positions)
	add_child(flock)

	var wool_mesh := SphereMesh.new()
	wool_mesh.radius = 0.76
	wool_mesh.height = 1.35
	var wool_material := StandardMaterial3D.new()
	wool_material.albedo_color = Color("#F0EBDD")
	wool_material.roughness = 0.98
	var sheep_bodies := _make_world_multimesh("SheepWoolBodies", wool_mesh, _animal_body_positions(sheep_positions, 0.88), wool_material)
	flock.add_child(sheep_bodies)
	_register_livestock_part(flock, sheep_bodies, sheep_positions.size(), 0, [Vector3(0.0, 0.88, 0.0)])

	var tuft_mesh := SphereMesh.new()
	tuft_mesh.radius = 0.31
	tuft_mesh.height = 0.58
	var tuft_positions: Array[Vector3] = []
	for origin in sheep_positions:
		for offset in [Vector3(-0.28, 1.15, -0.34), Vector3(0.20, 1.18, -0.32), Vector3(-0.28, 1.16, 0.34), Vector3(0.22, 1.18, 0.34)]:
			tuft_positions.append(origin + offset)
	var tufts := _make_world_multimesh("SheepWoolTufts", tuft_mesh, tuft_positions, wool_material)
	flock.add_child(tufts)
	_register_livestock_part(flock, tufts, sheep_positions.size(), 0, [Vector3(-0.28, 1.15, -0.34), Vector3(0.20, 1.18, -0.32), Vector3(-0.28, 1.16, 0.34), Vector3(0.22, 1.18, 0.34)])

	var sheep_head_mesh := SphereMesh.new()
	sheep_head_mesh.radius = 0.30
	sheep_head_mesh.height = 0.66
	var sheep_head_material := StandardMaterial3D.new()
	sheep_head_material.albedo_color = Color("#514A40")
	sheep_head_material.roughness = 0.92
	var sheep_heads := _make_world_multimesh("SheepHeads", sheep_head_mesh, _animal_head_positions(sheep_positions, 0.92), sheep_head_material)
	flock.add_child(sheep_heads)
	_register_livestock_part(flock, sheep_heads, sheep_positions.size(), 0, [Vector3(0.68, 0.92, 0.0)])

	var sheep_leg_mesh := CylinderMesh.new()
	sheep_leg_mesh.top_radius = 0.055
	sheep_leg_mesh.bottom_radius = 0.075
	sheep_leg_mesh.height = 0.62
	var leg_material := StandardMaterial3D.new()
	leg_material.albedo_color = Color("#4A4037")
	leg_material.roughness = 0.95
	var leg_offsets: Array[Vector3] = [Vector3(-0.42, 0.32, -0.42), Vector3(-0.42, 0.32, 0.42), Vector3(0.42, 0.32, -0.42), Vector3(0.42, 0.32, 0.42)]
	var sheep_legs := _make_world_multimesh("SheepLegs", sheep_leg_mesh, _animal_leg_positions(sheep_positions, 0.32), leg_material)
	flock.add_child(sheep_legs)
	_register_livestock_part(flock, sheep_legs, sheep_positions.size(), 0, leg_offsets, true)

	var cow_body_mesh := SphereMesh.new()
	cow_body_mesh.radius = 0.95
	cow_body_mesh.height = 1.55
	var cow_material := StandardMaterial3D.new()
	cow_material.albedo_color = Color("#E8E2D5")
	cow_material.roughness = 0.98
	var cow_bodies := _make_world_multimesh("CattleBodies", cow_body_mesh, _animal_body_positions(cattle_positions, 1.02), cow_material)
	flock.add_child(cow_bodies)
	_register_livestock_part(flock, cow_bodies, cattle_positions.size(), sheep_positions.size(), [Vector3(0.0, 1.02, 0.0)])

	var patch_mesh := SphereMesh.new()
	patch_mesh.radius = 0.43
	patch_mesh.height = 0.18
	var patch_material := StandardMaterial3D.new()
	patch_material.albedo_color = Color("#574333")
	patch_material.roughness = 1.0
	var patch_positions: Array[Vector3] = []
	for origin in cattle_positions:
		patch_positions.append(origin + Vector3(0.10, 1.16, -0.56))
		patch_positions.append(origin + Vector3(-0.34, 1.15, 0.48))
	var patches := _make_world_multimesh("CattleCoatPatches", patch_mesh, patch_positions, patch_material)
	flock.add_child(patches)
	_register_livestock_part(flock, patches, cattle_positions.size(), sheep_positions.size(), [Vector3(0.10, 1.16, -0.56), Vector3(-0.34, 1.15, 0.48)])

	var cow_head_mesh := SphereMesh.new()
	cow_head_mesh.radius = 0.38
	cow_head_mesh.height = 0.72
	var cow_head_material := StandardMaterial3D.new()
	cow_head_material.albedo_color = Color("#6B5140")
	cow_head_material.roughness = 0.96
	var cow_heads := _make_world_multimesh("CattleHeads", cow_head_mesh, _animal_head_positions(cattle_positions, 1.02), cow_head_material)
	flock.add_child(cow_heads)
	_register_livestock_part(flock, cow_heads, cattle_positions.size(), sheep_positions.size(), [Vector3(0.68, 1.02, 0.0)])

	var cow_legs := _make_world_multimesh("CattleLegs", sheep_leg_mesh, _animal_leg_positions(cattle_positions, 0.36), leg_material)
	flock.add_child(cow_legs)
	_register_livestock_part(flock, cow_legs, cattle_positions.size(), sheep_positions.size(), leg_offsets, true)


func _register_livestock_part(flock: Node3D, instance: MultiMeshInstance3D, animal_count: int, owner_offset: int, local_offsets: Array[Vector3], animate_legs: bool = false) -> void:
	var owners: Array[int] = []
	var offsets: Array[Vector3] = []
	for animal_index in range(animal_count):
		for local_offset in local_offsets:
			owners.append(owner_offset + animal_index)
			offsets.append(local_offset)
	flock.call("register_part", instance, owners, offsets, animate_legs)


func _animal_body_positions(origins: Array[Vector3], height: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for origin in origins:
		result.append(origin + Vector3(0.0, height, 0.0))
	return result


func _animal_head_positions(origins: Array[Vector3], height: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for origin in origins:
		result.append(origin + Vector3(0.68, height, 0.0))
	return result


func _animal_leg_positions(origins: Array[Vector3], body_height: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for origin in origins:
		for offset in [Vector3(-0.42, 0.32, -0.42), Vector3(-0.42, 0.32, 0.42), Vector3(0.42, 0.32, -0.42), Vector3(0.42, 0.32, 0.42)]:
			result.append(origin + offset)
	return result


func _build_dirt_tracks() -> void:
	# Three eroded dirt spurs peel away from the motorway into the outer meadow.
	# All ribbons share one vertex-colored surface and one draw call.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var starts: Array[float] = [-69.0, -5.0, 67.0]
	var finishes: Array[float] = [-48.0, 22.0, 46.0]
	for road_index in range(3):
		var previous_left := Vector3.ZERO
		var previous_right := Vector3.ZERO
		for step in range(29):
			var t := float(step) / 28.0
			var x := lerpf(HIGHWAY_CENTER_X, -17.0 + float(road_index) * 1.5, t)
			var z := lerpf(starts[road_index], finishes[road_index], t) + sin(t * PI) * (float(road_index) - 1.0) * 7.0
			var width := 2.25 - t * 0.55 + sin(t * PI * 4.0 + float(road_index)) * 0.16
			var center_y := _terrain_height(x, z) + 0.055
			var left := Vector3(x, center_y + 0.012, z - width)
			var right := Vector3(x, center_y + 0.012, z + width)
			if step > 0:
				var tint := 0.82 + 0.12 * sin(float(step * 7 + road_index * 11))
				var dust := Color(0.43, 0.34, 0.23) * tint
				var edge := Color(0.30, 0.27, 0.20) * tint
				surface.set_color(edge)
				surface.set_uv(Vector2(float(step) * 0.4, 0.0))
				surface.add_vertex(previous_left)
				surface.set_color(dust)
				surface.set_uv(Vector2(float(step) * 0.4, 1.0))
				surface.add_vertex(previous_right)
				surface.set_color(dust)
				surface.set_uv(Vector2(float(step) * 0.4 + 0.4, 0.0))
				surface.add_vertex(left)
				surface.set_color(dust)
				surface.add_vertex(left)
				surface.add_vertex(previous_right)
				surface.set_color(edge)
				surface.add_vertex(right)
			previous_left = left
			previous_right = right
	surface.generate_normals()
	var roads := MeshInstance3D.new()
	roads.name = "NaturalDirtTracks"
	roads.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	roads.material_override = material
	roads.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(roads)


func _build_creek_channel() -> void:
	# A shallow incised creek: lowered bed, sloped eroded banks and a separate
	# narrow water ribbon. It is real cross-section geometry, not a flat plane.
	var bank_surface := SurfaceTool.new()
	bank_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water_surface := SurfaceTool.new()
	water_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 44
	var offsets: Array[float] = [-4.0, -2.0, -1.05, 1.05, 2.0, 4.0]
	for step in range(STEPS):
		var z0 := -84.0 + float(step) / float(STEPS - 1) * 168.0
		var z1 := -84.0 + float(step + 1) / float(STEPS - 1) * 168.0
		var x0 := 36.0 + sin(z0 * 0.045) * 2.0
		var x1 := 36.0 + sin(z1 * 0.045) * 2.0
		var heights: Array[float] = [0.01, -0.18, -0.73, -0.73, -0.18, 0.01]
		for band in range(offsets.size() - 1):
			var p00 := Vector3(x0 + offsets[band], _terrain_height(x0 + offsets[band], z0) + heights[band], z0)
			var p01 := Vector3(x1 + offsets[band], _terrain_height(x1 + offsets[band], z1) + heights[band], z1)
			var p10 := Vector3(x0 + offsets[band + 1], _terrain_height(x0 + offsets[band + 1], z0) + heights[band + 1], z0)
			var p11 := Vector3(x1 + offsets[band + 1], _terrain_height(x1 + offsets[band + 1], z1) + heights[band + 1], z1)
			var sediment := Color("#756448") if band == 0 or band == 4 else Color("#574B39")
			bank_surface.set_color(sediment)
			bank_surface.add_vertex(p00)
			bank_surface.add_vertex(p01)
			bank_surface.add_vertex(p10)
			bank_surface.set_color(Color("#8C7955") if band == 1 or band == 3 else sediment)
			bank_surface.add_vertex(p10)
			bank_surface.add_vertex(p01)
			bank_surface.add_vertex(p11)
		var water_y0 := _terrain_height(x0, z0) - 0.43 + sin(z0 * 0.24) * 0.025
		var water_y1 := _terrain_height(x1, z1) - 0.43 + sin(z1 * 0.24) * 0.025
		water_surface.set_color(Color("#2E8D9A"))
		water_surface.add_vertex(Vector3(x0 - 0.92, water_y0, z0))
		water_surface.add_vertex(Vector3(x1 - 0.92, water_y1, z1))
		water_surface.add_vertex(Vector3(x0 + 0.92, water_y0, z0))
		water_surface.add_vertex(Vector3(x0 + 0.92, water_y0, z0))
		water_surface.add_vertex(Vector3(x1 - 0.92, water_y1, z1))
		water_surface.add_vertex(Vector3(x1 + 0.92, water_y1, z1))
	bank_surface.generate_normals()
	water_surface.generate_normals()
	var banks := MeshInstance3D.new()
	banks.name = "ErodedCreekBanksAndBed"
	banks.mesh = bank_surface.commit()
	var bank_material := StandardMaterial3D.new()
	bank_material.vertex_color_use_as_albedo = true
	bank_material.roughness = 1.0
	banks.material_override = bank_material
	banks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(banks)
	var water := MeshInstance3D.new()
	water.name = "MeadowCreekWater"
	water.mesh = water_surface.commit()
	water.material_override = _create_water_material()
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	_build_creek_rock_edges()


func _build_creek_rock_edges() -> void:
	# One low-poly stone mesh, instanced along both eroded creek banks.
	var stone := SphereMesh.new()
	stone.radius = 1.0
	stone.height = 1.0
	stone.radial_segments = 7
	stone.rings = 4
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = stone
	batch.instance_count = 104
	var palette: Array[Color] = [Color("#777568"), Color("#A09278"), Color("#5E625A"), Color("#88765D")]
	for index in range(104):
		var z := -82.0 + float(index) * 1.58
		var center_x := 36.0 + sin(z * 0.045) * 2.0
		var side := -1.0 if index % 2 == 0 else 1.0
		var size := 0.20 + float((index * 7) % 6) * 0.075
		var x := center_x + side * (2.1 + float(index % 3) * 0.65)
		var scale := Vector3(size * (1.0 + float(index % 3) * 0.25), size * 0.48, size * 0.72)
		var basis := Basis(Vector3.UP, float(index * 47 % 360) * PI / 180.0).scaled(scale)
		batch.set_instance_transform(index, Transform3D(basis, Vector3(x, _terrain_height(x, z) + 0.05, z)))
		batch.set_instance_color(index, palette[index % palette.size()])
	var rocks := MultiMeshInstance3D.new()
	rocks.name = "CreekBankStoneBatch"
	rocks.multimesh = batch
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	rocks.material_override = material
	rocks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rocks.visibility_range_end = ENVIRONMENT_SMALL_DETAIL_END
	rocks.visibility_range_end_margin = ENVIRONMENT_SMALL_DETAIL_MARGIN
	rocks.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(rocks)


func _build_meadow_shrubs_and_stones() -> void:
	# Scrub is concentrated around the city perimeter as well as the outer meadow.
	var shrub_mesh := _create_meadow_shrub_mesh()
	var shrub_batch := MultiMesh.new()
	shrub_batch.transform_format = MultiMesh.TRANSFORM_3D
	shrub_batch.use_colors = true
	shrub_batch.mesh = shrub_mesh
	var shrub_positions: Array[Vector3] = []
	for index in range(360):
		var x := -118.0 + fposmod(float(index) * 23.71, 190.0)
		var z := -86.0 + fposmod(float(index) * 37.19, 172.0)
		if absf(x) < 26.0 and absf(z) < 26.0:
			continue
		if _is_permanent_highway_footprint(x, z) or x > _coastline(z) - 14.0:
			continue
		var creek_x := 36.0 + sin(z * 0.045) * 2.0
		if absf(x - creek_x) < 6.0 or _is_city_road_footprint(x, z):
			continue
		shrub_positions.append(Vector3(x, _terrain_height(x, z) + 0.85, z))
	# A deterministic broken ring keeps larger scrub visible from the city camera.
	for index in range(72):
		var angle := TAU * float(index) / 72.0
		var radius := 27.5 + sin(float(index) * 2.7) * 1.3
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		if _is_permanent_highway_footprint(x, z) or x > _coastline(z) - 15.0 or _is_city_road_footprint(x, z):
			continue
		var creek_x := 36.0 + sin(z * 0.045) * 2.0
		if absf(x - creek_x) < 6.0:
			continue
		shrub_positions.append(Vector3(x, _terrain_height(x, z) + 0.9, z))
	shrub_batch.instance_count = shrub_positions.size()
	var shrub_palette: Array[Color] = [Color("#456A3C"), Color("#71834B"), Color("#536F52"), Color("#8B9256"), Color("#3D6046")]
	for index in range(shrub_positions.size()):
		var size := 0.88 + float((index * 11) % 9) * 0.105
		var yaw := float(index * 31 % 360) * PI / 180.0
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(size * 1.25, size, size * 0.92))
		shrub_batch.set_instance_transform(index, Transform3D(basis, shrub_positions[index]))
		shrub_batch.set_instance_color(index, shrub_palette[index % shrub_palette.size()])
	var shrubs := MultiMeshInstance3D.new()
	shrubs.name = "AustralianMeadowScrub"
	shrubs.multimesh = shrub_batch
	var shrub_material := StandardMaterial3D.new()
	shrub_material.vertex_color_use_as_albedo = true
	shrub_material.roughness = 1.0
	shrubs.material_override = shrub_material
	shrubs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shrubs.visibility_range_end = ENVIRONMENT_SMALL_DETAIL_END
	shrubs.visibility_range_end_margin = ENVIRONMENT_SMALL_DETAIL_MARGIN
	shrubs.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(shrubs)

	var stone_mesh := SphereMesh.new()
	stone_mesh.radius = 1.0
	stone_mesh.height = 1.0
	stone_mesh.radial_segments = 7
	stone_mesh.rings = 4
	var stone_batch := MultiMesh.new()
	stone_batch.transform_format = MultiMesh.TRANSFORM_3D
	stone_batch.use_colors = true
	stone_batch.mesh = stone_mesh
	var stone_positions: Array[Vector3] = []
	for index in range(300):
		var x := -118.0 + fposmod(float(index) * 29.31, 190.0)
		var z := -87.0 + fposmod(float(index) * 41.17, 174.0)
		if absf(x) < 25.0 and absf(z) < 25.0:
			continue
		if _is_permanent_highway_footprint(x, z) or x > _coastline(z) - 10.0 or _is_city_road_footprint(x, z):
			continue
		stone_positions.append(Vector3(x, _terrain_height(x, z) + 0.12, z))
	for index in range(96):
		var angle := TAU * float(index) / 96.0
		var radius := 25.5 + float(index % 4) * 1.5
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		if _is_permanent_highway_footprint(x, z) or x > _coastline(z) - 10.0 or _is_city_road_footprint(x, z):
			continue
		stone_positions.append(Vector3(x, _terrain_height(x, z) + 0.12, z))
	stone_batch.instance_count = stone_positions.size()
	var stone_palette: Array[Color] = [Color("#77766A"), Color("#9B8D75"), Color("#62665E"), Color("#8B795F")]
	for index in range(stone_positions.size()):
		var size := 0.18 + float((index * 5) % 8) * 0.095
		var basis := Basis(Vector3.UP, float(index * 53 % 360) * PI / 180.0).scaled(Vector3(size * 1.25, size * 0.48, size * 0.88))
		stone_batch.set_instance_transform(index, Transform3D(basis, stone_positions[index]))
		stone_batch.set_instance_color(index, stone_palette[index % stone_palette.size()])
	var stones := MultiMeshInstance3D.new()
	stones.name = "MeadowFieldstoneBatch"
	stones.multimesh = stone_batch
	var stone_material := StandardMaterial3D.new()
	stone_material.vertex_color_use_as_albedo = true
	stone_material.roughness = 1.0
	stones.material_override = stone_material
	stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stones.visibility_range_end = ENVIRONMENT_SMALL_DETAIL_END
	stones.visibility_range_end_margin = ENVIRONMENT_SMALL_DETAIL_MARGIN
	stones.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(stones)

func _create_meadow_shrub_mesh() -> ArrayMesh:
	# Three irregular intersecting leaf masses make a readable scrub silhouette.
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 1.8
	sphere.radial_segments = 8
	sphere.rings = 5
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.append_from(sphere, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.72, 0.78, 0.70)), Vector3.ZERO))
	surface.append_from(sphere, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.58, 0.60, 0.56)), Vector3(-0.48, -0.12, 0.10)))
	surface.append_from(sphere, 0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.62, 0.68, 0.58)), Vector3(0.43, -0.08, -0.18)))
	return surface.commit()



func _build_coastal_promenade() -> void:
	# A continuous timber promenade follows the curved Pacific shoreline.
	# One vertex-colored mesh keeps this landmark to a single draw call.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 120
	for step in range(SEGMENTS):
		var z0 := lerpf(-89.0, 89.0, float(step) / float(SEGMENTS))
		var z1 := lerpf(-89.0, 89.0, float(step + 1) / float(SEGMENTS))
		var x0 := _coastline(z0) - PROMENADE_OFFSET
		var x1 := _coastline(z1) - PROMENADE_OFFSET
		var p00 := Vector3(x0 - 2.2, _terrain_height(x0 - 2.2, z0) + 0.22, z0)
		var p01 := Vector3(x1 - 2.2, _terrain_height(x1 - 2.2, z1) + 0.22, z1)
		var p10 := Vector3(x0 + 2.2, _terrain_height(x0 + 2.2, z0) + 0.22, z0)
		var p11 := Vector3(x1 + 2.2, _terrain_height(x1 + 2.2, z1) + 0.22, z1)
		var plank_tint := 0.90 + 0.08 * sin(float(step) * 0.73)
		surface.set_color(Color(0.48, 0.31, 0.18) * plank_tint)
		surface.add_vertex(p00)
		surface.set_color(Color(0.58, 0.39, 0.23) * plank_tint)
		surface.add_vertex(p01)
		surface.set_color(Color(0.53, 0.35, 0.20) * plank_tint)
		surface.add_vertex(p10)
		surface.add_vertex(p10)
		surface.add_vertex(p01)
		surface.add_vertex(p11)
	surface.generate_normals()
	var promenade := MeshInstance3D.new()
	promenade.name = "PacificCoastalPromenade"
	promenade.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.82
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	promenade.material_override = material
	promenade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(promenade)


func _build_beach_palms() -> void:
	# Palms form a loose landscaped edge between the green park and wide sand.
	# Trunks and crowns each use one MultiMesh for mobile-friendly draw calls.
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.24
	trunk_mesh.height = 6.2
	trunk_mesh.radial_segments = 7
	var frond_mesh := _create_palm_frond_mesh()
	var trunk_batch := MultiMesh.new()
	trunk_batch.transform_format = MultiMesh.TRANSFORM_3D
	trunk_batch.mesh = trunk_mesh
	trunk_batch.instance_count = PALM_COUNT
	var crown_batch := MultiMesh.new()
	crown_batch.transform_format = MultiMesh.TRANSFORM_3D
	crown_batch.mesh = frond_mesh
	crown_batch.use_colors = true
	crown_batch.instance_count = PALM_COUNT
	for index in range(PALM_COUNT):
		var z := -83.0 + float(index) * 7.2 + sin(float(index) * 1.7) * 1.8
		var x := _coastline(z) - BEACH_WIDTH - 12.0 + sin(float(index) * 2.3) * 2.4
		var base := Vector3(x, _terrain_height(x, z), z)
		var yaw := float(index * 47 % 360) * PI / 180.0
		var trunk_basis := Basis(Vector3.UP, yaw).scaled(Vector3(1.0, 1.0 + float(index % 4) * 0.04, 1.0))
		trunk_batch.set_instance_transform(index, Transform3D(trunk_basis, base + Vector3(0.0, 3.1, 0.0)))
		var crown_basis := Basis(Vector3.UP, yaw).scaled(Vector3(0.96 + float(index % 3) * 0.08, 0.96, 0.96 + float(index % 2) * 0.1))
		crown_batch.set_instance_transform(index, Transform3D(crown_basis, base + Vector3(0.0, 6.1, 0.0)))
		crown_batch.set_instance_color(index, Color("#397A43") if index % 3 == 0 else Color("#4D914B"))
	var trunks := MultiMeshInstance3D.new()
	trunks.name = "PacificPalmTrunks"
	trunks.multimesh = trunk_batch
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("#A77A4D")
	bark.roughness = 0.95
	trunks.material_override = bark
	trunks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trunks)
	var crowns := MultiMeshInstance3D.new()
	crowns.name = "PacificPalmCrowns"
	crowns.multimesh = crown_batch
	var leaves := StandardMaterial3D.new()
	leaves.vertex_color_use_as_albedo = true
	leaves.roughness = 0.88
	leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	crowns.material_override = leaves
	crowns.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crowns)


func _create_palm_frond_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for leaf_index in range(9):
		var angle := TAU * float(leaf_index) / 9.0
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var previous_left := Vector3.ZERO
		var previous_right := Vector3.ZERO
		for segment in range(7):
			var t := float(segment) / 6.0
			var next_t := float(segment + 1) / 6.0
			var center := direction * (t * 4.0) + Vector3(0.0, -1.75 * t * t, 0.0)
			var next_center := direction * (next_t * 4.0) + Vector3(0.0, -1.75 * next_t * next_t, 0.0)
			var side := Vector3(-direction.z, 0.0, direction.x)
			var width := sin(t * PI) * 0.24 + 0.03
			var next_width := sin(next_t * PI) * 0.24 + 0.014
			var left := center - side * width
			var right := center + side * width
			var next_left := next_center - side * next_width
			var next_right := next_center + side * next_width
			if segment > 0:
				surface.set_color(Color("#4E914A"))
				surface.add_vertex(previous_left)
				surface.add_vertex(next_left)
				surface.add_vertex(previous_right)
				surface.add_vertex(previous_right)
				surface.add_vertex(next_left)
				surface.add_vertex(next_right)
			previous_left = left
			previous_right = right
	surface.generate_normals()
	return surface.commit()



func _build_shoreline_foam() -> void:
	# Broken, naturally irregular surf line readable at mobile zoom levels.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 220
	for step in range(SEGMENTS):
		var z0 := lerpf(-TERRAIN_HALF_DEPTH, TERRAIN_HALF_DEPTH, float(step) / float(SEGMENTS))
		var z1 := lerpf(-TERRAIN_HALF_DEPTH, TERRAIN_HALF_DEPTH, float(step + 1) / float(SEGMENTS))
		var wave0 := sin(z0 * 0.31) * 0.62 + cos(z0 * 0.17) * 0.42
		var wave1 := sin(z1 * 0.31) * 0.62 + cos(z1 * 0.17) * 0.42
		var coast0 := _coastline(z0)
		var coast1 := _coastline(z1)
		var inner0 := Vector3(coast0 + 0.7 + wave0, 0.065, z0)
		var outer0 := Vector3(coast0 + 3.1 + wave0 * 1.4, 0.065, z0)
		var inner1 := Vector3(coast1 + 0.7 + wave1, 0.065, z1)
		var outer1 := Vector3(coast1 + 3.1 + wave1 * 1.4, 0.065, z1)
		var foam_strength := 0.38 + 0.24 * (0.5 + 0.5 * sin(float(step) * 0.73))
		surface.set_color(Color(0.88, 0.96, 0.96, foam_strength))
		surface.add_vertex(inner0)
		surface.set_color(Color(0.96, 0.99, 1.0, 0.04))
		surface.add_vertex(inner1)
		surface.set_color(Color(0.94, 0.98, 0.98, foam_strength * 0.72))
		surface.add_vertex(outer0)
		surface.add_vertex(outer0)
		surface.add_vertex(inner1)
		surface.add_vertex(outer1)
	var foam := MeshInstance3D.new()
	foam.name = "PacificShoreFoam"
	foam.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	foam.material_override = material
	foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(foam)


func _build_shoreline_details() -> void:
	# One low-poly MultiMesh replaces 38 independent pebble nodes/materials.
	# Per-instance scale, yaw and color preserve the varied natural shoreline.
	var pebbles := _create_shoreline_pebble_multimesh()
	add_child(pebbles)


func _create_shoreline_pebble_multimesh() -> MultiMeshInstance3D:
	const PEBBLE_COUNT := 38
	var pebble_mesh := SphereMesh.new()
	pebble_mesh.radius = 1.0
	pebble_mesh.height = 2.0
	pebble_mesh.radial_segments = 10
	pebble_mesh.rings = 5
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = pebble_mesh
	multimesh.instance_count = PEBBLE_COUNT
	for index in range(PEBBLE_COUNT):
		multimesh.set_instance_transform(index, _shoreline_pebble_transform(index))
		multimesh.set_instance_color(index, _shoreline_pebble_color(index))
	var pebble_material := StandardMaterial3D.new()
	pebble_material.vertex_color_use_as_albedo = true
	pebble_material.roughness = 0.95
	var pebbles := MultiMeshInstance3D.new()
	pebbles.name = "ShorelinePebbleBatch"
	pebbles.multimesh = multimesh
	pebbles.material_override = pebble_material
	# Small ground stones add no useful cast shadows; disabling them saves mobile shadow work.
	pebbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pebbles.visibility_range_end = ENVIRONMENT_SMALL_DETAIL_END
	pebbles.visibility_range_end_margin = ENVIRONMENT_SMALL_DETAIL_MARGIN
	pebbles.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return pebbles


func _shoreline_pebble_transform(index: int) -> Transform3D:
	var z := -88.0 + float(index) * 4.6
	var x := _coastline(z) - 1.8 + sin(float(index) * 4.1) * 1.8
	var radius := 0.28 + float(index % 3) * 0.09
	var yaw := float((index * 41) % 360) * PI / 180.0
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3(radius, 0.11, radius * (0.82 + float(index % 4) * 0.06)))
	return Transform3D(basis, Vector3(x, 0.05, z))


func _shoreline_pebble_color(index: int) -> Color:
	var stone_palette: Array[Color] = [
		Color(0.55, 0.53, 0.46),
		Color(0.69, 0.65, 0.55),
		Color(0.42, 0.46, 0.43)
	]
	return stone_palette[index % stone_palette.size()]

func _build_cargo_ship_visual() -> void:
	_build_passenger_harbor()
	var ship := CargoShipVisualScript.new()
	ship.name = "CargoShipVisual"
	add_child(ship)


func _build_passenger_harbor() -> void:
	# CoastalPier builds one continuous shore-to-sea deck, terminal plaza,
	# protected approach, lighting, structural piles and FerryGangway.
	# PassengerHarbor remains the stable scene root used by harbor smoke tests.
	CoastalPierScript.build(self)

func _add_harbor_box(parent: Node3D, node_name: String, box_position: Vector3, dimensions: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	instance.mesh = mesh
	instance.position = box_position
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

func _build_sunlight() -> void:
	add_child(_create_warm_fill_light())


func _create_warm_fill_light() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "CoastalWarmSun"
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_color = Color(1.0, 0.88, 0.70)
	sun.light_energy = 0.34
	# The main scene's key DirectionalLight3D owns the single shadow map.
	# This warm secondary light remains as a soft fill, but must not allocate a
	# second directional shadow map or create conflicting duplicate shadows.
	sun.shadow_enabled = false
	sun.light_specular = 0.35
	return sun


func _add_headless_test_markers() -> void:
	# These names are part of the smoke-test scene contract; they intentionally
	# contain no MeshInstance3D nodes and therefore allocate no render meshes.
	for marker_name in ["NaturalTerrain", "CoastalWater", "BuildablePlotGrid", "LandExpansionMarkers", "CoastalHighway", "PacificCoastalPromenade", "PacificPalmTrunks", "PacificPalmCrowns", "PassengerHarbor", "CargoShipVisual", "HighwayLandmarkDistrict"]:
		var marker := Node3D.new()
		marker.name = marker_name
		add_child(marker)
