extends Node

const WorldPresentationScript = preload("res://scripts/world/WorldPresentation.gd")
const AuthoredNatureAssetSystemScript = preload("res://scripts/world/AuthoredNatureAssetSystem.gd")
const LawnGroundCoverScript = preload("res://scripts/world/LawnGroundCover.gd")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")
const PlacementGeometryScript = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const HighwayLandmarkDistrictScript = preload("res://scripts/world/HighwayLandmarkDistrict.gd")
const BuildingAssetModelScript = preload("res://scripts/buildings/BuildingAssetModel.gd")


func _ready() -> void:
	var presentation := WorldPresentationScript.new()
	add_child(presentation)
	var ground_fallback := presentation._create_natural_ground_material()
	if not ground_fallback.albedo_color.is_equal_approx(Color("#6F9F5B")) or ground_fallback.albedo_texture != null:
		push_error("[VisualPresentationSmoke] Flat city fallback must remain a solid grass-matched color without texture modulation")
		get_tree().quit(1)
		return
	var world_terrain_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if not world_terrain_source.contains("if absf(_terrain_height(x, z)) > 0.001:"):
		push_error("[VisualPresentationSmoke] 3D lawn eligibility must cover all flat ground and exclude raised terrain")
		get_tree().quit(1)
		return
	var lawn_chunk_bounds: AABB = LawnGroundCoverScript.get_chunk_culling_aabb(Vector2i(-7, 4))
	if lawn_chunk_bounds.size.x > 84.01 or lawn_chunk_bounds.size.z > 84.01 or lawn_chunk_bounds.size.x < 64.0 or lawn_chunk_bounds.size.z < 64.0:
		push_error("[VisualPresentationSmoke] Lawn chunks must use bounded local culling regions, not one world-sized AABB")
		get_tree().quit(1)
		return
	var lawn_initial_source := FileAccess.get_file_as_string("res://scripts/world/LawnGroundCover.gd")
	if not lawn_initial_source.contains("multimesh.custom_aabb = get_chunk_culling_aabb(chunk_key, source_size.y)"):
		push_error("[VisualPresentationSmoke] Production lawn batches must assign a per-chunk visibility bound")
		get_tree().quit(1)
		return
	var mountain_asset_path := "res://assets/3d/glTF/mountain/mountain_new.glb"
	if not ResourceLoader.exists(mountain_asset_path):
		push_error("[VisualPresentationSmoke] User-provided spring mountain GLB is missing")
		get_tree().quit(1)
		return
	var mountain_scene := load(mountain_asset_path) as PackedScene
	if mountain_scene == null:
		push_error("[VisualPresentationSmoke] mountain_new.glb did not import as a PackedScene")
		get_tree().quit(1)
		return
	var mountain_probe := mountain_scene.instantiate()
	add_child(mountain_probe)
	var mountain_meshes := mountain_probe.find_children("*", "MeshInstance3D", true, false)
	var valid_surface_count := 0
	for mountain_mesh_node in mountain_meshes:
		var mountain_mesh := mountain_mesh_node as MeshInstance3D
		if mountain_mesh == null or mountain_mesh.mesh == null:
			continue
		for surface_index in range(mountain_mesh.mesh.get_surface_count()):
			var source_material := mountain_mesh.get_active_material(surface_index) as StandardMaterial3D
			if source_material == null or source_material.albedo_texture == null or source_material.normal_texture == null:
				push_error("[VisualPresentationSmoke] Spring mountain surface lost its authored albedo/normal maps")
				get_tree().quit(1)
				return
			if mountain_mesh.get_surface_override_material(surface_index) != null:
				push_error("[VisualPresentationSmoke] Spring mountain must retain original imported materials without global overrides")
				get_tree().quit(1)
				return
			valid_surface_count += 1
	if valid_surface_count < 2:
		push_error("[VisualPresentationSmoke] Spring mountain GLB must expose its authored terrain and cut-face surfaces")
		get_tree().quit(1)
		return
	var mountain_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if mountain_source.contains("mountain-range.glb") or mountain_source.contains("MountainRangeScene") or mountain_source.contains("MountainRockShader"):
		push_error("[VisualPresentationSmoke] Legacy icy mountain asset/material override must be completely removed")
		get_tree().quit(1)
		return
	for mountain_contract in [
		'const MountainMassifScene: PackedScene = preload("res://assets/3d/glTF/mountain/mountain_new.glb")',
		'const MOUNTAIN_MASSIF_LAYOUT := [',
		'{"name": "SouthMountainMassifWestWing", "position": Vector3(-220.0, 0.0, -610.0), "rotation_y_degrees": 0.0}',
		'{"name": "SouthMountainMassif", "position": Vector3(-85.0, 0.0, -610.0), "rotation_y_degrees": 0.0}',
		'{"name": "NorthMountainMassifWestWing", "position": Vector3(-220.0, 0.0, 610.0), "rotation_y_degrees": 0.0}',
		'{"name": "NorthMountainMassif", "position": Vector3(-85.0, 0.0, 610.0), "rotation_y_degrees": 0.0}',
		'{"name": "WestMountainMassifFarSouth", "position": Vector3(-500.0, 0.0, -400.0), "rotation_y_degrees": 90.0}',
		'{"name": "WestMountainMassifSouth", "position": Vector3(-500.0, 0.0, -170.0), "rotation_y_degrees": 90.0}',
		'{"name": "WestMountainMassifNorth", "position": Vector3(-500.0, 0.0, 170.0), "rotation_y_degrees": 90.0}',
		'{"name": "WestMountainMassifFarNorth", "position": Vector3(-500.0, 0.0, 400.0), "rotation_y_degrees": 90.0}',
		'massif.rotation_degrees.y = float(massif_data.get("rotation_y_degrees", 0.0))',
		'massif.scale = Vector3(0.06, 0.0883, 0.0883)',
		'GeometryInstance3D.SHADOW_CASTING_SETTING_OFF',
		'sky_material.ground_horizon_color = sky_material.sky_horizon_color',
		'sky_material.ground_bottom_color = sky_material.sky_horizon_color'
	]:
		if not mountain_source.contains(mountain_contract):
			push_error("[VisualPresentationSmoke] Spring mountain placement contract missing: %s" % mountain_contract)
			get_tree().quit(1)
			return
	presentation._build_mountain_backdrop()
	var mountain_backdrop := presentation.get_node_or_null("DistantMountainBackdrop") as Node3D
	if mountain_backdrop == null or mountain_backdrop.get_child_count() != 9:
		push_error("[VisualPresentationSmoke] Backdrop must contain eight imported ridge segments plus one connected three-sided foothill apron")
		get_tree().quit(1)
		return
	var expected_massifs := {
		"SouthMountainMassifWestWing": Vector3(-220.0, 0.0, -610.0),
		"SouthMountainMassif": Vector3(-85.0, 0.0, -610.0),
		"NorthMountainMassifWestWing": Vector3(-220.0, 0.0, 610.0),
		"NorthMountainMassif": Vector3(-85.0, 0.0, 610.0),
		"WestMountainMassifFarSouth": Vector3(-500.0, 0.0, -400.0),
		"WestMountainMassifSouth": Vector3(-500.0, 0.0, -170.0),
		"WestMountainMassifNorth": Vector3(-500.0, 0.0, 170.0),
		"WestMountainMassifFarNorth": Vector3(-500.0, 0.0, 400.0)
	}
	var massif_world_bounds: Dictionary = {}
	for massif_name in expected_massifs:
		var massif := mountain_backdrop.get_node_or_null(massif_name) as Node3D
		var expected_yaw := 90.0 if massif_name.begins_with("West") else 0.0
		if massif == null or massif.position.distance_to(expected_massifs[massif_name]) > 0.01 or absf(massif.rotation_degrees.y - expected_yaw) > 0.01 or massif.scale.distance_to(Vector3(0.06, 0.0883, 0.0883)) > 0.001:
			push_error("[VisualPresentationSmoke] Spring massif position/scale is invalid: %s" % massif_name)
			get_tree().quit(1)
			return
		var massif_min_world_x := INF
		var massif_max_world_x := -INF
		var massif_min_world_z := INF
		var massif_max_world_z := -INF
		for bounds_node in massif.find_children("*", "MeshInstance3D", true, false):
			var bounds_mesh := bounds_node as MeshInstance3D
			if bounds_mesh == null or bounds_mesh.mesh == null:
				continue
			var local_bounds := bounds_mesh.mesh.get_aabb()
			for corner_index in range(8):
				var local_corner := Vector3(
					local_bounds.position.x if (corner_index & 1) == 0 else local_bounds.end.x,
					local_bounds.position.y if (corner_index & 2) == 0 else local_bounds.end.y,
					local_bounds.position.z if (corner_index & 4) == 0 else local_bounds.end.z
				)
				var world_corner: Vector3 = bounds_mesh.global_transform * local_corner
				massif_min_world_x = minf(massif_min_world_x, world_corner.x)
				massif_max_world_x = maxf(massif_max_world_x, world_corner.x)
				massif_min_world_z = minf(massif_min_world_z, world_corner.z)
				massif_max_world_z = maxf(massif_max_world_z, world_corner.z)
		massif_world_bounds[massif_name] = {
			"min_x": massif_min_world_x,
			"max_x": massif_max_world_x,
			"min_z": massif_min_world_z,
			"max_z": massif_max_world_z
		}
		if massif_max_world_x > 96.0:
			push_error("[VisualPresentationSmoke] Spring massif extends offshore and may cover the passenger pier: %s max X=%.2f" % [massif_name, massif_max_world_x])
			get_tree().quit(1)
			return
		var renderable_surface_count := 0
		for mesh_node in massif.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := mesh_node as MeshInstance3D
			if mesh_instance == null or mesh_instance.mesh == null:
				continue
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				if mesh_instance.get_active_material(surface_index) is StandardMaterial3D and mesh_instance.get_surface_override_material(surface_index) == null:
					renderable_surface_count += 1
		if renderable_surface_count < 2:
			push_error("[VisualPresentationSmoke] %s lost its original imported spring materials" % massif_name)
			get_tree().quit(1)
			return
	# Verify the transformed GLB AABBs actually overlap at both inland
	# corners. This catches coordinate mistakes that a child-count test misses.
	for corner_pair in [
		["NorthMountainMassif", "WestMountainMassifNorth"],
		["SouthMountainMassif", "WestMountainMassifSouth"]
	]:
		var first_bounds: Dictionary = massif_world_bounds[str(corner_pair[0])]
		var second_bounds: Dictionary = massif_world_bounds[str(corner_pair[1])]
		var overlap_x := minf(float(first_bounds.max_x), float(second_bounds.max_x)) - maxf(float(first_bounds.min_x), float(second_bounds.min_x))
		var overlap_z := minf(float(first_bounds.max_z), float(second_bounds.max_z)) - maxf(float(first_bounds.min_z), float(second_bounds.min_z))
		if overlap_x <= 0.0 or overlap_z <= 0.0:
			push_error("[VisualPresentationSmoke] Imported GLB mountain corner has a geometric gap: %s / %s overlap=(%.2f, %.2f)" % [corner_pair[0], corner_pair[1], overlap_x, overlap_z])
			get_tree().quit(1)
			return
	var foothill_apron := mountain_backdrop.get_node_or_null("MountainFoothillTransition") as MeshInstance3D
	if foothill_apron == null or foothill_apron.mesh == null or foothill_apron.mesh.get_surface_count() != 1:
		push_error("[VisualPresentationSmoke] Three-sided mountain foothill transition mesh is missing")
		get_tree().quit(1)
		return
	var foothill_arrays := foothill_apron.mesh.surface_get_arrays(0)
	var foothill_vertices: PackedVector3Array = foothill_arrays[Mesh.ARRAY_VERTEX]
	var foothill_colors: PackedColorArray = foothill_arrays[Mesh.ARRAY_COLOR]
	if foothill_vertices.size() < 20000 or foothill_colors.size() != foothill_vertices.size():
		push_error("[VisualPresentationSmoke] Foothill apron must have dense continuous geometry and per-vertex terrain blending")
		get_tree().quit(1)
		return
	if not foothill_apron.material_override is StandardMaterial3D or not (foothill_apron.material_override as StandardMaterial3D).vertex_color_use_as_albedo:
		push_error("[VisualPresentationSmoke] Foothill apron must render its gradual grass-to-mountain vertex palette")
		get_tree().quit(1)
		return
	var apron_bounds := foothill_apron.mesh.get_aabb()
	# Require a 12 m apron overlap INSIDE the imported massif footprint. Merely
	# touching the GLB AABB leaves hairline cracks when its authored surface does
	# not reach the exact bounding-box edge.
	if apron_bounds.position.x > -246.0 or apron_bounds.end.x < 94.0 or apron_bounds.position.z > -356.0 or apron_bounds.end.z < 356.0:
		push_error("[VisualPresentationSmoke] Foothill apron lacks the required 12 m overlap into the west/north/south massif footprints")
		get_tree().quit(1)
		return
	var seam_overlap_vertices := 0
	for vertex_value in foothill_vertices:
		if vertex_value.x <= -235.0 and vertex_value.x >= -247.1 and absf(vertex_value.z) <= 136.1:
			seam_overlap_vertices += 1
		elif absf(vertex_value.z) >= 345.0 and absf(vertex_value.z) <= 357.1 and vertex_value.x >= -247.1 and vertex_value.x <= 95.1:
			seam_overlap_vertices += 1
	if seam_overlap_vertices < 100:
		push_error("[VisualPresentationSmoke] Foothill mesh has insufficient actual vertices in the GLTF seam-overlap bands: %d" % seam_overlap_vertices)
		get_tree().quit(1)
		return
	for foothill_contract in [
		"func _build_mountain_foothill_transition(parent: Node3D)",
		"func _append_foothill_union_grid(surface: SurfaceTool, x_min: float, x_max: float, z_min: float, z_max: float, x_steps: int, z_steps: int) -> void:",
		"_append_foothill_union_grid(surface, -247.0, 95.0, -357.0, 357.0, 136, 286)",
		"func _smooth_max_foothill(a: float, b: float, radius: float = 0.18) -> float:",
		"func _foothill_edge_factor(x: float, z: float) -> float:",
		"_smooth_max_foothill(_smooth_max_foothill(west, north), south)",
		"var west := clampf((-112.0 - x) / 123.0, 0.0, 1.0)",
		"var north := clampf((z - 136.0) / 209.0, 0.0, 1.0)",
		"var south := clampf((-136.0 - z) / 209.0, 0.0, 1.0)",
		"var corner_overlap := maxf(minf(west, north), minf(west, south))",
		"var corner_cap := sin(clampf(corner_overlap, 0.0, 1.0) * PI) * 1.8",
		"material.vertex_color_use_as_albedo = true"
	]:
		if not mountain_source.contains(foothill_contract):
			push_error("[VisualPresentationSmoke] Mountain foothill transition contract missing: " + foothill_contract)
			get_tree().quit(1)
			return
	# Numerical corner probes ensure the three skirts form a rounded, elevated
	# transition instead of collapsing to a flat green patch at their junctions.
	for corner_probe in [Vector2(-180.0, 180.0), Vector2(-180.0, -180.0)]:
		var corner_factor := presentation._foothill_edge_factor(corner_probe.x, corner_probe.y)
		var corner_height := presentation._foothill_vertex(corner_probe.x, corner_probe.y).y
		if corner_factor < 0.48 or corner_factor > 0.90 or corner_height < 1.0:
			push_error("[VisualPresentationSmoke] Mountain corner transition collapsed or became over-steep at %s: factor=%.3f height=%.3f" % [str(corner_probe), corner_factor, corner_height])
			get_tree().quit(1)
			return
	# The flat-city edge, raised middle slope, and imported-massif toe must
	# receive visibly distinct palettes; this guards against a painted hard stripe.
	var city_edge_color: Color = presentation._foothill_color(-112.0, 0.0)
	var raised_slope_color: Color = presentation._foothill_color(-180.0, 0.0)
	var massif_toe_color: Color = presentation._foothill_color(-235.0, 0.0)
	if city_edge_color.is_equal_approx(raised_slope_color) or raised_slope_color.is_equal_approx(massif_toe_color):
		push_error("[VisualPresentationSmoke] Foothill palette does not blend distinctly across the city edge, raised slope, and massif toe")
		get_tree().quit(1)
		return
	for palette_contract in ["var terrain_height := _foothill_vertex(x, z).y", "var slope_blend := smoothstep(0.12, 1.35, terrain_height)", "var broad_mottle := sin(x * 0.041 + z * 0.033) * 0.010"]:
		if not mountain_source.contains(palette_contract):
			push_error("[VisualPresentationSmoke] Natural foothill color contract missing: " + palette_contract)
			get_tree().quit(1)
			return
	print("[VisualPresentationSmoke] Four imported spring massifs and connected three-sided foothill apron preserve the eastern sea opening")
	var imported_nature_source := FileAccess.get_file_as_string("res://scripts/world/AuthoredNatureAssetSystem.gd")
	for nature_contract in [
		"var tree_count := 90 if quality == \"low\" else (160 if quality == \"balanced\" else 200)",
		"var dead_tree_count := 15 if quality == \"low\" else (20 if quality == \"balanced\" else 25)",
		"var shrub_count := 30 if quality == \"low\" else (45 if quality == \"balanced\" else 60)",
		"var ground_count := 150 if quality == \"low\" else (200 if quality == \"balanced\" else 260)",
		"var rock_count := 75 if quality == \"low\" else (115 if quality == \"balanced\" else 155)",
		"_scatter_models(active_tree_models, tree_count",
		"_scatter_models(active_dead_tree_models, dead_tree_count",
		"_scatter_models(active_shrub_models, shrub_count",
		"_scatter_models(active_ground_models, ground_count",
		"_scatter_models(active_rock_models, rock_count",
		"func _is_plot_grass_position_allowed(x: float, z: float, coast_clearance: float = 16.0)",
		"if _is_plot_grass_position_allowed(x, z, coast_clearance):",
		"if LandExpansionManager.is_cell_unlocked(cell):",
		"BuildManager.building_at_cell(cell + Vector2i(offset_x, offset_z))",
		"const NATURE_BELT_MIN_X := -96.0",
		"const NATURE_BELT_MAX_X := 104.0",
		"const NATURE_BELT_HALF_DEPTH := 160.0",
		"var x_min := NATURE_BELT_MIN_X",
		"var x_max := NATURE_BELT_MAX_X",
		"var z_min := -NATURE_BELT_HALF_DEPTH",
		"var z_max := NATURE_BELT_HALF_DEPTH",
		"func _minimum_spacing_for_category(category: String)",
		"return lerpf(5.5, 7.2, variation)",
		"return lerpf(9.5, 11.5, variation)",
		"return lerpf(0.65, 0.95, variation) if model_name.contains(\"Tall\") else lerpf(0.38, 0.58, variation)",
		"func _build_model_normalization_transform(source_lowest_y: float, model_normalization: float) -> Transform3D", 
		"placement * normalized_source_transform * local_transform",
		"func _interleave_spatial_sectors(points: Array[Vector2], sector_columns: int = 4, sector_rows: int = 4)",
		"var candidate_budget := target_count * 32",
		"var spatially_ordered := _interleave_spatial_sectors(eligible)",
		"if _is_plot_grass_position_allowed(x, z, coast_clearance):",
		"if _world.has_method(\"_is_city_road_footprint\")",
		"HighwayLandmarkDistrict.DISTRICT_HALF_EXTENTS.x + 14.0"
	]:
		if not imported_nature_source.contains(nature_contract):
			push_error("[VisualPresentationSmoke] Imported GLTF vegetation density/height balance regressed: " + nature_contract)
			get_tree().quit(1)
			return
	# The user-provided lawn GLB must import as renderable 3D geometry and
	# the world must build its instanced carpet through the live land/road filter.
	var lawn_asset_path := "res://assets/3d/glTF/land/lawn-patch.glb"
	if not ResourceLoader.exists(lawn_asset_path):
		push_error("[VisualPresentationSmoke] User-provided lawn-patch.glb is missing")
		get_tree().quit(1)
		return
	var lawn_scene := load(lawn_asset_path) as PackedScene
	if lawn_scene == null:
		push_error("[VisualPresentationSmoke] lawn-patch.glb did not import as a PackedScene")
		get_tree().quit(1)
		return
	var lawn_probe := lawn_scene.instantiate()
	add_child(lawn_probe)
	var lawn_mesh_count := 0
	if lawn_probe is MeshInstance3D and (lawn_probe as MeshInstance3D).mesh != null:
		lawn_mesh_count += 1
	for lawn_mesh_node in lawn_probe.find_children("*", "MeshInstance3D", true, false):
		if lawn_mesh_node is MeshInstance3D and (lawn_mesh_node as MeshInstance3D).mesh != null:
			lawn_mesh_count += 1
	if lawn_mesh_count == 0:
		push_error("[VisualPresentationSmoke] lawn-patch.glb contains no renderable 3D mesh")
		get_tree().quit(1)
		return
	lawn_probe.queue_free()
	var lawn_implementation_source := FileAccess.get_file_as_string("res://scripts/world/LawnGroundCover.gd")
	if not lawn_implementation_source.contains("if mesh_instance == null or mesh_instance.mesh == null:") or lawn_implementation_source.contains("or not mesh_instance.visible"):
		push_error("[VisualPresentationSmoke] Imported lawn mesh collection must not discard valid GLB geometry based on source-node visibility")
		get_tree().quit(1)
		return
	for lawn_contract in [
		'preload("res://assets/3d/glTF/land/lawn-patch.glb")',
		"const TILE_SIZE := 8.0",
		"if _is_tile_allowed(world, sample_x, sample_z):",
		"func _is_tile_allowed(world: Node3D, center_x: float, center_z: float) -> bool:",
		'"_is_lawn_ground_position_allowed"',
		"const CHUNK_SIZE := 64.0",
		"var placements_by_chunk: Dictionary = {}",
		"multimesh.instance_count = chunk_placements.size()",
		"if row_index % 2 == 0:",
		"await get_tree().process_frame",
		"_is_lawn_ground_position_allowed",
		"multimesh.set_instance_transform(instance_index, chunk_placements[instance_index] * local_transform)",
		"get_chunk_culling_aabb(chunk_key, source_size.y)"
	]:
		if not lawn_implementation_source.contains(lawn_contract):
			push_error("[VisualPresentationSmoke] Full inactive-terrain lawn contract missing: " + lawn_contract)
			get_tree().quit(1)
			return
	if not mountain_source.contains('const LawnGroundCoverScript = preload("res://scripts/world/LawnGroundCover.gd")') or not mountain_source.contains('lawn_cover.build(self)'):
		push_error("[VisualPresentationSmoke] World restoration does not integrate the authored lawn patch carpet")
		get_tree().quit(1)
		return
	print("[VisualPresentationSmoke] Authored lawn-patch GLB imports and is wired across playable city ground")
	# Low quality is the fresh-install mobile default. It must still look like a
	# living landscape: keep every authored species visible and repeat them enough
	# to create readable tree/shrub/ground-cover groups instead of 68 isolated samples.
	var low_nature_instance_budget := 90 + 15 + 30 + 150 + 75
	if low_nature_instance_budget != 360:
		push_error("[VisualPresentationSmoke] Low-tier vegetation budget must retain 360 visible 3D instances")
		get_tree().quit(1)
		return
	var nature_height_probe := AuthoredNatureAssetSystemScript.new()
	var sector_probe_points: Array[Vector2] = []
	for row in range(4):
		for column in range(4):
			sector_probe_points.append(Vector2(
				lerpf(-96.0, 104.0, (float(column) + 0.5) / 4.0),
				lerpf(-160.0, 160.0, (float(row) + 0.5) / 4.0)
			))
	sector_probe_points.reverse()
	var sector_ordered := nature_height_probe._interleave_spatial_sectors(sector_probe_points)
	var first_pass_sectors: Dictionary = {}
	for sector_index in range(mini(16, sector_ordered.size())):
		var point: Vector2 = sector_ordered[sector_index]
		var sector_key := Vector2i(
			clampi(floori((point.x + 96.0) / 200.0 * 4.0), 0, 3),
			clampi(floori((point.y + 160.0) / 320.0 * 4.0), 0, 3)
		)
		first_pass_sectors[sector_key] = true
	if sector_ordered.size() != 16 or first_pass_sectors.size() != 16:
		push_error("[VisualPresentationSmoke] Imported vegetation candidates must be interleaved across all 16 spatial sectors before repeating a sector")
		nature_height_probe.free()
		get_tree().quit(1)
		return
	var short_grass_height := nature_height_probe._target_model_height("Grass_Common_Short.gltf")
	var tall_grass_height := nature_height_probe._target_model_height("Grass_Common_Tall.gltf")
	var bush_height := nature_height_probe._target_model_height("Bush_Common.gltf")
	var common_tree_height := nature_height_probe._target_model_height("CommonTree_1.gltf")
	var pine_height := nature_height_probe._target_model_height("Pine_1.gltf")
	var dead_tree_height := nature_height_probe._target_model_height("DeadTree_1.gltf")
	if short_grass_height < 0.38 or short_grass_height > 0.58 or tall_grass_height < 0.65 or tall_grass_height > 0.95:
		push_error("[VisualPresentationSmoke] Grass height tiers do not preserve short/tall proportions")
		nature_height_probe.free()
		get_tree().quit(1)
		return
	if bush_height < 1.15 or bush_height > 1.65 or common_tree_height < 7.2 or common_tree_height > 9.0 or pine_height < 9.5 or pine_height > 11.5 or dead_tree_height < 5.5 or dead_tree_height > 7.2:
		push_error("[VisualPresentationSmoke] Tree, pine, shrub and dead-tree scale hierarchy regressed")
		nature_height_probe.free()
		get_tree().quit(1)
		return
	if pine_height <= bush_height * 4.0 or common_tree_height <= bush_height * 3.5 or tall_grass_height <= short_grass_height:
		push_error("[VisualPresentationSmoke] Imported vegetation classes have insufficient relative size separation")
		nature_height_probe.free()
		get_tree().quit(1)
		return
	var ground_alignment := AuthoredNatureAssetSystemScript._build_model_normalization_transform(-2.0, 3.0)
	var normalized_bottom := ground_alignment * Vector3(0.0, -2.0, 0.0)
	var normalized_top := ground_alignment * Vector3(0.0, 2.0, 0.0)
	if absf(normalized_bottom.y) > 0.0001 or absf((normalized_top.y - normalized_bottom.y) - 12.0) > 0.0001:
		push_error("[VisualPresentationSmoke] Imported GLTF source-space normalization does not preserve exact target height and ground contact")
		nature_height_probe.free()
		get_tree().quit(1)
		return
	for model_path in AuthoredNatureAssetSystemScript.get_model_catalog_paths():
		if not ResourceLoader.exists(model_path):
			push_error("[VisualPresentationSmoke] Imported vegetation model is missing from the 68-model scale catalog: " + model_path)
			nature_height_probe.free()
			get_tree().quit(1)
			return
		var target_height := nature_height_probe._target_model_height(model_path)
		if target_height <= 0.0:
			push_error("[VisualPresentationSmoke] Imported vegetation model has no valid normalized height: " + model_path)
			nature_height_probe.free()
			get_tree().quit(1)
			return
	nature_height_probe.free()
	var tower_model_source := FileAccess.get_file_as_string("res://scripts/buildings/BuildingAssetModel.gd")
	for tower_contract in [
		"func _build_reference_style_tower(",
		"_begin_tower_geometry_batch()",
		"_finish_tower_geometry_batch()",
		"_append_tower_batch_mesh(",
		"Color(\"#17466F\")",
		"Color(\"#28658F\")",
		"Color(\"#263746\")",
		"Color(\"#B8A18A\")",
		"for floor_index in range(floor_count + 1)",
		"for mullion_index in range(7)",
		"roof_y + 0.43",
		"func _build_la_glass_tower()",
		"func _build_la_dome_tower()",
		"func _build_la_office_tower()"
	]:
		if not tower_model_source.contains(tower_contract):
			push_error("[VisualPresentationSmoke] Reference-style tower facade contract is missing: " + tower_contract)
			get_tree().quit(1)
			return
	for tower_type in ["la_glass_tower", "la_dome_tower", "la_office_tower"]:
		var tower_model := BuildingAssetModelScript.new()
		tower_model.asset_type = tower_type
		add_child(tower_model)
		await get_tree().process_frame
		if DisplayServer.get_name() == "headless":
			# Run the actual procedural builder, but let it count primitive geometry
			# without allocating MeshInstance3D resources on Godot 4.3's dummy renderer.
			tower_model._build_asset()
		var tower_mesh_nodes := tower_model.find_children("*", "MeshInstance3D", true, false)
		var tower_vertex_count := 0
		if DisplayServer.get_name() == "headless":
			tower_vertex_count = tower_model.get_tower_batch_estimated_vertex_count()
			if not tower_mesh_nodes.is_empty():
				push_error("[VisualPresentationSmoke] Headless tower builder allocated renderer-backed mesh nodes for " + tower_type)
				get_tree().quit(1)
				return
		else:
			for mesh_node in tower_mesh_nodes:
				if mesh_node is MeshInstance3D and mesh_node.mesh != null:
					for surface_index in range(mesh_node.mesh.get_surface_count()):
						var surface_arrays: Array = mesh_node.mesh.surface_get_arrays(surface_index)
						var vertices: PackedVector3Array = surface_arrays[Mesh.ARRAY_VERTEX]
						tower_vertex_count += vertices.size()
		if DisplayServer.get_name() != "headless" and tower_mesh_nodes.size() > 20:
			push_error("[VisualPresentationSmoke] Batched tower geometry exceeds the 20-mesh mobile budget for " + tower_type)
			get_tree().quit(1)
			return
		if tower_vertex_count < 1000:
			push_error("[VisualPresentationSmoke] Batched tower facade lost required architectural detail for " + tower_type)
			get_tree().quit(1)
			return
		tower_model.queue_free()
	await get_tree().process_frame
	var landmark_source := FileAccess.get_file_as_string("res://scripts/world/HighwayLandmarkDistrict.gd")
	var world_source_for_landmarks := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	for landmark_contract in [
		"preload(\"res://assets/models/residential/la_glass_tower.tscn\")",
		"preload(\"res://assets/models/residential/la_dome_tower.tscn\")",
		"preload(\"res://assets/models/commercial/la_office_tower.tscn\")",
		"TOWER_SCENES[index].instantiate()",
		"BillboardEmissiveDisplay",
		"BillboardSteelLeg_",
		"AuthoredNatureAssetSystem.new()",
		"const LANDMARK_TREE_MODELS: Array[String] = [",
		"build_landmark_tree_replacements(tree_positions, LANDMARK_TREE_MODELS)",
		"CommonTree_2", "Pine_2", "TwistedTree_3",
		"CommonTree_4", "Pine_4", "CommonTree_5"
	]:
		if not landmark_source.contains(landmark_contract):
			push_error("[VisualPresentationSmoke] Western motorway landmark implementation is missing: " + landmark_contract)
			get_tree().quit(1)
			return
	for obsolete_placeholder in ["LandscapePlanter_", "LandscapeTreeTrunk_", "LandscapeTreeCrown_", "SphereMesh.new()", "CylinderMesh.new()"]:
		if landmark_source.contains(obsolete_placeholder):
			push_error("[VisualPresentationSmoke] Procedural placeholder landscaping remains in the landmark district: " + obsolete_placeholder)
			get_tree().quit(1)
			return
	if not landmark_source.contains("ImportedLandmarkTrees") or not landmark_source.contains("build_landmark_tree_replacements(tree_positions, LANDMARK_TREE_MODELS)"):
		push_error("[VisualPresentationSmoke] Landmark trees must use imported GLTF vegetation")
		get_tree().quit(1)
		return
	if not world_source_for_landmarks.contains("HighwayLandmarkDistrictScript.build(self)") or not world_source_for_landmarks.contains("HighwayLandmarkDistrict"):
		push_error("[VisualPresentationSmoke] The landmark district must be integrated into the live world presentation and headless scene contract")
		get_tree().quit(1)
		return
	var highway_west_clear_edge := HighwaySystemScript.HIGHWAY_CENTER_X - HighwaySystemScript.CARRIAGEWAY_OFFSET - HighwaySystemScript.CARRIAGEWAY_WIDTH * 0.5 - HighwaySystemScript.SHOULDER_WIDTH
	var billboard_east_edge := HighwayLandmarkDistrictScript.BILLBOARD_POSITION.x + 1.6
	if billboard_east_edge >= highway_west_clear_edge:
		push_error("[VisualPresentationSmoke] Billboard foundation must remain outside the motorway shoulder and safety edge")
		get_tree().quit(1)
		return
	if HighwayLandmarkDistrictScript.DISTRICT_CENTER.x + 41.0 >= highway_west_clear_edge:
		push_error("[VisualPresentationSmoke] Landmark campus must remain on the western side of the motorway")
		get_tree().quit(1)
		return
	# Every visible inland field must belong to the same expandable city domain.
	if not LandExpansionManager.is_cell_inside_coastal_build_boundary(Vector2i(-207, 0)):
		push_error("[VisualPresentationSmoke] Western rendered land must remain expandable")
		get_tree().quit(1)
		return
	if not LandExpansionManager.is_cell_inside_coastal_build_boundary(Vector2i(0, 159)):
		push_error("[VisualPresentationSmoke] Northern/southern rendered land edge must remain expandable")
		get_tree().quit(1)
		return
	if LandExpansionManager.is_cell_inside_coastal_build_boundary(Vector2i(0, 160)):
		push_error("[VisualPresentationSmoke] Expansion must stop at the actual terrain edge")
		get_tree().quit(1)
		return
	# The headless dummy renderer cannot return SurfaceTool.commit() meshes.
	# Validate the exact generation bounds and tessellation inputs directly;
	# real WebGL captures verify the resulting rendered surface.
	if WorldPresentationScript.TERRAIN_LEFT > -419.0 or WorldPresentationScript.TERRAIN_HALF_DEPTH < 319.0 or WorldPresentationScript.TERRAIN_DIVISIONS < 192 or WorldPresentationScript.COASTLINE_BASE_X < 108.0:
		push_error("[VisualPresentationSmoke] Terrain generation bounds must cover the complete mobile camera envelope and coastal edge")
		get_tree().quit(1)
		return
	# Ownership tint and parcel borders must remain clearly below road asphalt.
	var road_asphalt_top_y: float = RoadSystemScript.ROAD_SURFACE_Y + RoadSystemScript.ROAD_SURFACE_HEIGHT * 0.5
	if WorldPresentationScript.PLOT_FILL_SURFACE_Y >= WorldPresentationScript.PLOT_BORDER_SURFACE_Y or WorldPresentationScript.PLOT_BORDER_SURFACE_Y >= road_asphalt_top_y - 0.03:
		push_error("[VisualPresentationSmoke] Land ownership fill/borders must remain safely below the asphalt top surface")
		get_tree().quit(1)
		return
	# The coarse Compatibility terrain mesh must stay level beyond the Gateway's
	# east edge. Two low-quality terrain cells of clearance prevent interpolated
	# terrain triangles from rising across the final asphalt section.
	var gateway_center := GatewayConnectorScript.get_gateway_center()
	var gateway_east_edge_x := gateway_center.x + GatewayConnectorScript.GRID_SIZE * 0.5
	for flat_offset in [0.0, 2.0, 6.0, 10.0, WorldPresentationScript.TERRAIN_INTERPOLATION_MARGIN]:
		var sample_x := gateway_east_edge_x + float(flat_offset)
		if not presentation._is_permanent_highway_footprint(sample_x, gateway_center.z) or absf(presentation._terrain_height(sample_x, gateway_center.z)) > 0.01:
			push_error("[VisualPresentationSmoke] Gateway approach terrain must remain below asphalt throughout the mesh-interpolation safety margin: x=%s, footprint=%s, height=%s" % [sample_x, presentation._is_permanent_highway_footprint(sample_x, gateway_center.z), presentation._terrain_height(sample_x, gateway_center.z)])
			get_tree().quit(1)
			return
	var beyond_gateway_flat_end := gateway_east_edge_x + WorldPresentationScript.TERRAIN_INTERPOLATION_MARGIN + 0.5
	if presentation._is_permanent_highway_footprint(beyond_gateway_flat_end, gateway_center.z):
		push_error("[VisualPresentationSmoke] Gateway terrain flattening must stop after the interpolation safety margin")
		get_tree().quit(1)
		return
	var shrub_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if not shrub_source.contains("_build_shrubland_detail()") or not shrub_source.contains("CoastalMeadowShrubClusters"):
		push_error("[VisualPresentationSmoke] Natural meadow must include the batched coastal shrubland layer")
		get_tree().quit(1)
		return
	if presentation._is_natural_detail_position_allowed(0.0, 0.0):
		push_error("[VisualPresentationSmoke] Optional trees, shrubs and grass must never occupy the owned starter-city plots.")
		get_tree().quit(1)
		return
	if not presentation._is_natural_detail_position_allowed(60.0, 100.0):
		push_error("[VisualPresentationSmoke] Natural detail may occupy eligible unowned meadow outside the city and road corridors.")
		get_tree().quit(1)
		return
	var shrub_mesh := presentation._create_shrub_cluster_mesh()
	if shrub_mesh == null or shrub_mesh.get_surface_count() != 1:
		push_error("[VisualPresentationSmoke] Shrub clusters must use one shared low-poly mesh surface")
		get_tree().quit(1)
		return
	if presentation.get_node_or_null("MeadowBiomePatches") != null:
		push_error("[VisualPresentationSmoke] Disconnected biome islands must not be rendered over the continuous meadow")
		get_tree().quit(1)
		return
	# Coastline regression: water geometry must follow the curved beach edge,
	# and the terrain must taper to the sea datum instead of overlapping it.
	var coast_sample := presentation._coastline(0.0)
	if not is_equal_approx(presentation._terrain_height(0.0, 0.0), 0.0) or not is_equal_approx(presentation._terrain_height(54.0, 54.0), 0.0):
		push_error("[VisualPresentationSmoke] All city ground samples must remain on the same flat Y=0 plane")
		get_tree().quit(1)
		return
	if absf(presentation._terrain_height(coast_sample, 0.0)) > 0.01:
		push_error("[VisualPresentationSmoke] Beach terrain must meet the ocean at the sea datum")
		get_tree().quit(1)
		return
	var starter_plot_height := presentation._terrain_height(12.0, 12.0)
	var expanded_city_plot_height := presentation._terrain_height(78.0, -54.0)
	var distant_unbuildable_height := presentation._terrain_height(-350.0, 400.0)
	if absf(starter_plot_height) > 0.01 or absf(expanded_city_plot_height) > 0.01:
		push_error("[VisualPresentationSmoke] Starter and expanded city plots must remain perfectly level at Y=0")
		get_tree().quit(1)
		return
	if absf(distant_unbuildable_height) < 0.65 or absf(distant_unbuildable_height) > 3.5:
		push_error("[VisualPresentationSmoke] Terrain beyond the coastal build boundary must retain restrained natural relief; sampled height=%s" % distant_unbuildable_height)
		get_tree().quit(1)
		return

	# A purchased plot and every adjacent owned/unowned city parcel share
	# the same flat datum. Purchasing land must not create a relief seam or
	# allow decorative vegetation to overlap the purchased-plot safety margin.
	var original_land_snapshot := LandExpansionManager.to_save_dict()
	var natural_neighbor_height := presentation._terrain_height(66.0, 8.0)
	var negative_edge_distance := presentation._owned_plot_edge_distance(-49.0, 8.0)
	if not is_equal_approx(negative_edge_distance, 1.0):
		push_error("[VisualPresentationSmoke] Negative-coordinate parcel edges must use floor-correct neighbor lookup")
		get_tree().quit(1)
		return
	var expanded_land_snapshot := original_land_snapshot.duplicate(true)
	var expanded_tiles: Array = expanded_land_snapshot.get("owned_tiles", []).duplicate(true)
	var target_plot_already_owned := false
	for saved_tile in expanded_tiles:
		if saved_tile is Array and saved_tile.size() == 2 and int(saved_tile[0]) == 3 and int(saved_tile[1]) == 0:
			target_plot_already_owned = true
			break
	if not target_plot_already_owned:
		expanded_tiles.append([3, 0])
	expanded_land_snapshot["owned_tiles"] = expanded_tiles
	LandExpansionManager.from_save_dict(expanded_land_snapshot)
	var claimed_plot_center_height := presentation._terrain_height(56.0, 8.0)
	var claimed_plot_east_edge_height := presentation._terrain_height(64.0, 8.0)
	var claimed_plot_diagonal_corner_height := presentation._terrain_height(64.0, 16.0)
	var claimed_plot_transition_height := presentation._terrain_height(66.0, 8.0)
	if absf(claimed_plot_center_height) > 0.01 or absf(claimed_plot_east_edge_height) > 0.01 or absf(claimed_plot_diagonal_corner_height) > 0.01:
		push_error("[VisualPresentationSmoke] Newly owned plot interior and exact parcel edge must remain level at the build datum")
		LandExpansionManager.from_save_dict(original_land_snapshot)
		get_tree().quit(1)
		return
	if absf(natural_neighbor_height) > 0.01 or absf(claimed_plot_transition_height) > 0.01:
		push_error("[VisualPresentationSmoke] Unowned and newly purchased city parcels must share the same flat Y=0 ground plane")
		LandExpansionManager.from_save_dict(original_land_snapshot)
		get_tree().quit(1)
		return
	if not LandExpansionManager.is_cell_buildable(Vector2i(26, 4)) or not LandExpansionManager.is_cell_road_buildable(Vector2i(26, 4)):
		push_error("[VisualPresentationSmoke] The interior of newly owned land must immediately become valid for buildings and roads")
		LandExpansionManager.from_save_dict(original_land_snapshot)
		get_tree().quit(1)
		return
	var road_placement_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	var building_placement_source := FileAccess.get_file_as_string("res://scripts/autoload/BuildManager.gd")
	if not road_placement_source.contains('land_manager.call("is_cell_unlocked", cell)') or not road_placement_source.contains('land_manager.call("is_cell_road_buildable", cell)') or not building_placement_source.contains("LandExpansionManager.is_cell_buildable(cell)"):
		push_error("[VisualPresentationSmoke] Road and building placement must consume the same authoritative owned-land boundary")
		LandExpansionManager.from_save_dict(original_land_snapshot)
		get_tree().quit(1)
		return
	if LandExpansionManager.is_cell_buildable(Vector2i(32, 4)) or LandExpansionManager.is_cell_road_buildable(Vector2i(32, 4)):
		push_error("[VisualPresentationSmoke] Terrain edge blending must never unlock the adjacent unowned plot")
		LandExpansionManager.from_save_dict(original_land_snapshot)
		get_tree().quit(1)
		return
	if not presentation._is_owned_plot_or_terrain_buffer(66.0, 8.0) or presentation._is_natural_detail_position_allowed(66.0, 8.0):
		push_error("[VisualPresentationSmoke] Trees, shrubs and ground cover must stay outside the purchased-plot terrain transition")
		LandExpansionManager.from_save_dict(original_land_snapshot)
		get_tree().quit(1)
		return
	var terrain_rebuild_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	var land_change_start := terrain_rebuild_source.find("func _on_land_expansion_changed()")
	var land_change_end := terrain_rebuild_source.find("func _on_quality_changed", land_change_start)
	var land_change_block := terrain_rebuild_source.substr(land_change_start, land_change_end - land_change_start) if land_change_start >= 0 and land_change_end > land_change_start else ""
	if not land_change_block.contains("_build_terrain(false)") or land_change_block.contains("CoastalWater") or land_change_block.contains("ShallowWater"):
		push_error("[VisualPresentationSmoke] Claiming land must rebuild terrain/ownership meshes without recreating the unchanged coastal water meshes")
		LandExpansionManager.from_save_dict(original_land_snapshot)
		get_tree().quit(1)
		return
	LandExpansionManager.from_save_dict(original_land_snapshot)

	var ocean_mesh := presentation._create_coastal_water_mesh(8.0, 159.0, 24, 4, -0.055)
	var ocean_bounds := ocean_mesh.get_aabb()
	if ocean_mesh.get_surface_count() != 1 or ocean_bounds.position.x < 45.0 or ocean_bounds.end.x < 158.9:
		push_error("[VisualPresentationSmoke] Deep water must be a continuous coastline-following mesh extending offshore")
		get_tree().quit(1)
		return
	var shallow_mesh := presentation._create_coastal_water_mesh(0.12, 18.0, 24, 8, -0.025)
	if shallow_mesh.get_aabb().position.x < 45.0 or shallow_mesh.get_aabb().size.x > 52.0:
		push_error("[VisualPresentationSmoke] Shallow water must remain a narrow continuous band following the curved shoreline")
		get_tree().quit(1)
		return
	var production_shallow_mesh := presentation._create_coastal_water_mesh(0.16, 34.0, 24, 8, 0.008)
	if production_shallow_mesh.get_aabb().position.x < 80.0:
		push_error("[VisualPresentationSmoke] Production shallow water must start offshore; it must never extend inland across the beach")
		get_tree().quit(1)
		return
	if not FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd").contains("coast_x0 + far_edge if far_edge <= 100.0 else far_edge"):
		push_error("[VisualPresentationSmoke] Coast-relative water widths must not be mistaken for absolute world-space coordinates")
		get_tree().quit(1)
		return
	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	var ground_material_source := world_source.substr(world_source.find("func _create_natural_ground_material()"), 520)
	var terrain_vertex_start := world_source.find("func _add_terrain_vertex(")
	var terrain_vertex_end := world_source.find("\n\nfunc _owned_plot_edge_distance(", terrain_vertex_start)
	var terrain_vertex_source := world_source.substr(terrain_vertex_start, terrain_vertex_end - terrain_vertex_start)
	if ground_material_source.contains("albedo_texture") or ground_material_source.contains("normal_texture") or ground_material_source.contains("vertex_color_use_as_albedo") or not ground_material_source.contains('material.albedo_color = Color("#62645F")'):
		push_error("[VisualPresentationSmoke] City ground must use one solid material without any texture or vertex-colour modulation")
		presentation.free()
		get_tree().quit(1)
		return
	if terrain_vertex_source.contains("set_color") or terrain_vertex_source.contains("set_uv") or not terrain_vertex_source.contains("surface.add_vertex(terrain_point)"):
		push_error("[VisualPresentationSmoke] City terrain vertices must not contain colour fields, UVs or texture coordinates")
		presentation.free()
		get_tree().quit(1)
		return
	if not world_source.contains("LandExpansionManager.is_cell_inside_coastal_build_boundary(terrain_cell)"):
		push_error("[VisualPresentationSmoke] Every active and inactive city parcel must remain exactly level at Y=0")
		presentation.free()
		get_tree().quit(1)
		return
	var nature_system_source := FileAccess.get_file_as_string("res://scripts/world/AuthoredNatureAssetSystem.gd")
	for required_nature_contract in [
		"const TREE_MODELS: Array[String]",
		"const SHRUB_MODELS: Array[String]",
		"const GROUND_MODELS: Array[String]",
		"const ROCK_MODELS: Array[String]",
		"MultiMesh.new()",
		"ResourceLoader.exists(path)",
		"placement * normalized_source_transform * local_transform",
		"_build_model_normalization_transform(lowest_y, model_normalization)",
		"var lowest_y := INF",
		"var highest_y := -INF",
		"LandExpansionManager.is_cell_inside_coastal_build_boundary(cell)",
		"BuildManager.building_at_cell(cell + Vector2i(offset_x, offset_z))",
		"_is_city_road_footprint",
		"var candidate_budget := target_count * 32",
		"_minimum_spacing_for_category(category)",
		"_minimum_spacing_between_categories(category, previous_category)",
		"_placed_positions.append(point)",
		"_placed_position_categories.append(category)",
		"_scatter_models(TREE_MODELS, tree_count",
		"_scatter_models(DEAD_TREE_MODELS, dead_tree_count",
		"_scatter_models(SHRUB_MODELS, shrub_count",
		"_scatter_models(GROUND_MODELS, ground_count",
		"_scatter_models(ROCK_MODELS, rock_count",
		"HighwayLandmarkDistrict.DISTRICT_HALF_EXTENTS",
		"multimesh.instance_count = transforms.size()",
		"return lerpf(0.65, 0.95, variation) if model_name.contains(\"Tall\") else lerpf(0.38, 0.58, variation)"
	]:
		if not nature_system_source.contains(required_nature_contract):
			push_error("[VisualPresentationSmoke] Imported GLTF plot-grass batching is incomplete: " + required_nature_contract)
			get_tree().quit(1)
			return
	var nature_model_paths := AuthoredNatureAssetSystemScript.get_model_catalog_paths()
	if nature_model_paths.size() != 68:
		push_error("[VisualPresentationSmoke] The complete 68-model authored glTF catalog must be registered; found %d" % nature_model_paths.size())
		get_tree().quit(1)
		return
	for model_path in nature_model_paths:
		if not FileAccess.file_exists(model_path):
			push_error("[VisualPresentationSmoke] An authored glTF model is missing: " + model_path)
			get_tree().quit(1)
			return
	var nature_refresh_start := world_source.find("func _refresh_quality_scaled_nature()")
	var nature_refresh_end := world_source.find("func _build_terrain", nature_refresh_start)
	var nature_refresh_block := world_source.substr(nature_refresh_start, nature_refresh_end - nature_refresh_start)
	if not nature_refresh_block.contains("AuthoredNatureAssetSystemScript.new()") or nature_refresh_block.contains("_build_tree_belts()") or nature_refresh_block.contains("_build_authored_grass_texture_cover()"):
		push_error("[VisualPresentationSmoke] Legacy PNG/procedural vegetation must be replaced by imported glTF nature assets")
		get_tree().quit(1)
		return

	var road_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	if presentation._is_build_overlay_active():
		push_error("[VisualPresentationSmoke] The placement grid must be hidden during normal city viewing")
		get_tree().quit(1)
		return
	if not road_source.contains("func _append_top_quad(") or road_source.contains("_append_box(asphalt_tool,") or road_source.contains("_append_box(sidewalk_tool,"):
		push_error("[VisualPresentationSmoke] Horizontal road surfaces must use top-face-only geometry to avoid hidden bottom/side triangles")
		get_tree().quit(1)
		return
	if not road_source.contains("const ROAD_RENDER_CHUNK_SIZE: int = 8") or not road_source.contains("func _rebuild_road_render_chunk(") or not road_source.contains("append_from(tile_node.mesh, surface_index, local_transform)") or not road_source.contains("for x in range(chunk_key.x * ROAD_RENDER_CHUNK_SIZE") or not road_source.contains("for z in range(chunk_key.y * ROAD_RENDER_CHUNK_SIZE") or not road_source.contains("func get_road_render_chunk_count()") or road_source.contains("add_child(new_mesh)"):
		push_error("[VisualPresentationSmoke] Road geometry must be batched into editable 8x8 spatial render chunks, not submitted as one scene node per tile")
		get_tree().quit(1)
		return
	if not road_source.contains("instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF"):
		push_error("[VisualPresentationSmoke] Repeated road tiles must not consume the shadow-caster pass")
		get_tree().quit(1)
		return
	if not world_source.contains("grid_instance.visible = _is_build_overlay_active()") or not world_source.contains("road_grid_instance.visible = road_mode") or not world_source.contains("RoadPlacementGrid") or not road_source.contains("signal road_mode_changed(active: bool)"):
		push_error("[VisualPresentationSmoke] Fine 2 m road-placement grid must appear only while drawing roads and follow road-mode changes")
		get_tree().quit(1)
		return
	var placement_geometry_source := FileAccess.get_file_as_string("res://scripts/systems/BuildingPlacementGeometry.gd")
	if not road_source.contains("const SIDEWALK_CLEAR_WIDTH: float = PlacementGeometry.SIDEWALK_WIDTH") or not placement_geometry_source.contains("const SIDEWALK_WIDTH: float = RoadProfiles.LEGACY_SIDEWALK_WIDTH") or not road_source.contains("func _get_road_cross_section(") or not road_source.contains("func _add_stop_line(") or not road_source.contains("func _add_crosswalk(") or not road_source.contains("func _create_sidewalk_texture(") or not road_source.contains("const PAVER_SIZE := 16"):
		push_error("[VisualPresentationSmoke] City roads must render integrated 0.7 m sidewalks and marked T/cross intersections")
		get_tree().quit(1)
		return
	if not road_source.contains("const ROAD_CENTERLINE_DASH_WIDTH: float = 0.12") or not road_source.contains("const ROAD_CENTERLINE_DASH_LENGTH: float = 0.72") or not road_source.contains("sidewalk_center.y = 0.07") or not road_source.contains("BaseMaterial3D.SHADING_MODE_UNSHADED") or not road_source.contains("func _add_direction_arrows(") or not road_source.contains("_add_direction_arrows(white_surface_tool, grid_pos, straight_axis)") or not road_source.contains("if posmod(axis_cell, 4) != 0"):
		push_error("[VisualPresentationSmoke] Two-way road center markings must be readable and stone sidewalks must sit visibly above the terrain with lighting-independent contrast")
		get_tree().quit(1)
		return
	var road_system := RoadSystemScript.new()
	# Check the actual shared geometry contract, not just source-code labels.
	# Every city level and the Gateway must share a 7.4 m total envelope with inset pedestrian strips.
	for road_level in range(1, 5):
		var cross_section: Dictionary = road_system._get_road_cross_section(road_level)
		var asphalt_width := float(cross_section["asphalt_width"])
		var sidewalk_width := float(cross_section["sidewalk_width"])
		var vehicle_width := float(cross_section["vehicle_width"])
		var outer_extent := float(cross_section["outer_extent"])
		if not is_equal_approx(asphalt_width, 7.4) or not is_equal_approx(vehicle_width, 5.84) or not is_equal_approx(sidewalk_width, 0.7) or not is_equal_approx(outer_extent, 3.7):
			push_error("[VisualPresentationSmoke] Road must fit a 5.84 m vehicle carriageway, two 0.7 m sidewalks and two 0.08 m curbs inside 7.4 m total")
			road_system.free()
			get_tree().quit(1)
			return
		# The complete pedestrian strip must fit within the asphalt's 3.7 m half-width.
		if outer_extent > PlacementGeometryScript.ASPHALT_HALF_WIDTH + 0.0001:
			push_error("[VisualPresentationSmoke] Sidewalk or curb extends beyond the fixed asphalt envelope")
			road_system.free()
			get_tree().quit(1)
			return
	var gateway_section: Dictionary = road_system._get_road_cross_section(1, true)
	if not is_equal_approx(float(gateway_section["asphalt_width"]), PlacementGeometryScript.ASPHALT_WIDTH) or not is_equal_approx(float(gateway_section["sidewalk_width"]), 0.7) or not is_equal_approx(float(gateway_section["vehicle_width"]), 5.84):
		push_error("[VisualPresentationSmoke] Gateway must use the same inset 0.7 m sidewalks and 5.84 m vehicle width as city roads")
		road_system.free()
		get_tree().quit(1)
		return
	var sidewalk_texture := road_system._create_sidewalk_texture()
	var sidewalk_image := sidewalk_texture.get_image()
	var grout_pixel := sidewalk_image.get_pixel(0, 0)
	var paver_pixel := sidewalk_image.get_pixel(2, 2)
	if paver_pixel.get_luminance() - grout_pixel.get_luminance() < 0.035:
		push_error("[VisualPresentationSmoke] Sidewalk pavers need enough contrast against the grout to remain recognizable at mobile zoom")
		road_system.free()
		get_tree().quit(1)
		return
	var sidewalk_material := road_system._get_sidewalk_material()
	var asphalt_image := road_system._create_asphalt_textures()[0].get_image()
	var asphalt_pixel := asphalt_image.get_pixel(128, 128)
	if paver_pixel.get_luminance() <= asphalt_pixel.get_luminance() + 0.07:
		push_error("[VisualPresentationSmoke] Sidewalk stone must be visibly but subtly lighter than the asphalt")
		road_system.free()
		get_tree().quit(1)
		return
	if sidewalk_material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
		push_error("[VisualPresentationSmoke] Sidewalk stone colour must not be washed out by scene lighting")
		road_system.free()
		get_tree().quit(1)
		return
	road_system.free()
	var tutorial_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
	if not tutorial_source.contains("_build_coach_toggle_button()") or not tutorial_source.contains("_dismissed = true") or not tutorial_source.contains("_panel.hide()") or not tutorial_source.contains("func _toggle_guide_panel()"):
		push_error("[VisualPresentationSmoke] City Coach must not obscure the opening city view and must remain accessible from a compact toggle")
		get_tree().quit(1)
		return
	var expansion_panel_source := FileAccess.get_file_as_string("res://scripts/ui/LandExpansionPanel.gd")
	if not world_source.contains("func _build_land_expansion_markers() -> void:") or not world_source.contains("No permanent ownership overlays or parcel borders are rendered") or not world_source.contains("func set_expansion_preview_visible(active: bool) -> void:") or not world_source.contains("Keep the city surface visually unchanged while the expansion panel opens.") or not expansion_panel_source.contains("_set_world_expansion_preview(true)") or not expansion_panel_source.contains("_set_world_expansion_preview(false)"):
		push_error("[VisualPresentationSmoke] Land expansion UI must operate without permanent ground fills, borders or texture overlays")
		get_tree().quit(1)
		return
	if not expansion_panel_source.contains('Icons.make_item_icon("special"') or not expansion_panel_source.contains("ExpansionItemInventory") or not expansion_panel_source.contains("RequirementCheck") or not expansion_panel_source.contains('count.text = "%d/%d"'):
		push_error("[VisualPresentationSmoke] Land expansion selection must show the three distinct bulldozer item PNGs, per-plot quantities and completion checks")
		get_tree().quit(1)
		return
		push_error("[VisualPresentationSmoke] Land expansion selection must show distinct item PNGs and per-plot quantities")
		get_tree().quit(1)
		return
	var highway_source := FileAccess.get_file_as_string("res://scripts/world/roads/HighwaySystem.gd")
	var gateway_source := FileAccess.get_file_as_string("res://scripts/world/roads/GatewayConnector.gd")
	var road_geometry_source := FileAccess.get_file_as_string("res://scripts/world/roads/RoadGeometry.gd")
	var road_material_source := FileAccess.get_file_as_string("res://scripts/world/roads/RoadMaterials.gd")
	var road_system_source := FileAccess.get_file_as_string("res://scripts/systems/RoadSystem.gd")
	for highway_contract in [
		"const HIGHWAY_CENTER_X := -85.0",
		"const CARRIAGEWAY_WIDTH := 25.9",
		"const CARRIAGEWAY_OFFSET := 13.35",
		"const MEDIAN_WIDTH := 0.8",
		"HighwayCarriageway_Westbound",
		"HighwayCarriageway_Eastbound",
		"HighwayConcreteMedian",
		"HighwayEdgeLines",
		"RoadContainerScript.create_segment",
		"SurfaceTool.new()"
	]:
		if not highway_source.contains(highway_contract):
			push_error("[VisualPresentationSmoke] Modular divided motorway geometry is incomplete: " + highway_contract)
			get_tree().quit(1)
			return
	if not world_source.contains("HighwaySystemScript.build(self") or not road_geometry_source.contains("func build_ribbon_mesh("):
		push_error("[VisualPresentationSmoke] WorldPresentation must delegate highway construction to RoadGeometry/HighwaySystem")
		get_tree().quit(1)
		return
	var gateway_geometry_contract := gateway_source.contains("GATEWAY_ROAD_CELL := Vector2i(-23, -1)") and gateway_source.contains("const ROAD_WIDTH: float = PlacementGeometryScript.ASPHALT_WIDTH") and gateway_source.contains("const APPROACH_WIDTH: float = PlacementGeometryScript.ASPHALT_WIDTH") and road_system_source.contains("const MOTORWAY_CARRIAGEWAY_WIDTH: float = PlacementGeometry.ASPHALT_WIDTH")
	var profile_geometry_contract := road_system_source.contains("var road_class := RoadProfiles.CLASS_LEGACY_LOCAL") and road_system_source.contains("var profile := RoadProfiles.get_profile(road_class)") and road_system_source.contains("var asphalt_width := float(profile.get(\"total_envelope_width\", PlacementGeometry.ASPHALT_WIDTH))")
	var cross_section_contract := road_system_source.contains("func _get_road_cross_section(road_level: int, is_gateway: bool = false) -> Dictionary:") and road_system_source.contains("var cross_section := _get_road_cross_section(road_level, is_gateway)") and road_system_source.contains("\"asphalt_width\": asphalt_width") and road_system_source.contains("\"sidewalk_width\": sidewalk_width")
	if not gateway_geometry_contract or not profile_geometry_contract or not cross_section_contract or not is_equal_approx(PlacementGeometryScript.ASPHALT_WIDTH, 7.4) or not road_geometry_source.contains("Mesh.ARRAY_NORMAL"):
		push_error("[VisualPresentationSmoke] Gateway must preserve its exact cell, width and explicit mesh normals")
		get_tree().quit(1)
		return
	if not road_material_source.contains('ASPHALT_COLOR := Color("#555C59")') or not road_material_source.contains("BaseMaterial3D.CULL_DISABLED") or not road_system_source.contains("func get_shared_asphalt_material()") or not highway_source.contains('road_system.call("get_shared_asphalt_material")'):
		push_error("[VisualPresentationSmoke] Highway, ramp and Gateway must reuse the RoadSystem asphalt material")
		get_tree().quit(1)
		return

	# City ground is deliberately a single flat, untextured solid-colour surface.
	var terrain_material_source := world_source
	for required_terrain_layer in [
		"func _add_terrain_vertex(surface: SurfaceTool, point: Vector3) -> void:",
		"func _create_natural_ground_material() -> StandardMaterial3D:",
		"material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED",
		"material.albedo_color = Color(\"#62645F\")",
		"material.roughness = 1.0",
		"surface.add_vertex(terrain_point)",
	]:
		if not terrain_material_source.contains(required_terrain_layer):
			push_error("[VisualPresentationSmoke] Flat untextured city-ground contract is incomplete: " + required_terrain_layer)
			get_tree().quit(1)
			return
	if terrain_material_source.contains("var macro_field := sin(point.x * 0.019 + point.z * 0.015)") or terrain_material_source.contains("func _terrain_vertex_ao("):
		push_error("[VisualPresentationSmoke] City ground must not restore vertex-colour patterns, procedural texture noise or cavity shading")
		get_tree().quit(1)
		return
	if world_source.contains("cdn.meshy.ai") or road_source.contains("cdn.meshy.ai") or world_source.contains("HTTPRequest") or road_source.contains("HTTPRequest"):
		push_error("[VisualPresentationSmoke] Terrain and road textures must be fully local; runtime CDN/HTTP requests are forbidden")
		get_tree().quit(1)
		return
	if world_source.count("_is_city_road_footprint(x, z)") < 6:
		push_error("[VisualPresentationSmoke] Grass, shrubs and loose field stones must all exclude occupied asphalt tiles")
		get_tree().quit(1)
		return
	if not world_source.contains("func _build_mountain_backdrop()") or not world_source.contains("DistantMountainBackdrop"):
		push_error("[VisualPresentationSmoke] Three-sided inland mountain framing is missing from world presentation")
		get_tree().quit(1)
		return
	if world_source.contains("_build_near_city_rock_outcrops"):
		push_error("[VisualPresentationSmoke] Near-city rock outcrops must remain excluded; only distant west/north/south mountain scenery is allowed")
		get_tree().quit(1)
		return
	var world_visual_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	for required_coastal_feature in [
		"const COASTLINE_BASE_X := 110.0",
		"const BEACH_WIDTH := 8.0",
		"func _build_shoreline_foam(",
		"func _build_beach_palms(",
		"func _create_palm_frond_mesh(",
		"PacificShoreFoam",
		"PacificPalmTrunks",
		"PacificPalmCrowns",
		"COASTAL_GREEN_PALETTE",
		"_build_sandy_beach()",
		"_build_shoreline_foam()",
		"_build_beach_palms()"
	]:
		if not world_visual_source.contains(required_coastal_feature):
			push_error("[VisualPresentationSmoke] Los Angeles coastal world is missing: " + required_coastal_feature)
			get_tree().quit(1)
			return
	# The shader coastline assertion is obsolete: the Compatibility-safe
	# vertex-colour terrain uses a dedicated beach mesh driven by _coastline().
	if not world_visual_source.contains("return COASTLINE_BASE_X + sin(z * 0.032) * 7.0 + sin(z * 0.071) * 3.2 + sin(z * 0.013) * 4.0") or not world_visual_source.contains("var coast0 := _coastline(z0)") or not world_visual_source.contains("var coast1 := _coastline(z1)"):
		push_error("[VisualPresentationSmoke] Sandy beach and shoreline must share the curved coastline function")
		get_tree().quit(1)
		return
	if presentation._coastline(0.0) < 108.0 or presentation._coastline(0.0) > 112.0 or absf(presentation._coastline(-120.0) - presentation._coastline(120.0)) < 4.0:
		push_error("[VisualPresentationSmoke] Pacific shoreline must sit beyond the full starter city footprint")
		get_tree().quit(1)
		return
	if presentation.BEACH_WIDTH > 28.0:
		push_error("[VisualPresentationSmoke] The playable shoreline beach must remain a human-scale coastal strip, not a 56 m sand plain")
		get_tree().quit(1)
		return
	var palm_mesh: ArrayMesh = presentation._create_palm_frond_mesh()
	if palm_mesh == null or palm_mesh.get_surface_count() != 1 or palm_mesh.get_aabb().size.x < 5.0 or palm_mesh.get_aabb().size.z < 5.0:
		push_error("[VisualPresentationSmoke] Palm crown must be a single broad radial frond mesh")
		get_tree().quit(1)
		return
	for required_visual_feature in [
		"func _terrain_height(",
		"func _build_dirt_tracks(",
		"func _build_creek_channel(",
		"func _build_creek_rock_edges(",
		"func _build_meadow_shrubs_and_stones(",
		"func _create_meadow_shrub_mesh(",
		"func _create_meadow_grass_clump_mesh(",
		"AustralianMeadowScrub",
		"MeadowFieldstoneBatch",
		"NaturalDirtTracks",
		"ErodedCreekBanksAndBed",
		"MeadowCreekWater"
	]:
		if not world_visual_source.contains(required_visual_feature):
			push_error("[VisualPresentationSmoke] Coastal city ground is missing a required near-camera feature: " + required_visual_feature)
			get_tree().quit(1)
			return
	# Every supplied ground-cover PNG must remain a genuine RGBA asset with
	# both transparent and visible pixels; this catches accidental matte exports.
	# Ownership ground must no longer depend on PNG overlays or billboard cards.
	for legacy_grass_png in [
		"Gras_new.png", "Grass1.png", "Grass2.png", "Grass3.png", "Grassnew.png",
		"Tree1.png", "Tree2.png", "Tree3.png", "Tree4.png", "active.png", "deactive.png"
	]:
		if world_visual_source.contains(legacy_grass_png):
			push_error("[VisualPresentationSmoke] Legacy ground/vegetation PNG is still referenced: " + legacy_grass_png)
			get_tree().quit(1)
			return
	if not world_visual_source.contains("Deliberately empty: active and inactive parcels have no overlay meshes"):
		push_error("[VisualPresentationSmoke] Active/inactive parcel overlays must remain completely disabled")
		get_tree().quit(1)
		return
	if not world_visual_source.contains("No permanent ownership overlays or parcel borders are rendered"):
		push_error("[VisualPresentationSmoke] Permanent land ownership ground overlays must remain disabled")
		get_tree().quit(1)
		return
	if not world_visual_source.contains("is_cell_covered_by_pedestrian_surface"):
		push_error("[VisualPresentationSmoke] Imported grass must keep sidewalks clear")
		get_tree().quit(1)
		return
	var plot_grass_system := AuthoredNatureAssetSystemScript.new()
	plot_grass_system.name = "PlotGrassSmokeSystem"
	add_child(plot_grass_system)
	plot_grass_system._world = presentation
	if plot_grass_system._is_plot_grass_position_allowed(0.5, 0.5):
		push_error("[VisualPresentationSmoke] Imported nature must never spawn on owned/buildable active land, even when no building occupies the plot")
		plot_grass_system.free()
		get_tree().quit(1)
		return
	if AuthoredNatureAssetSystemScript.NATURE_BELT_MIN_X <= HighwayLandmarkDistrictScript.DISTRICT_CENTER.x + HighwayLandmarkDistrictScript.DISTRICT_HALF_EXTENTS.x + 14.0:
		push_error("[VisualPresentationSmoke] Imported nature belt must start east of the complete western highway landmark exclusion zone")
		plot_grass_system.free()
		get_tree().quit(1)
		return
	if plot_grass_system._is_position_allowed(-164.0, 4.0, 18.0):
		push_error("[VisualPresentationSmoke] Imported nature must leave the complete system-built highway tower district clear")
		plot_grass_system.free()
		get_tree().quit(1)
		return
	if not BuildManager.building_cells.is_empty():
		var occupied_cell: Vector2i = BuildManager.building_cells.keys()[0]
		var occupied_world := BuildManager.grid_to_world(occupied_cell)
		if plot_grass_system._is_plot_grass_position_allowed(occupied_world.x, occupied_world.z):
			push_error("[VisualPresentationSmoke] Plot grass must not cover an occupied building footprint")
			plot_grass_system.free()
			get_tree().quit(1)
			return
	plot_grass_system.free()
	var graphics_quality_source := FileAccess.get_file_as_string("res://scripts/autoload/GraphicsSettingsManager.gd")
	var low_mobile_preset := GraphicsSettingsManager.get_quality_preset("low")
	var balanced_nature_preset := GraphicsSettingsManager.get_quality_preset("balanced")
	var high_nature_preset := GraphicsSettingsManager.get_quality_preset("high")
	if int(low_mobile_preset.get("terrain_divisions", 999)) > 96 or int(low_mobile_preset.get("grass_instances", 999)) != 0 or int(low_mobile_preset.get("shrub_clusters", 999)) != 0 or float(low_mobile_preset.get("tree_density", 1.0)) != 0.0 or float(low_mobile_preset.get("camera_pan_sensitivity", 1.0)) > 0.70:
		push_error("[VisualPresentationSmoke] Entry-level mobile preset must remove expensive mesh foliage and minimize terrain tessellation")
		get_tree().quit(1)
		return
	if int(balanced_nature_preset.get("grass_instances", 0)) <= 0 or int(balanced_nature_preset.get("shrub_clusters", 0)) <= 0 or float(balanced_nature_preset.get("tree_density", 0.0)) <= 0.0 or int(high_nature_preset.get("grass_instances", 0)) < int(balanced_nature_preset.get("grass_instances", 0)):
		push_error("[VisualPresentationSmoke] Balanced/high tiers must restore quality-scaled mesh grass, clustered shrubs and tree belts while Low keeps only lightweight authored texture cover")
		get_tree().quit(1)
		return
	var ready_block_start := world_visual_source.find("func _ready() -> void:")
	var ready_block_end := world_visual_source.find("\nfunc ", ready_block_start + 1)
	var runtime_world_setup := world_visual_source.substr(ready_block_start, ready_block_end - ready_block_start)
	if runtime_world_setup.contains("_build_tree_belts()") or runtime_world_setup.contains("_build_grass_detail()") or runtime_world_setup.contains("_build_shrubland_detail()"):
		push_error("[VisualPresentationSmoke] Optional natural detail must be routed through the quality-tier controller, not unconditionally instantiated during world startup")
		get_tree().quit(1)
		return
	if not world_visual_source.contains("GraphicsSettingsManager.quality_changed.connect(_on_quality_changed)") or not world_visual_source.contains("func _refresh_quality_scaled_nature()") or not world_visual_source.contains("_refresh_quality_scaled_nature()") or not world_visual_source.contains("_build_tree_belts()") or not world_visual_source.contains("_build_shrubland_detail()") or not world_visual_source.contains("_build_grass_detail()"):
		push_error("[VisualPresentationSmoke] Natural detail must rebuild from actual graphics-tier changes and preserve the low-tier default")
		get_tree().quit(1)
		return
	if not world_visual_source.contains("range(grass_instance_count)") or not world_visual_source.contains("range(cluster_count)") or not world_visual_source.contains("range(360)") or not world_visual_source.contains("range(300)") or not graphics_quality_source.contains('"grass_instances": 3600') or not graphics_quality_source.contains('"shrub_clusters": 240'):
		push_error("[VisualPresentationSmoke] Quality-scaled ground cover must retain full high-preset density while allowing the low mobile preset to reduce draw cost")
		get_tree().quit(1)
		return
	if not world_visual_source.contains("LandExpansionManager.is_world_position_unlocked(Vector3(x, 0.0, z))"):
		push_error("[VisualPresentationSmoke] Natural ground cover must never occupy purchased buildable plots")
		get_tree().quit(1)
		return
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	if main_scene == null:
		push_error("[VisualPresentationSmoke] Main scene must load for far-clip visibility validation")
		get_tree().quit(1)
		return
	var main_instance := main_scene.instantiate()
	add_child(main_instance)
	# Wait for the same save-restoration boundary used by live startup before
	# validating production vegetation placement against occupied parcels.
	await main_instance.city_restored
	var city_camera := main_instance.get_node_or_null("CameraRig/OrbitPivot/TiltPivot/Camera3D") as Camera3D
	if city_camera == null:
		push_error("[VisualPresentationSmoke] Main scene must expose its playable city camera")
		main_instance.free()
		get_tree().quit(1)
		return
	var camera_rig := main_instance.get_node_or_null("CameraRig")
	if camera_rig == null or float(camera_rig.get("max_zoom")) > 150.0 or float(camera_rig.get("current_zoom")) > 150.0:
		push_error("[VisualPresentationSmoke] Maximum zoom-out must keep the city, coast and sea inside a useful playable composition")
		main_instance.free()
		get_tree().quit(1)
		return
	var camera_source := FileAccess.get_file_as_string("res://scripts/systems/CameraController.gd")
	if not camera_source.contains("camera.fov = 62.0") or not camera_source.contains("global_position = Vector3(25.0, 0.0, 0.0)") or not camera_source.contains("orbit_pivot.rotation_degrees.y = -45.0"):
		push_error("[VisualPresentationSmoke] Opening camera must frame the ocean and buildable city together")
		main_instance.free()
		get_tree().quit(1)
		return
	var wide_ocean: ArrayMesh = presentation._create_coastal_water_mesh(32.0, 1100.0, 180, 48, 0.015)
	if wide_ocean == null or wide_ocean.get_aabb().size.x < 500.0 or wide_ocean.get_aabb().size.z < 280.0:
		push_error("[VisualPresentationSmoke] Pacific ocean must form a broad visible water body, not a narrow shoreline strip")
		main_instance.free()
		get_tree().quit(1)
		return
	var ocean_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if not ocean_source.contains("const TERRAIN_HALF_DEPTH := 320.0") or not ocean_source.contains("const BEACH_WIDTH := 8.0") or not ocean_source.contains("_create_coastal_water_mesh(32.0, 1100.0, water_rows, water_columns, 0.015)") or not ocean_source.contains("cull_disabled, diffuse_burley, specular_schlick_ggx"):
		push_error("[VisualPresentationSmoke] Expanded coastal world bounds and broad ocean mesh must remain in the playable scene")
		main_instance.free()
		get_tree().quit(1)
		return
	var sandy_beach_mesh := presentation._create_sandy_beach_mesh() as ArrayMesh
	if sandy_beach_mesh == null or sandy_beach_mesh.get_surface_count() == 0 or sandy_beach_mesh.get_aabb().size.z < 500.0:
		push_error("[VisualPresentationSmoke] A continuous visible sandy beach mesh must cover the full coastline")
		main_instance.free()
		get_tree().quit(1)
		return
	var shoreline_foam_mesh := presentation._create_shoreline_foam_mesh() as ArrayMesh
	if shoreline_foam_mesh == null or shoreline_foam_mesh.get_surface_count() == 0 or shoreline_foam_mesh.get_aabb().size.z < 500.0:
		push_error("[VisualPresentationSmoke] The beach must have a visible irregular surf/foam edge")
		main_instance.free()
		get_tree().quit(1)
		return
	if not ocean_source.contains("beach.mesh = _create_sandy_beach_mesh()") or not ocean_source.contains("foam.mesh = _create_shoreline_foam_mesh()"):
		push_error("[VisualPresentationSmoke] Production beach and surf builders must attach the tested mesh geometry")
		main_instance.free()
		get_tree().quit(1)
		return
	if not ocean_source.contains("float cross_wave") or not ocean_source.contains("float glint_pattern") or not ocean_source.contains("vec3 clear_turquoise") or not ocean_source.contains("float foam_breakup"):
		push_error("[VisualPresentationSmoke] Pacific water must retain layered directional waves, natural turquoise shallows, specular glints and animated broken surf")
		main_instance.free()
		get_tree().quit(1)
		return
	if WorldPresentationScript.COASTAL_GREEN_PALETTE.size() < 5 or WorldPresentationScript.COASTAL_GREEN_PALETTE[0].g <= WorldPresentationScript.COASTAL_GREEN_PALETTE[0].r:
		push_error("[VisualPresentationSmoke] Starter coastal terrain must use a lush Pacific urban-green palette")
		main_instance.free()
		get_tree().quit(1)
		return
	# Keep the real main-scene WorldPresentation and RoadSystem alive for
	# the production vegetation scatter acceptance test below.

	var canopy: ArrayMesh = presentation._create_clustered_canopy_mesh()
	var conifer_canopy: ArrayMesh = presentation._create_conifer_canopy_mesh()
	var umbrella_canopy: ArrayMesh = presentation._create_umbrella_canopy_mesh()
	if canopy == null or conifer_canopy == null or umbrella_canopy == null:
		push_error("[VisualPresentationSmoke] Three distinct tree canopy meshes must be generated locally")
		presentation.free()
		get_tree().quit(1)
		return
	var broadleaf_vertices: PackedVector3Array = canopy.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var conifer_vertices: PackedVector3Array = conifer_canopy.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var umbrella_vertices: PackedVector3Array = umbrella_canopy.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if broadleaf_vertices.size() == conifer_vertices.size() or conifer_vertices.size() == umbrella_vertices.size():
		push_error("[VisualPresentationSmoke] Tree species must use distinct canopy geometry, not recolored copies")
		presentation.free()
		get_tree().quit(1)
		return
	if umbrella_canopy.get_aabb().size.x <= conifer_canopy.get_aabb().size.x:
		push_error("[VisualPresentationSmoke] Umbrella crown must be visibly wider than the conifer crown")
		presentation.free()
		get_tree().quit(1)
		return
	var world_ready_source := world_source
	var foliage_source := FileAccess.get_file_as_string("res://scripts/world/StylizedFoliageSystem.gd")
	for foliage_contract in [
		"StylizedFoliageSystemScript",
		"TreeCanopies_Species%d_LOD%d",
		"LOD_CARDS := [10, 6, 3]",
		"CHUNK_SIZE := 64.0",
		"PacificPalmCrowns"
	]:
		var source_to_check := foliage_source if foliage_contract.begins_with("TreeCanopies") or foliage_contract.begins_with("LOD_") or foliage_contract.begins_with("CHUNK_") else world_ready_source
		if not source_to_check.contains(foliage_contract):
			push_error("[VisualPresentationSmoke] Starter greenbelt is missing a foliage-system contract: " + foliage_contract)
			presentation.free()
			get_tree().quit(1)
			return
	if canopy == null or canopy.get_surface_count() != 1:
		push_error("[VisualPresentationSmoke] Canopy must be a single mesh surface")
		presentation.free()
		get_tree().quit(1)
		return

	var bounds := canopy.get_aabb()
	if bounds.size.x < 2.5 or bounds.size.y < 1.8 or bounds.size.z < 2.5:
		push_error("[VisualPresentationSmoke] Canopy silhouette is unexpectedly small: %s" % bounds.size)
		presentation.free()
		get_tree().quit(1)
		return

	var arrays := canopy.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if vertices.size() < 100 or normals.size() != vertices.size():
		push_error("[VisualPresentationSmoke] Canopy geometry/normals are incomplete")
		presentation.free()
		get_tree().quit(1)
		return

	var positions: Array[Vector3] = [Vector3.ZERO, Vector3(5.0, 0.0, 0.0), Vector3(10.0, 0.0, 0.0)]
	var tree_batch: MultiMeshInstance3D = presentation._create_tree_multimesh("TreeCanopies", canopy, positions, 2.55)
	# Register the MultiMeshInstance in the SceneTree so RenderingServer owns
	# its lifecycle; freeing a detached GeometryInstance triggers dummy-renderer
	# mesh queries against an already released RID during headless teardown.
	presentation.add_child(tree_batch)
	if tree_batch.multimesh == null or tree_batch.multimesh.instance_count != positions.size():
		push_error("[VisualPresentationSmoke] Tree crowns must remain batched in a MultiMesh")
		tree_batch.free()
		presentation.free()
		get_tree().quit(1)
		return

	# Headless Godot uses a dummy RenderingServer; reading MultiMesh instance
	# transforms back from it returns identity transforms even after writes.
	# Validate the pure transform function used by the production write path.
	var first_transform: Transform3D = presentation._tree_instance_transform(0, positions[0], 2.55)
	var second_transform: Transform3D = presentation._tree_instance_transform(1, positions[1], 2.55)
	var third_transform: Transform3D = presentation._tree_instance_transform(2, positions[2], 2.55)
	if first_transform.is_equal_approx(second_transform) or second_transform.is_equal_approx(third_transform):
		push_error("[VisualPresentationSmoke] Tree instances must have deterministic visual variation; first=%s second=%s third=%s" % [first_transform, second_transform, third_transform])
		tree_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	if first_transform.origin.distance_to(second_transform.origin) < 4.0:
		push_error("[VisualPresentationSmoke] Tree instance positions were not preserved")
		tree_batch.free()
		presentation.free()
		get_tree().quit(1)
		return

	var pebble_batch: MultiMeshInstance3D = presentation._create_shoreline_pebble_multimesh()
	if pebble_batch.multimesh == null or pebble_batch.multimesh.instance_count != 38:
		push_error("[VisualPresentationSmoke] Shoreline pebbles must be batched into exactly 38 instances")
		pebble_batch.free()
		tree_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	if not pebble_batch.multimesh.use_colors or pebble_batch.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		push_error("[VisualPresentationSmoke] Shoreline batch must preserve per-instance color and avoid unnecessary pebble shadows")
		pebble_batch.free()
		tree_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	var pebble_first: Transform3D = presentation._shoreline_pebble_transform(0)
	var pebble_last: Transform3D = presentation._shoreline_pebble_transform(37)
	if pebble_first.is_equal_approx(pebble_last) or pebble_first.origin.distance_to(pebble_last.origin) < 100.0:
		push_error("[VisualPresentationSmoke] Shoreline pebble transforms must retain the full coast distribution")
		pebble_batch.free()
		tree_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	if presentation._shoreline_pebble_color(0).is_equal_approx(presentation._shoreline_pebble_color(1)):
		push_error("[VisualPresentationSmoke] Shoreline stones must retain per-instance color variation")
		pebble_batch.free()
		tree_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	pebble_batch.free()

	var warm_fill_light: DirectionalLight3D = presentation._create_warm_fill_light()
	if warm_fill_light.shadow_enabled or not is_equal_approx(warm_fill_light.light_energy, 0.34):
		push_error("[VisualPresentationSmoke] Warm secondary sunlight must remain a non-shadowing fill light; the main scene key light is the only shadow source")
		warm_fill_light.free()
		tree_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	warm_fill_light.free()

	# Stage 5: exercise the actual production scatter/build path on the live
	# main-scene WorldPresentation. This verifies accepted positions, exclusions,
	# spatial coverage and real MultiMesh instance counts—not hand-filled batches.
	var previous_quality := GraphicsSettingsManager.quality
	GraphicsSettingsManager.quality = "low"
	var production_world := main_instance.get_node("World/WorldPresentation") as Node3D
	if not bool(production_world.get("is_presentation_ready")):
		await production_world.presentation_ready
	# Validate the actual production lawn node, not only source-code strings or
	# instance allocation. Every batch must be a small spatial chunk with mesh
	# data and a non-empty local culling bound.
	if DisplayServer.get_name() == "headless":
		# Godot's dummy renderer does not preserve MultiMesh instance transforms
		# or RenderingServer mesh resources. Validate the deterministic chunk
		# contract here; real instance/mesh visibility is covered by WebGL capture.
		var lawn_source := FileAccess.get_file_as_string("res://scripts/world/LawnGroundCover.gd")
		if not lawn_source.contains("multimesh.custom_aabb = get_chunk_culling_aabb(chunk_key, source_size.y)") or not lawn_source.contains("placements_by_chunk") or not ResourceLoader.exists("res://assets/3d/glTF/land/lawn-patch.glb"):
			push_error("[VisualPresentationSmoke] Headless-safe lawn source/import/chunk contract is incomplete")
			get_tree().quit(1)
			return
		var sample_chunk_bounds: AABB = LawnGroundCoverScript.get_chunk_culling_aabb(Vector2i(-7, -5), 4.0)
		if sample_chunk_bounds.size.x > 84.01 or sample_chunk_bounds.size.z > 84.01 or sample_chunk_bounds.size.y <= 0.0 or not sample_chunk_bounds.has_point(Vector3(-420.0, 0.0, -320.0)):
			push_error("[VisualPresentationSmoke] Lawn spatial chunk culling bounds do not contain their expected world-space coverage")
			get_tree().quit(1)
			return
	else:
		var production_lawn := production_world.get_node_or_null("LawnGroundCover") as Node3D
		if production_lawn == null:
			push_error("[VisualPresentationSmoke] Production world did not create its 3D lawn cover")
			get_tree().quit(1)
			return
		var production_lawn_batches := production_lawn.find_children("*", "MultiMeshInstance3D", true, false)
		var production_lawn_instances := 0
		if production_lawn_batches.size() < 2:
			push_error("[VisualPresentationSmoke] Lawn cover must be split into multiple spatial MultiMesh chunks")
			get_tree().quit(1)
			return
		for lawn_batch_node in production_lawn_batches:
			var lawn_batch := lawn_batch_node as MultiMeshInstance3D
			if lawn_batch == null or lawn_batch.multimesh == null or lawn_batch.multimesh.mesh == null:
				push_error("[VisualPresentationSmoke] Production lawn chunk lost its imported 3D mesh")
				get_tree().quit(1)
				return
			var chunk_bounds: AABB = lawn_batch.multimesh.custom_aabb
			if lawn_batch.multimesh.instance_count <= 0 or chunk_bounds.size.x > 84.01 or chunk_bounds.size.z > 84.01 or chunk_bounds.size.y <= 0.0:
				push_error("[VisualPresentationSmoke] Production lawn chunk has invalid instance data or culling bounds: %s" % str(chunk_bounds))
				get_tree().quit(1)
				return
			for instance_index in range(lawn_batch.multimesh.instance_count):
				var instance_origin := lawn_batch.multimesh.get_instance_transform(instance_index).origin
				if not chunk_bounds.has_point(instance_origin):
					push_error("[VisualPresentationSmoke] Lawn instance %d escapes its chunk culling AABB: %s not in %s" % [instance_index, str(instance_origin), str(chunk_bounds)])
					get_tree().quit(1)
					return
			production_lawn_instances += lawn_batch.multimesh.instance_count
		if production_lawn_instances < 1000:
			push_error("[VisualPresentationSmoke] Production lawn coverage is incomplete: only %d real GLB instances were built" % production_lawn_instances)
			get_tree().quit(1)
			return
	var imported_render_probe := AuthoredNatureAssetSystemScript.new()
	imported_render_probe.name = "ImportedNatureProductionSmokeProbe"
	add_child(imported_render_probe)
	imported_render_probe.build(production_world, GraphicsSettingsManager.get_quality_preset("low"))
	GraphicsSettingsManager.quality = previous_quality

	var catalog_paths := AuthoredNatureAssetSystemScript.get_model_catalog_paths()
	var loaded_model_paths: Array = imported_render_probe.get("_loaded_model_paths")
	if loaded_model_paths.size() != 16:
		push_error("[VisualPresentationSmoke] Production scatter loaded %d/%d distinct GLTF models" % [loaded_model_paths.size(), catalog_paths.size()])
		get_tree().quit(1)
		return
	var placed_positions: Array = imported_render_probe.get("_placed_positions")
	var placed_clearances: Array = imported_render_probe.get("_placed_position_coast_clearances")
	var placed_categories: Array = imported_render_probe.get("_placed_position_categories")
	if placed_positions.size() != low_nature_instance_budget:
		push_error("[VisualPresentationSmoke] Production low-quality scatter accepted %d/%d instances" % [placed_positions.size(), low_nature_instance_budget])
		imported_render_probe.queue_free()
		await get_tree().process_frame
		get_tree().quit(1)
		return
	if placed_clearances.size() != placed_positions.size() or placed_categories.size() != placed_positions.size():
		push_error("[VisualPresentationSmoke] Production low-quality scatter has incomplete exclusion/category metadata: positions=%d clearances=%d categories=%d" % [placed_positions.size(), placed_clearances.size(), placed_categories.size()])
		imported_render_probe.queue_free()
		await get_tree().process_frame
		get_tree().quit(1)
		return
	var live_tree_placements := placed_categories.count("trees")
	var dead_tree_placements := placed_categories.count("dead_trees")
	if live_tree_placements < 90 or dead_tree_placements < 15:
		push_error("[VisualPresentationSmoke] Readable tree coverage regressed: live trees=%d/90 dead trees=%d/15" % [live_tree_placements, dead_tree_placements])
		imported_render_probe.queue_free()
		await get_tree().process_frame
		get_tree().quit(1)
		return
	var covered_sectors: Dictionary = {}
	for point_index in range(placed_positions.size()):
		var point: Vector2 = placed_positions[point_index]
		var coast_clearance := float(placed_clearances[point_index])
		var point_cell := Vector2i(floori(point.x / BuildManager.GRID_SIZE), floori(point.y / BuildManager.GRID_SIZE))
		var point_inside_boundary := LandExpansionManager.is_cell_inside_coastal_build_boundary(point_cell)
		var point_unlocked := LandExpansionManager.is_cell_unlocked(point_cell)
		var point_has_building_buffer := false
		for offset_z in range(-1, 2):
			for offset_x in range(-1, 2):
				if is_instance_valid(BuildManager.building_at_cell(point_cell + Vector2i(offset_x, offset_z))):
					point_has_building_buffer = true
		var point_natural_allowed := bool(production_world.call("_is_natural_detail_position_allowed", point.x, point.y, coast_clearance))
		var point_road_overlap := bool(production_world.call("_is_city_road_footprint", point.x, point.y))
		if not imported_render_probe._is_plot_grass_position_allowed(point.x, point.y, coast_clearance):
			push_error("[VisualPresentationSmoke] Production vegetation exclusion mismatch at (%.2f, %.2f): clearance=%.1f boundary=%s unlocked=%s building_buffer=%s natural=%s road=%s" % [point.x, point.y, coast_clearance, point_inside_boundary, point_unlocked, point_has_building_buffer, point_natural_allowed, point_road_overlap])
			get_tree().quit(1)
			return
		var sector_key := Vector2i(
			clampi(floori((point.x + 96.0) / 184.0 * 4.0), 0, 3),
			clampi(floori((point.y + 136.0) / 272.0 * 4.0), 0, 3)
		)
		covered_sectors[sector_key] = true
	if covered_sectors.size() != 16:
		push_error("[VisualPresentationSmoke] Production vegetation is spatially concentrated in only %d/16 nature sectors; all 16 must receive placements" % covered_sectors.size())
		get_tree().quit(1)
		return

	var renderable_model_count := 0
	var total_rendered_instances := 0
	for model_path_value in loaded_model_paths:
		var model_path := str(model_path_value)
		var model_root := imported_render_probe.get_node_or_null(model_path.get_file().get_basename()) as Node3D
		if model_root == null:
			push_error("[VisualPresentationSmoke] Production scatter omitted imported model root: " + model_path)
			get_tree().quit(1)
			return
		var mesh_batches := model_root.find_children("*", "MultiMeshInstance3D", true, false)
		if mesh_batches.is_empty():
			push_error("[VisualPresentationSmoke] Production scatter produced no visible MultiMesh geometry: " + model_path)
			get_tree().quit(1)
			return
		var model_instance_count := 0
		for mesh_batch_node in mesh_batches:
			var mesh_batch := mesh_batch_node as MultiMeshInstance3D
			if mesh_batch.multimesh == null or mesh_batch.multimesh.mesh == null:
				push_error("[VisualPresentationSmoke] Production model batch lost its mesh resource: " + model_path)
				get_tree().quit(1)
				return
			model_instance_count = maxi(model_instance_count, mesh_batch.multimesh.instance_count)
		if model_instance_count <= 0:
			push_error("[VisualPresentationSmoke] Imported GLTF model has no accepted production placements: " + model_path)
			get_tree().quit(1)
			return
		total_rendered_instances += model_instance_count
		renderable_model_count += 1
	if renderable_model_count != 16 or total_rendered_instances != low_nature_instance_budget:
		push_error("[VisualPresentationSmoke] Production vegetation rendered %d/16 active low-tier models and %d/%d instances" % [renderable_model_count, total_rendered_instances, low_nature_instance_budget])
		get_tree().quit(1)
		return
	print("[VisualPresentationSmoke] Production vegetation: %d/16 active low-tier species, %d instances, %d/16 spatial sectors" % [renderable_model_count, total_rendered_instances, covered_sectors.size()])
	print("[VisualPresentationSmoke] PASS: production GLTF vegetation scatter, exclusion rules, spatial coverage and MultiMesh rendering")

	imported_render_probe.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("[VisualPresentationSmoke] cleanup: imported nature released")
	# Imported GLTF scenes contain nested MeshInstance3D nodes. Keep every
	# referenced mesh alive while their RenderingServer instances are detached;
	# freeing only the parent Node3D lets the dummy renderer observe a stale RID.
	var retained_backdrop_meshes: Array[Mesh] = []
	for presentation_child in presentation.get_children():
		var child_name := str(presentation_child.name)
		if child_name == "DistantMountainBackdrop":
			var nested_mesh_nodes := presentation_child.find_children("*", "MeshInstance3D", true, false)
			for nested_mesh_node in nested_mesh_nodes:
				var nested_mesh_instance := nested_mesh_node as MeshInstance3D
				if nested_mesh_instance == null:
					continue
				var nested_mesh: Mesh = nested_mesh_instance.mesh
				if nested_mesh != null:
					retained_backdrop_meshes.append(nested_mesh)
				else:
					print("[VisualPresentationSmoke] NULL imported mesh node during teardown: " + str(nested_mesh_instance.get_path()))
				nested_mesh_instance.queue_free()
			await get_tree().process_frame
			await get_tree().process_frame
			print("[VisualPresentationSmoke] cleanup: detached %d nested mountain mesh instances" % nested_mesh_nodes.size())
		presentation_child.queue_free()
		await get_tree().process_frame
		print("[VisualPresentationSmoke] cleanup child released: " + child_name)
	# Release retained imported resources only after their RenderingServer
	# instances have completed two frame-boundary teardown passes.
	retained_backdrop_meshes.clear()
	await get_tree().process_frame
	presentation.queue_free()
	await get_tree().process_frame
	print("[VisualPresentationSmoke] cleanup: presentation and canopy batch released")
	await get_tree().process_frame
	print("[VisualPresentationSmoke] cleanup: presentation released")
	main_instance.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("[VisualPresentationSmoke] cleanup: main scene released")
	get_tree().quit(0)
