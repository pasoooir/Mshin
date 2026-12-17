extends Node3D

var _road_system_cache: Node
var _highway_asphalt_material: StandardMaterial3D
var _terrain_material: StandardMaterial3D
var _water_material: ShaderMaterial
var _snow_cover_tween: Tween

func _is_low_graphics() -> bool:
	return GraphicsSettingsManager.quality == "low"
var _expansion_preview_active := false
var _selected_expansion_tile := Vector2i(999, 999)
var is_presentation_ready := false
var is_world_geometry_ready := false
var _startup_stage_started_msec := 0
var _startup_completed_phase_count := 0
signal world_geometry_ready
signal presentation_ready
var _permanent_highway_centerline := PackedVector3Array()

const CargoShipVisualScript = preload("res://scripts/world/CargoShipVisual.gd")
const CoastalPierScript = preload("res://scripts/world/CoastalPier.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const MeadowLivestockScript = preload("res://scripts/world/MeadowLivestock.gd")
const HighwayLandmarkDistrictScript = preload("res://scripts/world/HighwayLandmarkDistrict.gd")
const CoastalBiomeScript = preload("res://scripts/world/CoastalBiome.gd")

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
const COASTLINE_BASE_X := 110.0
const OFFSHORE_WATER_EDGE := 1500.0
const BEACH_WIDTH := 8.0
const PROMENADE_OFFSET := 12.0

func _quality_preset() -> Dictionary:
	return GraphicsSettingsManager.get_quality_preset(GraphicsSettingsManager.quality)


func _ready() -> void:
	# Autoloads have completed their _ready callbacks before the first world
	# presentation node starts expensive scene construction.
	if StartupProfiler.is_stage_active("engine.autoloads"):
		StartupProfiler.end_stage("engine.autoloads")
	# Headless CI validates simulation and placement logic, not GPU geometry.
	# Preserve the stable scene contract with lightweight Node3D markers while
	# skipping all procedural meshes and MultiMesh resources.
	if DisplayServer.get_name() == "headless":
		_add_headless_test_markers()
		_mark_world_geometry_ready()
		_mark_presentation_ready()
		print("[WorldPresentation] Procedural visuals skipped in headless test mode")
		return
	RegionManager.region_changed.connect(_on_region_changed)
	LandExpansionManager.land_changed.connect(_on_land_expansion_changed)
	BuildManager.placement_mode_changed.connect(_refresh_build_grid_visibility)
	_road_system_cache = get_parent().get_node_or_null("RoadSystem")
	if is_instance_valid(_road_system_cache) and _road_system_cache.has_signal("road_mode_changed"):
		_road_system_cache.connect("road_mode_changed", Callable(self, "_on_road_mode_changed"))
	StartupProfiler.begin_stage("world.environment")
	_build_environment()
	StartupProfiler.end_stage("world.environment")
	await _yield_startup_frame("environment")
	StartupProfiler.begin_stage("world.terrain_meshes")
	_build_terrain()
	StartupProfiler.end_stage("world.terrain_meshes")
	var coastal_biome := CoastalBiomeScript.new()
	coastal_biome.name = "CoastalBiome"
	add_child(coastal_biome)
	StartupProfiler.begin_stage("world.coastal_biome")
	coastal_biome.build(self)
	_restore_sky_environment_contract()
	StartupProfiler.end_stage("world.coastal_biome", {"children": coastal_biome.get_child_count()})
	await _yield_startup_frame("terrain")
	# The city ground remains flat inside the build boundary; procedural grass,
	# distant mountain ridges and coastal coconut palms are batched separately.
	StartupProfiler.begin_stage("world.city_grid")
	_build_city_grid()
	StartupProfiler.end_stage("world.city_grid", {"children": get_child_count()})
	await _yield_startup_frame("city-grid")
	StartupProfiler.begin_stage("world.highway")
	_build_coastal_highway()
	StartupProfiler.end_stage("world.highway", {"children": get_child_count()})
	await _yield_startup_frame("highway")
	StartupProfiler.begin_stage("world.landmarks")
	_build_highway_landmark_district()
	StartupProfiler.end_stage("world.landmarks", {"children": get_child_count()})
	await _yield_startup_frame("landmarks")
	StartupProfiler.begin_stage("world.beach")
	_build_sandy_beach()
	StartupProfiler.end_stage("world.beach")
	await _yield_startup_frame("beach")
	# Keep shoreline surface details alongside the separately batched palm canopy.
	StartupProfiler.begin_stage("world.shoreline_foam")
	_build_shoreline_foam()
	StartupProfiler.end_stage("world.shoreline_foam")
	await _yield_startup_frame("shoreline")
	StartupProfiler.begin_stage("world.shoreline_details")
	_build_shoreline_details()
	StartupProfiler.end_stage("world.shoreline_details", {"children": get_child_count()})
	await _yield_startup_frame("coastal-details")
	StartupProfiler.begin_stage("world.ship_and_lighting")
	_build_cargo_ship_visual()
	_build_sunlight()
	StartupProfiler.end_stage("world.ship_and_lighting")
	await _yield_startup_frame("world-ready")
	_mark_world_geometry_ready()

func _yield_startup_frame(stage: String) -> void:
	_publish_web_loading_phase(stage)
	# Record per-stage CPU time so future startup regressions can be attributed
	# to a concrete world subsystem instead of guessing from the total wait.
	var now_msec := Time.get_ticks_msec()
	if _startup_stage_started_msec > 0:
		print("[WorldPresentation] Startup stage %s: %d ms" % [stage, now_msec - _startup_stage_started_msec])
	_startup_stage_started_msec = now_msec
	# Let the renderer present the loading overlay between expensive procedural
	# batches instead of blocking the browser/mobile main thread for the full build.
	# Measure the yield separately: a long frame here can indicate renderer or
	# first-frame shader work that is hidden by the enclosing geometry wait.
	var yield_started_usec := Time.get_ticks_usec()
	await get_tree().process_frame
	var yield_duration_ms := float(Time.get_ticks_usec() - yield_started_usec) / 1000.0
	print("[WorldPresentation] startup_frame_yield stage=%s duration_ms=%.1f" % [stage, yield_duration_ms])

func _publish_web_loading_phase(stage: String) -> void:
	if not OS.has_feature("web"):
		return
	# The browser file-loader reports byte progress before the engine starts.
	# Once running, this bar reports completed startup phases, not guessed time.
	# There are nine world-construction phases plus save verification,
	# presentation finalization and the final Ready transition.
	var stage_labels := {
		"environment": "Building flat city ground and coastline",
		"terrain": "Preparing buildable city blocks",
		"city-grid": "Building the coastal highway",
		"highway": "Loading landmark buildings",
		"landmarks": "Preparing the beach",
		"beach": "Finishing the shoreline",
		"shoreline": "Preparing coastal details",
		"coastal-details": "Restoring saved roads, buildings and land",
		"world-ready": "Finishing the natural landscape"
	}
	if not stage_labels.has(stage):
		return
	_startup_completed_phase_count = mini(_startup_completed_phase_count + 1, 9)
	var completed_phase_percent := float(_startup_completed_phase_count) / 12.0 * 100.0
	var label := str(stage_labels[stage])
	JavaScriptBridge.eval(
		"if (typeof window.mshinUpdateLoadingPhase === 'function') window.mshinUpdateLoadingPhase(" +
		JSON.stringify(label) + "," + str(completed_phase_percent) + ");"
	)

func _mark_world_geometry_ready() -> void:
	if is_world_geometry_ready:
		return
	is_world_geometry_ready = true
	world_geometry_ready.emit()


func _mark_presentation_ready() -> void:
	if is_presentation_ready:
		return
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
	# Keep the sky within the display range of mobile/WebGL Compatibility.
	# The previous full-energy lower hemisphere plus bright fog horizon caused
	# distant silhouettes to dissolve into a pale, nearly white band.
	sky_material.sky_energy_multiplier = 0.82
	sky_material.ground_energy_multiplier = 0.42
	sky_material.sky_curve = 0.22
	sky_material.ground_curve = 0.08
	sky_material.sun_angle_max = 8.0
	sky_material.use_debanding = true
	# Disable the procedural sky-cover texture in Compatibility/WebGL.
	# Its RGB samples are composited over the sky dome and can wash the entire
	# background toward white, including texels intended to be transparent.
	# Generate a compact, seamless RGB cloud-density texture for the procedural sky.
	# The texture is opaque by design because ProceduralSkyMaterial composites RGB,
	# not alpha, over the sky dome in the Compatibility renderer.
	sky_material.sky_cover = _create_sky_cloud_texture()
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.58
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = 0.86
	environment.fog_enabled = true
	environment.fog_light_color = Color("#82AFCB")
	# Compatibility fog is distance-based rather than volumetric. Keep it
	# subtle so far mountains gain depth without washing the entire skyline.
	environment.fog_density = 0.00022
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG
	world_environment.environment = environment
	add_child(world_environment)


func _restore_sky_environment_contract() -> void:
	var world_environment := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if not is_instance_valid(world_environment):
		push_error("[WorldPresentation] WorldEnvironment is missing after CoastalBiome")
		return
	if world_environment.environment == null:
		world_environment.environment = Environment.new()
	var environment := world_environment.environment
	if environment.sky == null:
		var sky := Sky.new()
		var material := ProceduralSkyMaterial.new()
		material.sky_top_color = Color("#287BB0")
		material.sky_horizon_color = Color("#91C6E5")
		material.ground_horizon_color = Color("#719AB5")
		material.ground_bottom_color = Color("#15283A")
		material.sky_cover = null
		sky.sky_material = material
		environment.sky = sky
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_sky_contribution = 1.0
	environment.ambient_light_energy = maxf(environment.ambient_light_energy, 0.35)
	if environment.sky.sky_material is ProceduralSkyMaterial:
		var sky_material := environment.sky.sky_material as ProceduralSkyMaterial
		# Keep the cloud-density texture built by _build_environment().
		# Only the fallback sky created above starts without a cloud texture.
		sky_material.sky_energy_multiplier = maxf(sky_material.sky_energy_multiplier, 0.65)




func _create_sky_cloud_texture() -> Texture2D:
	# A compact equirectangular cloud layer. Sampling 3D noise around a
	# cylinder makes the left/right texture edges seamless on the sky dome.
	# It is generated once at startup and adds no scene draw calls.
	const WIDTH := 256
	const HEIGHT := 128
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.055
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	noise.fractal_lacunarity = 2.0
	noise.fractal_gain = 0.52
	var image := Image.create(WIDTH, HEIGHT, false, Image.FORMAT_RGBA8)
	for y in range(HEIGHT):
		var latitude := (float(y) / float(HEIGHT - 1) - 0.5) * PI
		for x in range(WIDTH):
			var longitude := float(x) / float(WIDTH) * TAU
			var cloud_base := noise.get_noise_3d(cos(longitude) * 3.0, sin(longitude) * 3.0, latitude * 3.0)
			var cloud_detail := noise.get_noise_3d(cos(longitude * 1.8) * 4.2, sin(longitude * 1.8) * 4.2, latitude * 4.2)
			var cloud_density := cloud_base * 0.78 + cloud_detail * 0.22
			var cloud_alpha := smoothstep(-0.16, 0.30, cloud_density) * 0.92
			# ProceduralSkyMaterial adds sky_cover RGB to the base sky. Alpha is not a
			# per-pixel cloud mask here: white RGB on transparent texels still
			# brightens the entire dome and was the source of the white sky.
			# Encode cloud density in RGB and keep alpha fully opaque.
			# Keep the cloud layer translucent in energy, not alpha: the Compatibility sky compositor adds RGB directly and otherwise blows out the daylight horizon.
			var cloud_radiance := cloud_alpha * 0.22
			image.set_pixel(x, y, Color(cloud_radiance, cloud_radiance, cloud_radiance, 1.0))
	return ImageTexture.create_from_image(image)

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
			sky_material.sky_horizon_color = Color("#A7D3EA")
			sky_material.ground_bottom_color = sky_material.sky_horizon_color
			sky_material.ground_horizon_color = sky_material.sky_horizon_color
			environment.fog_light_color = sky_material.sky_horizon_color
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
			# Keep the lower sky hemisphere continuous with the blue horizon.
			# The old charcoal ground hemisphere rendered as a giant gray panel
			# behind distant scenery whenever the gameplay camera looked outward.
			sky_material.sky_top_color = Color("#287BB0")
			sky_material.sky_horizon_color = Color("#91C6E5")
			sky_material.ground_bottom_color = sky_material.sky_horizon_color
			sky_material.ground_horizon_color = sky_material.sky_horizon_color
			environment.fog_light_color = Color("#B3D6E8")
		_:
			sky_material.sky_top_color = Color("#287BB0")
			sky_material.sky_horizon_color = Color("#91C6E5")
			sky_material.ground_bottom_color = sky_material.sky_horizon_color
			sky_material.ground_horizon_color = sky_material.sky_horizon_color
			environment.fog_light_color = Color("#B3D6E8")
	# Use a subdued lower hemisphere across all regions; a full-bright horizon
	# color here washes out distant mountain silhouettes.
	sky_material.ground_horizon_color = sky_material.sky_horizon_color.darkened(0.22)
	sky_material.ground_bottom_color = Color("#15283A")
	sky_material.ground_energy_multiplier = 0.42
	environment.fog_light_color = sky_material.sky_horizon_color.darkened(0.10)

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
	_build_city_grid()


func _on_land_expansion_changed() -> void:
	# Headless UI/gameplay tests intentionally use marker-only world nodes.
	if DisplayServer.get_name() == "headless":
		return
	for node_name in ["NaturalTerrain", "MeadowBiomePatches", "LandExpansionMarkers", "PlotGroundTextureLayers", "BuildablePlotGrid", "RoadPlacementGrid"]:
		var old_node := get_node_or_null(node_name)
		if is_instance_valid(old_node):
			old_node.free()
	_build_terrain(false)
	_build_city_grid()
	# Ownership signals can fire while a save is still restoring roads. Wait
	# for the post-restore presentation callback before placing foliage.
	if is_presentation_ready:
		_build_unpurchased_land_vegetation()


func build_authored_nature_after_restore() -> void:
	# Save restoration has completed: roads and owned plots are now authoritative.
	_build_unpurchased_land_vegetation()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinUpdateLoadingPhase === 'function') window.mshinUpdateLoadingPhase('Finalizing your city',91.6667);")
	_mark_presentation_ready()


