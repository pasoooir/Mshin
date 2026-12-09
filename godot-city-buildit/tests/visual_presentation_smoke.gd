extends Node

const WorldPresentationScript = preload("res://scripts/world/WorldPresentation.gd")
const AuthoredNatureAssetSystemScript = preload("res://scripts/world/AuthoredNatureAssetSystem.gd")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")
const PlacementGeometryScript = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const HighwayLandmarkDistrictScript = preload("res://scripts/world/HighwayLandmarkDistrict.gd")
const BuildingAssetModelScript = preload("res://scripts/buildings/BuildingAssetModel.gd")


func _ready() -> void:
	var presentation := WorldPresentationScript.new()
	add_child(presentation)
	var imported_nature_source := FileAccess.get_file_as_string("res://scripts/world/AuthoredNatureAssetSystem.gd")
	for nature_contract in [
		"var tree_count := 320 if quality == \"low\" else (480 if quality == \"balanced\" else 650)",
		"var shrub_count := 220 if quality == \"low\" else (360 if quality == \"balanced\" else 480)",
		"var grass_count := 1600 if quality == \"low\" else (2600 if quality == \"balanced\" else 3800)",
		"return lerpf(0.08, 0.16, variation)",
		"return lerpf(0.14, 0.24, variation)",
		"return lerpf(0.08, 0.15, variation)"
	]:
		if not imported_nature_source.contains(nature_contract):
			push_error("[VisualPresentationSmoke] Imported GLTF vegetation density/height balance regressed: " + nature_contract)
			get_tree().quit(1)
			return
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
		"BillboardSteelLeg_"
	]:
		if not landmark_source.contains(landmark_contract):
			push_error("[VisualPresentationSmoke] Western motorway landmark implementation is missing: " + landmark_contract)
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
	presentation._build_meadow_biome_overlays()
	if presentation.get_node_or_null("MeadowBiomePatches") != null:
		push_error("[VisualPresentationSmoke] Disconnected biome islands must not be rendered over the continuous meadow")
		get_tree().quit(1)
		return
	# Coastline regression: water geometry must follow the curved beach edge,
	# and the terrain must taper to the sea datum instead of overlapping it.
	var coast_sample := presentation._coastline(0.0)
	var owned_plot_ao := presentation._terrain_vertex_ao(0.0, 0.0)
	var natural_terrain_ao := presentation._terrain_vertex_ao(54.0, 54.0)
	if not is_equal_approx(owned_plot_ao, 1.0):
		push_error("[VisualPresentationSmoke] Buildable starter plots must remain evenly lit without terrain cavity shading")
		get_tree().quit(1)
		return
	if natural_terrain_ao < 0.86 or natural_terrain_ao > 1.0 or natural_terrain_ao >= 1.0:
		push_error("[VisualPresentationSmoke] Natural terrain must apply restrained Compatibility-safe vertex cavity shading")
		get_tree().quit(1)
		return
	if absf(presentation._terrain_height(coast_sample, 0.0)) > 0.01:
		push_error("[VisualPresentationSmoke] Beach terrain must meet the ocean at the sea datum")
		get_tree().quit(1)
		return
	var starter_plot_height := presentation._terrain_height(12.0, 12.0)
	var outer_meadow_height := presentation._terrain_height(78.0, -54.0)
	if absf(starter_plot_height) > 0.01:
		push_error("[VisualPresentationSmoke] Starter build plots must remain perfectly level")
		get_tree().quit(1)
		return
	if absf(outer_meadow_height) < 0.65 or absf(outer_meadow_height) > 3.5:
		push_error("[VisualPresentationSmoke] Outer meadow must have visible but restrained rolling terrain relief; sampled height=%s" % outer_meadow_height)
		get_tree().quit(1)
		return

	# A purchased plot must become a level, road/building-ready 3D surface.
	# Its outside edge blends back into natural relief without unlocking the
	# neighboring plot or allowing decorative vegetation to overlap the seam.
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
	if absf(natural_neighbor_height) < 0.25 or absf(claimed_plot_transition_height) >= absf(natural_neighbor_height) * 0.85:
		push_error("[VisualPresentationSmoke] Unowned terrain beside a purchased plot must smoothly blend from the flat parcel boundary")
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
	if not world_source.contains("func _create_ground_detail_texture() -> Texture2D:") or not world_source.contains("material.albedo_texture = _create_ground_detail_texture()"):
		push_error("[VisualPresentationSmoke] Ground detail texture must be generated locally and applied to the terrain material")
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
		"placement * local_transform",
		"ground_offset",
		"var lowest_y := INF",
		"var highest_y := -INF",
		"int(round(float(grass_count) * 0.85))",
		"int(round(float(grass_count) * 0.10))",
		"int(round(float(grass_count) * 0.05))",
		"return lerpf(0.08, 0.16, variation)",
		"return lerpf(0.14, 0.24, variation)",
		"var tree_count := 150 if quality == \"low\" else (260 if quality == \"balanced\" else 400)",
		"var grass_count := 2000 if quality == \"low\" else (3600 if quality == \"balanced\" else 5500)",
		"if category == \"trees\" and _rng.randf() < 0.05",
		"batch.visibility_range_end = 520.0 if path.contains(\"Tree\") or path.contains(\"Pine\") else 300.0"
	]:
		if not nature_system_source.contains(required_nature_contract):
			push_error("[VisualPresentationSmoke] Imported glTF nature batching is incomplete: " + required_nature_contract)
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
	if not world_source.contains("marker_root.visible = true") or not world_source.contains("PlotOwnershipOverlay") or not world_source.contains("PlotOwnershipBorders") or not world_source.contains("LandExpansionManager.get_available_expansion_tiles()") or not world_source.contains("func set_expansion_preview_visible(active: bool)") or not world_source.contains("Color(0.12, 0.24, 0.17, 0.25)") or not world_source.contains("Color(0.78, 0.96, 0.72, 0.075)") or not expansion_panel_source.contains("_set_world_expansion_preview(true)") or not expansion_panel_source.contains("_set_world_expansion_preview(false)"):
		push_error("[VisualPresentationSmoke] Owned land must remain subtly brighter and locked land darker in normal play; expansion preview must retain its separate highlights")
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

	# Compatibility/WebGL terrain uses authored, unshaded vertex colours so the palette
	# is not washed out by stacked lighting or the old procedural spatial shader.
	var terrain_material_source := world_source
	for required_terrain_layer in [
		"func _add_terrain_vertex(surface: SurfaceTool, point: Vector3) -> void:",
		"var macro_field := sin(point.x * 0.019 + point.z * 0.015)",
		"var secondary_field := sin(point.x * 0.043 - point.z * 0.037)",
		"var medium_noise := sin(point.x * 0.19 - point.z * 0.16)",
		"var biome_soil_mask := smoothstep(0.58, 0.88, soil_field)",
		"Color(\"#987B5D\")",
		"func _create_natural_ground_material() -> StandardMaterial3D:",
		"material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED",
		"var field_mix := clampf(0.50 + macro_field * 0.43 + secondary_field * 0.07 + medium_noise * 0.035, 0.0, 1.0)",
		"var meadow_sage := Color(\"#89966D\")",
		"var sunlit_straw := Color(\"#B5A071\")",
		"material.vertex_color_use_as_albedo = true",
		"material.albedo_color = Color.WHITE",
		"render_mode unshaded, cull_disabled;",
		"material.roughness = 0.98",
		"func _build_meadow_biome_overlays() -> void:"
	]:
		if not terrain_material_source.contains(required_terrain_layer):
			push_error("[VisualPresentationSmoke] Compatibility-safe colour-accurate vertex-colour meadow is incomplete: " + required_terrain_layer)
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
	if presentation.get_node_or_null("DistantMountainBackdrop") != null:
		push_error("[VisualPresentationSmoke] The starter coastal city must not spawn any mountain backdrop")
		get_tree().quit(1)
		return
	if world_source.contains("DistantMountainBackdrop") or world_source.contains("_build_near_city_rock_outcrops"):
		push_error("[VisualPresentationSmoke] Mountain and near-city rock generation must be fully removed from the world presentation")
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
	var authored_grass_paths: Array[String] = [
		"res://assets/texture/Gras_new.png",
		"res://assets/texture/Grass1.png",
		"res://assets/texture/Grass2.png",
		"res://assets/texture/Grass3.png",
		"res://assets/texture/Grassnew.png",
		"res://assets/texture/Tree1.png",
		"res://assets/texture/Tree2.png",
		"res://assets/texture/Tree3.png",
		"res://assets/texture/Tree4.png",
		"res://assets/texture/active.png",
		"res://assets/texture/deactive.png"
	]
	for texture_path in authored_grass_paths:
		var authored_image := Image.load_from_file(texture_path)
		if authored_image == null or authored_image.is_empty() or authored_image.detect_used_channels() != Image.USED_CHANNELS_RGBA:
			push_error("[VisualPresentationSmoke] Authored ground-cover texture must be a readable RGBA PNG: " + texture_path)
			get_tree().quit(1)
			return
		var found_transparent := false
		var found_visible := false
		var sample_step_x := maxi(1, authored_image.get_width() / 64)
		var sample_step_y := maxi(1, authored_image.get_height() / 64)
		for sample_y in range(0, authored_image.get_height(), sample_step_y):
			for sample_x in range(0, authored_image.get_width(), sample_step_x):
				var alpha := authored_image.get_pixel(sample_x, sample_y).a
				found_transparent = found_transparent or alpha <= 0.01
				found_visible = found_visible or alpha >= 0.99
			if found_transparent and found_visible:
				break
		if not found_transparent or not found_visible:
			push_error("[VisualPresentationSmoke] Ground-cover PNG must contain transparent background and visible texture pixels: " + texture_path)
			get_tree().quit(1)
			return
	# Continuous opaque lawn is the substrate; the transparent ownership
	# PNGs are layered above it so their alpha cannot reveal bare terrain.
	var startup_ready_start := world_visual_source.find("func _ready() -> void:")
	var startup_ready_end := world_visual_source.find("func _yield_startup_frame(")
	var startup_ready_source := ""
	if startup_ready_start >= 0 and startup_ready_end > startup_ready_start:
		startup_ready_source = world_visual_source.substr(startup_ready_start, startup_ready_end - startup_ready_start)
	for parcel_blend_contract in [
		"func _build_plot_ground_texture_layers()",
		'"name": "OwnedActiveGround"',
		'"name": "UnownedDeactiveGround"',
		"const SUBDIVISIONS := 8",
		"var texture_world_span := tile_world_size * 4.0",
		"func _add_parcel_overlay_vertex(",
		"var edge_alpha := smoothstep(0.0, 2.4, edge_distance)",
		"material.vertex_color_use_as_albedo = true"
	]:
		if not world_visual_source.contains(parcel_blend_contract):
			push_error("[VisualPresentationSmoke] Seamless active/deactive parcel texture blending is incomplete: " + parcel_blend_contract)
			get_tree().quit(1)
			return
	if not startup_ready_source.contains("_build_plot_ground_texture_layers()"):
		push_error("[VisualPresentationSmoke] Active/deactive ground PNGs must be built on startup over the continuous lawn")

		get_tree().quit(1)
		return
	if not world_visual_source.contains("var deep_lawn := Color") or not world_visual_source.contains("var shore_blend :="):
		push_error("[VisualPresentationSmoke] Continuous lawn colors and a world-space coastal transition must be present in the terrain vertex material")
		get_tree().quit(1)
		return
	if not world_visual_source.contains("func _build_authored_grass_texture_cover()") or not world_visual_source.contains("func _is_authored_grass_texture_position_allowed("):
		push_error("[VisualPresentationSmoke] The authored meadow foliage textures must be integrated through the quality-scaled world presentation system")
		get_tree().quit(1)
		return
	for texture_name in ["Gras_new.png", "Grass1.png", "Grass2.png", "Grass3.png", "Grassnew.png", "Tree1.png", "Tree2.png", "Tree3.png", "Tree4.png", "active.png", "deactive.png"]:
		if not world_visual_source.contains("res://assets/texture/" + texture_name):
			push_error("[VisualPresentationSmoke] Missing authored ground-cover texture integration: " + texture_name)
			get_tree().quit(1)
			return
	if not world_visual_source.contains("multimesh.instance_count = groups[texture_index].size() * 2") or not world_visual_source.contains("crossed_basis = crossed_basis.scaled") or not world_visual_source.contains("var card_position := position + Vector3(0.0, height_scale * 0.5, 0.0)"):
		push_error("[VisualPresentationSmoke] Upright grass silhouettes must use vertical crossed-card orientations")
		get_tree().quit(1)
		return
	if not world_visual_source.contains("var grass_count := 28800 if quality == \"low\" else (43200 if quality == \"balanced\" else 57600)") or not world_visual_source.contains("var tree_count := 150 if quality == \"low\" else (240 if quality == \"balanced\" else 360)") or not world_visual_source.contains("_is_natural_detail_position_allowed(x, z, 14.0)"):
		push_error("[VisualPresentationSmoke] Authored ground cover must use bounded quality-tier density and the canonical meadow placement exclusions")
		get_tree().quit(1)
		return
	for distribution_contract in [
		"func _populate_authored_vegetation_groups(",
		"var x_min := LandExpansionManager.TERRAIN_LEFT + 2.0",
		"var x_max := LandExpansionManager.COASTLINE_BASE_X + 18.0",
		"var z_min := -LandExpansionManager.TERRAIN_HALF_DEPTH + 2.0",
		"var z_max := LandExpansionManager.TERRAIN_HALF_DEPTH - 2.0",
		"var candidate_budget := maxi(target_total * 5, 1)",
		"var eligible_positions: Array[Vector2] = []",
		"NaturalTerrain is a flat mesh at y=0",
		"var sample_index := mini(",
		"float(eligible_positions.size()) / float(placed)",
		"Vector3(x, 0.015, z)",
		"var spacing := sqrt((x_span * z_span) / float(candidate_budget))",
		"var x_step := x_span / float(columns)",
		"var x := x_min + (float(column) + 0.5) * x_step",
		"var z_step := z_span / float(rows)",
		"var z := z_min + (float(row) + 0.5) * z_step",
		"rng.randf_range(-x_step * 0.28, x_step * 0.28)",
		"rng.randf_range(-z_step * 0.28, z_step * 0.28)",
		"_populate_authored_vegetation_groups(groups, 0, 5, grass_count, false, rng)",
		"_populate_authored_vegetation_groups(groups, 5, 4, tree_count, true, rng)"
	]:
		if not world_visual_source.contains(distribution_contract):
			push_error("[VisualPresentationSmoke] Authored vegetation must use bounded jittered-strata placement: " + distribution_contract)
			get_tree().quit(1)
			return
	if presentation._is_authored_grass_texture_position_allowed(0.0, 0.0):
		push_error("[VisualPresentationSmoke] Authored ground cover must leave the starter city clear")
		get_tree().quit(1)
		return
	var creek_clearance_x := 36.0 + sin(0.0) * 2.0
	if presentation._is_authored_grass_texture_position_allowed(creek_clearance_x, 0.0):
		push_error("[VisualPresentationSmoke] Authored ground cover must leave the creek corridor clear")
		get_tree().quit(1)
		return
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
	presentation.call("_build_sandy_beach")
	var sandy_beach := presentation.get_node_or_null("ContinuousSandyBeach") as MeshInstance3D
	if sandy_beach == null or sandy_beach.mesh == null or sandy_beach.mesh.get_surface_count() == 0:
		push_error("[VisualPresentationSmoke] A continuous visible sandy beach mesh must cover the full coastline")
	presentation.call("_build_shoreline_foam")
	if presentation.get_node_or_null("PacificShoreFoam") == null:
		push_error("[VisualPresentationSmoke] The beach must have a visible irregular surf/foam edge")
		main_instance.free()
		get_tree().quit(1)
		return
	if WorldPresentationScript.COASTAL_GREEN_PALETTE.size() < 5 or WorldPresentationScript.COASTAL_GREEN_PALETTE[0].g <= WorldPresentationScript.COASTAL_GREEN_PALETTE[0].r:
		push_error("[VisualPresentationSmoke] Starter coastal terrain must use a lush Pacific urban-green palette")
		main_instance.free()
		get_tree().quit(1)
		return
	main_instance.free()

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
	print("[VisualPresentationSmoke] PASS: coastal city without mountain backdrop, shoreline continuity, clustered canopy geometry, tree batching and beach detail")
	tree_batch.free()
	presentation.free()
	get_tree().quit(0)