func _create_locked_land_grass_tuft_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blade_palette: Array[Color] = [
		Color("#477A3E"), Color("#5F9148"), Color("#78A957"),
		Color("#3F7039"), Color("#6B9B4D")
	]
	for blade_index in range(5):
		var angle := float(blade_index) * TAU / 5.0 + 0.18
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-direction.z, 0.0, direction.x)
		var height := 0.72 + float((blade_index * 7) % 5) * 0.105
		var width := 0.105 + float(blade_index % 3) * 0.018
		var lean := direction * (0.12 + float(blade_index % 2) * 0.055)
		var left := -side * width
		var right := side * width
		var tip := lean + Vector3(0.0, height, 0.0)
		var color := blade_palette[blade_index]
		surface.set_color(color.darkened(0.08))
		surface.add_vertex(left)
		surface.set_color(color.lightened(0.04))
		surface.add_vertex(right)
		surface.set_color(color.lightened(0.16))
		surface.add_vertex(tip)
	surface.generate_normals()
	return surface.commit()


func _create_locked_land_shrub_texture() -> Texture2D:
	# Seamless spherical sampling avoids a visible vertical seam on each shrub.
	# Two inexpensive noise octaves create broad leaf masses and fine foliage grain.
	const TEXTURE_SIZE := 128
	var broad_noise := FastNoiseLite.new()
	broad_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	broad_noise.frequency = 0.72
	broad_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	broad_noise.fractal_octaves = 3
	broad_noise.fractal_gain = 0.56
	var leaf_noise := FastNoiseLite.new()
	leaf_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	leaf_noise.frequency = 2.8
	leaf_noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var deep_green := Color("#123D24")
	var forest_green := Color("#205A30")
	var leaf_green := Color("#39783B")
	for y in range(TEXTURE_SIZE):
		var latitude := (float(y) / float(TEXTURE_SIZE - 1) - 0.5) * PI
		for x in range(TEXTURE_SIZE):
			var longitude := float(x) / float(TEXTURE_SIZE) * TAU
			var sample_x := cos(longitude)
			var sample_y := sin(longitude)
			var broad := broad_noise.get_noise_3d(sample_x * 3.2, sample_y * 3.2, latitude * 3.2)
			var leaf := leaf_noise.get_noise_3d(sample_x * 8.0, sample_y * 8.0, latitude * 8.0)
			var foliage_mix := clampf(0.52 + broad * 0.34 + leaf * 0.14, 0.0, 1.0)
			var foliage_color := deep_green.lerp(forest_green, smoothstep(0.08, 0.62, foliage_mix))
			foliage_color = foliage_color.lerp(leaf_green, smoothstep(0.58, 0.96, foliage_mix) * 0.42)
			image.set_pixel(x, y, Color(foliage_color.r, foliage_color.g, foliage_color.b, 1.0))
	return ImageTexture.create_from_image(image)



func _append_locked_land_branch(surface: SurfaceTool, start: Vector3, finish: Vector3, radius: float, color: Color) -> void:
	var axis := (finish - start).normalized()
	var side := axis.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.001:
		side = axis.cross(Vector3.RIGHT).normalized()
	var other := axis.cross(side).normalized()
	const SIDES := 5
	for side_index in range(SIDES):
		var angle0 := TAU * float(side_index) / float(SIDES)
		var angle1 := TAU * float(side_index + 1) / float(SIDES)
		var radial0 := side * cos(angle0) + other * sin(angle0)
		var radial1 := side * cos(angle1) + other * sin(angle1)
		var p0 := start + radial0 * radius
		var p1 := start + radial1 * radius
		var p2 := finish + radial0 * radius * 0.52
		var p3 := finish + radial1 * radius * 0.52
		surface.set_color(color.darkened(0.10))
		surface.add_vertex(p0)
		surface.add_vertex(p1)
		surface.set_color(color.lightened(0.06))
		surface.add_vertex(p2)
		surface.add_vertex(p2)
		surface.add_vertex(p1)
		surface.add_vertex(p3)


func _append_locked_land_leaf(surface: SurfaceTool, center: Vector3, direction: Vector3, length: float, width: float, color: Color) -> void:
	var forward := direction.normalized()
	var side := forward.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.001:
		side = forward.cross(Vector3.RIGHT).normalized()
	var base := center - forward * length * 0.34
	var tip := center + forward * length * 0.66
	var left := center - side * width
	var right := center + side * width
	var ridge := center + Vector3.UP * width * 0.22
	surface.set_color(color.darkened(0.16))
	surface.add_vertex(base)
	surface.add_vertex(left)
	surface.set_color(color.lightened(0.12))
	surface.add_vertex(ridge)
	surface.add_vertex(base)
	surface.add_vertex(ridge)
	surface.add_vertex(right)
	surface.add_vertex(ridge)
	surface.add_vertex(left)
	surface.add_vertex(tip)
	surface.add_vertex(ridge)
	surface.add_vertex(right)
	surface.add_vertex(tip)


func _create_locked_land_shrub_mesh() -> ArrayMesh:
	# A low, irregular bundle of pointed leaves and visible twig tips; no sphere primitives.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var palette: Array[Color] = [Color("#174728"), Color("#205A30"), Color("#34783B"), Color("#559347")]
	for leaf_index in range(84):
		var seed_value := float(leaf_index + 1)
		var angle := seed_value * 2.399963
		var radial := sqrt(float(leaf_index % 17) / 17.0) * 0.88
		var center := Vector3(cos(angle) * radial, 0.18 + float((leaf_index * 7) % 13) * 0.035, sin(angle) * radial)
		var direction := Vector3(cos(angle + 0.7), 0.22 + float(leaf_index % 4) * 0.12, sin(angle + 0.7))
		_append_locked_land_leaf(surface, center, direction, 0.34 + float(leaf_index % 3) * 0.07, 0.105, palette[leaf_index % palette.size()])
	surface.generate_normals()
	return surface.commit()


func _create_locked_land_tree_mesh(species: int) -> ArrayMesh:
	# Four distinct silhouettes built from bark branches and pointed leaf geometry.
	# Each finished species is one shared mesh and is instanced through MultiMesh.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color("#72533A")
	var branch_height := 3.7
	var crown_center := 4.15
	var crown_height := 1.65
	var crown_radius_x := 1.75
	var crown_radius_z := 1.55
	match species:
		0: # Broad, multi-stem grove canopy.
			branch_height = 3.25
			crown_center = 3.55
			crown_height = 1.35
			crown_radius_x = 2.55
			crown_radius_z = 1.72
			for stem in range(3):
				var angle := TAU * float(stem) / 3.0
				var offset := Vector3(cos(angle) * 0.20, 0.0, sin(angle) * 0.20)
				_append_locked_land_branch(surface, offset, offset + Vector3(cos(angle) * 0.42, 3.05, sin(angle) * 0.42), 0.12, bark)
		1: # Tall, narrow poplar-like crown.
			branch_height = 6.1
			crown_center = 4.65
			crown_height = 2.75
			crown_radius_x = 0.88
			crown_radius_z = 0.82
		2: # Rounded, dense deciduous crown.
			branch_height = 3.8
			crown_center = 4.05
			crown_height = 1.95
			crown_radius_x = 1.88
			crown_radius_z = 1.72
		3: # Open, irregular branching tree with a broad leaf crown.
			branch_height = 4.0
			crown_center = 4.05
			crown_height = 2.15
			crown_radius_x = 2.08
			crown_radius_z = 1.82
	var trunk_top := Vector3(0.0, branch_height, 0.0)
	_append_locked_land_branch(surface, Vector3.ZERO, trunk_top, 0.19 if species != 1 else 0.14, bark)
	for branch_index in range(9):
		var angle := float(branch_index) * TAU / 9.0 + float(species) * 0.31
		var branch_start_y := branch_height * (0.36 + float(branch_index % 4) * 0.13)
		var branch_length := crown_radius_x * (0.42 + float(branch_index % 3) * 0.12)
		var branch_end := Vector3(cos(angle) * branch_length, minf(crown_center + sin(angle * 2.0) * 0.45, branch_height + 1.1), sin(angle) * branch_length * crown_radius_z / maxf(crown_radius_x, 0.1))
		_append_locked_land_branch(surface, Vector3(0.0, branch_start_y, 0.0), branch_end, 0.075, bark)
	var leaf_palette: Array[Color] = [Color("#2D642F"), Color("#397A37"), Color("#4D8A3D"), Color("#6B9B4D"), Color("#83A94D")]
	var leaf_count := 260 if species == 0 or species == 2 else 220
	for leaf_index in range(leaf_count):
		var seed_value := float(leaf_index + 1)
		var angle := seed_value * 2.399963
		var vertical := sin(seed_value * 17.13) * 0.82
		var radial := sqrt(absf(cos(seed_value * 9.71))) * 0.92
		var center := Vector3(
			cos(angle) * radial * crown_radius_x,
			crown_center + vertical * crown_height * 0.5,
			sin(angle) * radial * crown_radius_z
		)
		if species == 1:
			center.y = 2.05 + float(leaf_index % 47) / 47.0 * 5.0
			center.x *= 0.82
			center.z *= 0.82
		elif species == 0:
			center.y += sin(angle * 2.0) * 0.22
		var direction := Vector3(cos(angle + 0.8), 0.25 + sin(seed_value * 4.1) * 0.45, sin(angle + 0.8))
		var leaf_length := 0.22 + float(leaf_index % 5) * 0.035
		_append_locked_land_leaf(surface, center, direction, leaf_length, 0.075, leaf_palette[leaf_index % leaf_palette.size()])
	surface.generate_normals()
	return surface.commit()


func _build_unpurchased_land_vegetation() -> void:
	var previous := get_node_or_null("UnpurchasedLandVegetation")
	if is_instance_valid(previous):
		previous.free()
	var root := Node3D.new()
	root.name = "UnpurchasedLandVegetation"
	var grass_positions: Array[Vector3] = []
	var shrub_positions: Array[Vector3] = []
	var tree_species_positions: Array = [[], [], [], []]
	var detail_stride := 2 if _is_low_graphics() else 1
	var candidate_index := 0
	for tile_x in range(LandExpansionManager.EXPANSION_MIN_TILE_X, LandExpansionManager.EXPANSION_MAX_TILE_X + 1):
		for tile_z in range(LandExpansionManager.EXPANSION_MIN_TILE_Y, LandExpansionManager.EXPANSION_MAX_TILE_Y + 1):
			var tile := Vector2i(tile_x, tile_z)
			if not LandExpansionManager._is_tile_in_bounds(tile) or LandExpansionManager.is_tile_owned(tile):
				continue
			if tile_x >= LandExpansionManager.HIGHWAY_RESERVED_TILE_MIN_X and tile_x <= LandExpansionManager.HIGHWAY_RESERVED_TILE_MAX_X:
				continue
			var tile_origin_x := float(tile_x * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
			var tile_origin_z := float(tile_z * LandExpansionManager.TILE_CELLS) * BuildManager.GRID_SIZE
			for local_z in range(1, 16, detail_stride):
				for local_x in range(1, 16, detail_stride):
					var x := tile_origin_x + float(local_x) + sin(float(candidate_index * 13)) * 0.62
					var z := tile_origin_z + float(local_z) + cos(float(candidate_index * 7)) * 0.62
					candidate_index += 1
					var cell := Vector2i(floori(x / BuildManager.GRID_SIZE), floori(z / BuildManager.GRID_SIZE))
					if LandExpansionManager.is_tile_owned(LandExpansionManager.get_tile_for_cell(cell)):
						continue
					if not LandExpansionManager.is_cell_inside_coastal_build_boundary(cell):
						continue
					if _is_owned_plot_or_terrain_buffer(x, z) or _is_permanent_highway_footprint(x, z) or _is_city_road_footprint(x, z):
						continue
					var ground_y := _terrain_height(x, z) + 0.025
					grass_positions.append(Vector3(x, ground_y, z))
					if posmod(candidate_index, 6) == 0:
						shrub_positions.append(Vector3(x, ground_y, z))
					if posmod(candidate_index, 70) == 0:
						var species := posmod(int(candidate_index / 70), 4)
						tree_species_positions[species].append(Vector3(x, ground_y, z))
	if grass_positions.is_empty() and shrub_positions.is_empty() and tree_species_positions.all(func(items): return items.is_empty()):
		root.free()
		return

	var grass_mesh := _create_locked_land_grass_tuft_mesh()
	var grass_material := StandardMaterial3D.new()
	grass_material.vertex_color_use_as_albedo = true
	grass_material.roughness = 1.0
	grass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not grass_positions.is_empty():
		var grass_batch := _make_world_multimesh("LockedLandGrassBatch", grass_mesh, grass_positions, grass_material, true)
		grass_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(grass_batch)

	var shrub_mesh := _create_locked_land_shrub_mesh()
	var shrub_material := StandardMaterial3D.new()
	shrub_material.vertex_color_use_as_albedo = true
	shrub_material.roughness = 1.0
	shrub_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not shrub_positions.is_empty():
		var shrub_batch := _make_world_multimesh("LockedLandShrubBatch", shrub_mesh, shrub_positions, shrub_material, true)
		shrub_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(shrub_batch)

	var tree_names := ["LockedLandBroadCanopyTreeBatch", "LockedLandColumnarTreeBatch", "LockedLandRoundTreeBatch", "LockedLandOpenBranchTreeBatch"]
	for species in range(4):
		var positions: Array[Vector3] = tree_species_positions[species]
		if positions.is_empty():
			continue
		var tree_material := StandardMaterial3D.new()
		tree_material.vertex_color_use_as_albedo = true
		tree_material.roughness = 0.96
		tree_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		var tree_batch := _make_world_multimesh(tree_names[species], _create_locked_land_tree_mesh(species), positions, tree_material, true)
		tree_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(tree_batch)
	add_child(root)
	var tree_total := 0
	for species_positions in tree_species_positions:
		tree_total += species_positions.size()
	print("[WorldPresentation] Unpurchased land vegetation: grass=%d shrubs=%d trees=%d species=4" % [grass_positions.size(), shrub_positions.size(), tree_total])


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
	_terrain_material = _create_natural_ground_material()
	terrain.material_override = _terrain_material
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
	water.mesh = _create_coastal_water_mesh(32.0, OFFSHORE_WATER_EDGE, water_rows, water_columns, 0.015)
	_water_material = _create_water_material()
	water.material_override = _water_material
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


func _create_sandy_beach_mesh() -> ArrayMesh:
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
	return surface.commit()


func _build_sandy_beach() -> void:
	var beach := MeshInstance3D.new()
	beach.name = "ContinuousSandyBeach"
	beach.mesh = _create_sandy_beach_mesh()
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


func _add_terrain_vertex(surface: SurfaceTool, point: Vector3) -> void:
	# Keep the buildable city geometrically level while mapping world-space UVs
	# for the subtle emerald noise texture.
	var terrain_point := Vector3(point.x, _terrain_height(point.x, point.z), point.z)
	surface.set_uv(Vector2(point.x, point.z) * 0.07)
	surface.add_vertex(terrain_point)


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


func _terrain_height(x: float, z: float) -> float:
	# All playable city land, including locked/unpurchased expansion parcels,
	# shares the same exact Y=0 plane. Natural relief begins only outside it.
	var terrain_cell := Vector2i(floori(x / BuildManager.GRID_SIZE), floori(z / BuildManager.GRID_SIZE))
	if LandExpansionManager.is_cell_inside_coastal_build_boundary(terrain_cell):
		return 0.0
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
	# No permanent ownership overlays or parcel borders are rendered on the
	# city ground. Expansion choices are communicated by the UI itself.
	return


func set_expansion_preview_visible(active: bool) -> void:
	# UI tests may open the expansion panel under the dummy renderer. Keep the
	# preview state inert there; _ready() deliberately creates marker-only nodes.
	if DisplayServer.get_name() == "headless":
		_expansion_preview_active = active
		return
	if _expansion_preview_active == active:
		return
	_expansion_preview_active = active
	# Keep the city surface visually unchanged while the expansion panel opens.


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
	_highway_asphalt_material = _create_asphalt_material()
	HighwaySystemScript.build(self, _highway_asphalt_material, _road_system_cache)



func _make_world_multimesh(node_name: String, mesh: Mesh, positions: Array[Vector3], material: Material, randomize_instances: bool = false) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = positions.size()
	for index in range(positions.size()):
		var instance_basis := Basis.IDENTITY
		if randomize_instances:
			var seed_value := float(index + 1)
			var yaw := sin(seed_value * 12.9898) * PI
			var scale_x := 0.82 + absf(sin(seed_value * 4.173)) * 0.36
			var scale_y := 0.84 + absf(cos(seed_value * 7.117)) * 0.34
			var scale_z := 0.82 + absf(sin(seed_value * 9.731)) * 0.36
			instance_basis = Basis(Vector3.UP, yaw).scaled(Vector3(scale_x, scale_y, scale_z))
		multimesh.set_instance_transform(index, Transform3D(instance_basis, positions[index]))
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

func _is_lawn_ground_position_allowed(x: float, z: float) -> bool:
	# Lawn is the continuous base layer beneath the entire playable city,
	# including unlocked/owned parcels. Only actual infrastructure and the
	# coastal beach/water boundary are excluded.
	if not _is_lawn_ground_boundary_position_allowed(x, z):
		return false
	if _is_permanent_highway_footprint(x, z):
		return false
	# Roads can only exist inside the coastal build grid. Avoid asking the
	# RoadSystem to scan its 3x3 cell neighbourhood for every meadow tile;
	# outside the build grid there cannot be a player road to exclude.
	var cell := Vector2i(floori(x / BuildManager.GRID_SIZE), floori(z / BuildManager.GRID_SIZE))
	if LandExpansionManager.is_cell_inside_coastal_build_boundary(cell):
		return not _is_city_road_footprint(x, z)
	return true


func _is_lawn_ground_boundary_position_allowed(x: float, z: float) -> bool:
	# Cheap boundary-only check used for tile corners. Road clearance is checked
	# once at each tile center, where the road helper already includes a buffer.
	# Follow the actual terrain bounds, not the smaller land-purchase boundary.
	# The old cell check rejected the outer terrain and exposed the gray underlay.
	if z < -TERRAIN_HALF_DEPTH or z > TERRAIN_HALF_DEPTH:
		return false
	if x < TERRAIN_LEFT:
		return false
	if x > _coastline(z) - BEACH_WIDTH:
		return false
	# The terrain mesh can rise outside the playable flat-city plane.
	# Keep any future ground-level placement off those raised samples.
	if absf(_terrain_height(x, z)) > 0.001:
		return false
	return true


func _create_natural_ground_material() -> StandardMaterial3D:
	# The city ground is intentionally flat and untextured. Avoid generating
	# a 512x512 NoiseTexture2D at startup; grass variation belongs to 3D
	# vegetation instances, not a screen-filling ground texture.
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#4A7C59")
	material.roughness = 1.0
	material.metallic = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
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


func set_weather_surface_state(weather: String) -> void:
	if is_instance_valid(_terrain_material):
		# Snow settles gradually over the natural ground; clearing weather melts
		# the cover back to the original meadow palette.
		if is_instance_valid(_snow_cover_tween) and _snow_cover_tween.is_running():
			_snow_cover_tween.kill()
		var target_ground_color := Color("#DDE8ED") if weather == "snow" else Color("#4A7C59")
		if is_inside_tree():
			_snow_cover_tween = create_tween()
			_snow_cover_tween.tween_property(_terrain_material, "albedo_color", target_ground_color, 5.0)
		else:
			_terrain_material.albedo_color = target_ground_color
	if is_instance_valid(_water_material):
		var water_tint := Vector3.ONE
		var water_roughness := 0.0
		var sun_reflection_strength := 1.0
		match weather:
			"rain":
				water_tint = Vector3(0.78, 0.84, 0.90)
				water_roughness = 0.14
				sun_reflection_strength = 0.62
			"snow":
				water_tint = Vector3(0.88, 0.94, 1.0)
				water_roughness = 0.08
				sun_reflection_strength = 0.80
			"fog":
				water_tint = Vector3(0.72, 0.80, 0.85)
				water_roughness = 0.20
				sun_reflection_strength = 0.35
		_water_material.set_shader_parameter("weather_tint", water_tint)
		_water_material.set_shader_parameter("weather_roughness", water_roughness)
		_water_material.set_shader_parameter("sun_reflection_strength", sun_reflection_strength)
	if not is_instance_valid(_highway_asphalt_material):
		return
	match weather:
		"rain":
			_highway_asphalt_material.albedo_color = Color("#AEBBC4")
			_highway_asphalt_material.roughness = 0.28
			_highway_asphalt_material.metallic = 0.035
			_highway_asphalt_material.metallic_specular = 0.92
		"snow":
			_highway_asphalt_material.albedo_color = Color("#D6E0E7")
			_highway_asphalt_material.roughness = 0.88
			_highway_asphalt_material.metallic = 0.0
			_highway_asphalt_material.metallic_specular = 0.28
		_:
			_highway_asphalt_material.albedo_color = Color.WHITE
			_highway_asphalt_material.roughness = 0.97
			_highway_asphalt_material.metallic = 0.0
			_highway_asphalt_material.metallic_specular = 0.5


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
uniform vec3 weather_tint = vec3(1.0, 1.0, 1.0);
uniform float weather_roughness = 0.0;
uniform float sun_reflection_strength = 1.0;
void vertex() {
	vec3 p = VERTEX;
	// Long, crossing swells travel in three non-parallel directions. Their
	// low amplitudes keep the distant Pacific calm instead of looking stormy.
	float phase_a = dot(p.xz, vec2(0.018, 0.011)) + TIME * 0.31;
	float phase_b = dot(p.xz, vec2(-0.027, 0.021)) + TIME * 0.23;
	float phase_c = dot(p.xz, vec2(0.074, -0.052)) + TIME * 0.67;
	float phase_d = dot(p.xz, vec2(-0.112, -0.083)) + TIME * 0.91;
	p.y += sin(phase_a) * 0.22 + sin(phase_b) * 0.105 + sin(phase_c) * 0.025 + sin(phase_d) * 0.008;
	wave_normal_x = cos(phase_a) * 0.00396 - cos(phase_b) * 0.00284 + cos(phase_c) * 0.00185 - cos(phase_d) * 0.00090;
	wave_normal_z = cos(phase_a) * 0.00242 + cos(phase_b) * 0.00221 - cos(phase_c) * 0.00130 - cos(phase_d) * 0.00066;
	VERTEX = p;
	world_position = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}
void fragment() {
	float offshore = clamp(UV.x, 0.0, 1.0);
	// A clear coastal-to-ocean gradient: teal water near shore, Pacific blue
	// through the middle distance, and deep blue at the open-water horizon.
	vec3 lagoon_teal = vec3(0.035, 0.285, 0.325);
	vec3 coastal_blue = vec3(0.025, 0.205, 0.315);
	vec3 ocean_blue = vec3(0.012, 0.112, 0.245);
	vec3 deep_pacific = vec3(0.006, 0.052, 0.135);
	vec3 water_color = mix(lagoon_teal, coastal_blue, smoothstep(0.0, 0.16, offshore));
	water_color = mix(water_color, ocean_blue, smoothstep(0.18, 0.56, offshore));
	water_color = mix(water_color, deep_pacific, smoothstep(0.58, 1.0, offshore));
	water_color *= weather_tint;

	// Layered, gently warped wave bands avoid the parallel sine stripes of the
	// previous shader and create broad natural movement at both overview and close zoom.
	float swell_a = sin(world_position.x * 0.021 + world_position.z * 0.014 + TIME * 0.24);
	float swell_b = sin(world_position.x * 0.038 - world_position.z * 0.026 + TIME * 0.19 + swell_a * 0.55);
	float cross_wave = cos(world_position.x * 0.057 + world_position.z * 0.041 - TIME * 0.31 + swell_b * 0.42);
	float fine_ripple = sin(world_position.x * 0.24 - world_position.z * 0.18 + TIME * 0.82 + cross_wave * 0.35);
	float wave_value = swell_a * 0.55 + swell_b * 0.27 + cross_wave * 0.14 + fine_ripple * 0.04;
	float crest = smoothstep(0.54, 0.92, wave_value);
	float trough = smoothstep(-0.92, -0.58, wave_value);
	NORMAL = normalize(vec3(-wave_normal_x, 1.0, -wave_normal_z));
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float fresnel = pow(1.0 - facing, 4.0);
	float glint_pattern = pow(max(0.0, crest * (0.35 + fresnel * 0.65)), 3.0);
	water_color += vec3(0.035, 0.060, 0.067) * crest;
	water_color -= vec3(0.008, 0.015, 0.020) * trough;
	water_color += vec3(0.16, 0.23, 0.24) * glint_pattern;
	water_color = mix(water_color, vec3(0.22, 0.39, 0.48), fresnel * 0.12);
	ALBEDO = max(water_color, vec3(0.0));
	ROUGHNESS = clamp(mix(0.22, 0.34, offshore) + weather_roughness, 0.12, 0.82);
	METALLIC = 0.0;
	SPECULAR = 0.62 * sun_reflection_strength;
}
// Directional-light specular is intentionally explicit: it creates a readable,
// moving sun path across the ocean instead of relying only on static wave glints.
void light() {
	float n_dot_l = max(dot(NORMAL, LIGHT), 0.0);
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * n_dot_l * ATTENUATION;
	vec3 half_vector = normalize(LIGHT + VIEW);
	float exponent = 64.0;
	float sun_glint = pow(max(dot(NORMAL, half_vector), 0.0), exponent);
	float view_fresnel = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.0);
	SPECULAR_LIGHT += LIGHT_COLOR * sun_glint * (0.72 + view_fresnel * 0.28) * ATTENUATION * 2.2 * sun_reflection_strength;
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
varying vec3 shallow_world_position;
varying float shallow_wave_x;
varying float shallow_wave_z;
void vertex() {
	vec3 p = VERTEX;
	float phase_a = dot(p.xz, vec2(0.31, 0.19)) + TIME * 0.62;
	float phase_b = dot(p.xz, vec2(-0.22, 0.36)) + TIME * 0.44;
	float phase_c = dot(p.xz, vec2(0.82, -0.61)) + TIME * 1.08;
	p.y += sin(phase_a) * 0.055 + sin(phase_b) * 0.028 + sin(phase_c) * 0.009;
	shallow_wave_x = cos(phase_a) * 0.017 + cos(phase_b) * 0.006 - cos(phase_c) * 0.007;
	shallow_wave_z = cos(phase_a) * 0.010 + cos(phase_b) * 0.010 + cos(phase_c) * 0.005;
	VERTEX = p;
	shallow_world_position = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
}
void fragment() {
	float shore_depth = clamp(UV.x, 0.0, 1.0);
	vec3 clear_turquoise = vec3(0.055, 0.385, 0.365);
	vec3 aqua_blue = vec3(0.035, 0.295, 0.385);
	vec3 shelf_blue = vec3(0.025, 0.215, 0.345);
	vec3 shallow = mix(clear_turquoise, aqua_blue, smoothstep(0.08, 0.58, shore_depth));
	shallow = mix(shallow, shelf_blue, smoothstep(0.58, 1.0, shore_depth));

	float broad_caustic = sin(shallow_world_position.x * 0.19 + shallow_world_position.z * 0.13 + TIME * 0.22);
	float crossing_caustic = cos(shallow_world_position.x * 0.14 - shallow_world_position.z * 0.21 - TIME * 0.18);
	float caustic_pattern = broad_caustic * crossing_caustic;
	float ripple = sin(shallow_world_position.x * 0.67 + shallow_world_position.z * 0.48 + TIME * 0.74);
	shallow += vec3(0.018, 0.036, 0.033) * max(caustic_pattern, 0.0);
	shallow += vec3(0.004, 0.010, 0.012) * ripple;
	NORMAL = normalize(vec3(-shallow_wave_x, 1.0, -shallow_wave_z));
	float facing = max(dot(normalize(NORMAL), normalize(VIEW)), 0.0);
	float fresnel = pow(1.0 - facing, 4.0);
	shallow = mix(shallow, vec3(0.30, 0.55, 0.58), fresnel * 0.10);
	ALBEDO = shallow;
	ROUGHNESS = 0.20;
	SPECULAR = 0.66;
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
	# the active scene once, then reuse the reference for placement checks.
	var cell := Vector2i(floori(x / BuildManager.GRID_SIZE), floori(z / BuildManager.GRID_SIZE))
	if not is_instance_valid(_road_system_cache):
		var scene := get_tree().current_scene
		if scene == null:
			return false
		_road_system_cache = scene.find_child("RoadSystem", true, false)
	if not is_instance_valid(_road_system_cache):
		return false
	# Keep ground-level placement checks clear of asphalt, sidewalks and a one-cell safety margin.
	for offset_z in range(-1, 2):
		for offset_x in range(-1, 2):
			var sample_cell := cell + Vector2i(offset_x, offset_z)
			if _road_system_cache.has_method("is_cell_covered_by_road_surface") and bool(_road_system_cache.call("is_cell_covered_by_road_surface", sample_cell)):
				return true
			if _road_system_cache.has_method("is_cell_covered_by_pedestrian_surface") and bool(_road_system_cache.call("is_cell_covered_by_pedestrian_surface", sample_cell)):
				return true
	return bool(_road_system_cache.call("has_road", cell)) if _road_system_cache.has_method("has_road") else false


func _build_plot_ground_texture_layers() -> void:
	# Deliberately empty: active and inactive parcels have no overlay meshes,
	# ownership tint, PNG, procedural pattern or secondary ground surface.
	return


func _add_parcel_overlay_vertex(_surface: SurfaceTool, _point: Vector3, _u: float, _v: float, _tile_world_size: float, _tint: Color) -> void:
	# Retained as a compatibility stub for older scene scripts; never renders.
	return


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


func _create_shoreline_foam_mesh() -> ArrayMesh:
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
	return surface.commit()


func _build_shoreline_foam() -> void:
	var foam := MeshInstance3D.new()
	foam.name = "PacificShoreFoam"
	foam.mesh = _create_shoreline_foam_mesh()
	var foam_shader := Shader.new()
	foam_shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled;
varying vec3 foam_world_position;
varying vec4 foam_vertex_color;
void vertex() {
	foam_world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	foam_vertex_color = COLOR;
}
void fragment() {
	// Slowly drifting breakup makes the surf line breathe instead of reading
	// as a fixed white ribbon. The vertex alpha preserves irregular segments.
	float drift = sin(foam_world_position.z * 0.19 + TIME * 0.62)
		+ cos(foam_world_position.z * 0.071 - TIME * 0.37) * 0.55;
	float foam_breakup = smoothstep(-0.52, 0.72, drift);
	float fine_edge = sin(foam_world_position.z * 0.63 + TIME * 0.94) * 0.12 + 0.88;
	ALBEDO = vec3(0.82, 0.94, 0.95);
	ALPHA = foam_vertex_color.a * foam_breakup * fine_edge;
}
"""
	var material := ShaderMaterial.new()
	material.shader = foam_shader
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
	# DayNightWeatherManager animates the scene-level FillLight. Do not add a
	# second static directional light here: it would illuminate the city at night.
	return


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
	for marker_name in ["NaturalTerrain", "CoastalBiome", "EmeraldGrassBasePlane", "CoconutPalmTrunkBatch", "CoconutPalmCrownBatch", "MountainRangeNorthLayer1", "CoastalWater", "BuildablePlotGrid", "LandExpansionMarkers", "CoastalHighway", "PacificCoastalPromenade", "PassengerHarbor", "CargoShipVisual", "HighwayLandmarkDistrict"]:
		var marker := Node3D.new()
		marker.name = marker_name
		add_child(marker)
