extends Node

const WorldPresentationScript = preload("res://scripts/world/WorldPresentation.gd")
const RoadSystemV3Script = preload("res://scripts/roads_v3/RoadSystemV3.gd")
const RoadMeshGeneratorV3Script = preload("res://scripts/roads_v3/geometry/RoadMeshGeneratorV3.gd")
const RoadGeometryV3Script = preload("res://scripts/roads_v3/geometry/RoadGeometryV3.gd")
const RoadDetailMeshGeneratorV3Script = preload("res://scripts/roads_v3/geometry/RoadDetailMeshGeneratorV3.gd")
const HighwayTrafficVisualScript = preload("res://scripts/world/HighwayTrafficVisual.gd")


func _ready() -> void:
	var presentation := WorldPresentationScript.new()
	add_child(presentation)

	var highway_traffic := HighwayTrafficVisualScript.new()
	add_child(highway_traffic)
	if highway_traffic.get_vehicle_count() != 28:
		push_error("[VisualPresentationSmoke] Seven-lane motorway must spawn four moving vehicles per lane")
		get_tree().quit(1)
		return
	var traffic_start := highway_traffic.get_vehicle_position(0)
	var traffic_lane := highway_traffic.get_vehicle_lane(0)
	if float(traffic_lane.get("speed", 0.0)) < 18.0 or float(traffic_lane.get("speed", 0.0)) > 32.0 or int(traffic_lane.get("direction", 0)) == 0:
		push_error("[VisualPresentationSmoke] Highway vehicles must have a defined direction and safe adaptive speed")
		get_tree().quit(1)
		return
	highway_traffic._process(1.0)
	if highway_traffic.get_vehicle_position(0).distance_to(traffic_start) < 1.7:
		push_error("[VisualPresentationSmoke] Highway vehicles must advance along their motorway lanes")
		get_tree().quit(1)
		return
	highway_traffic.free()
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
	var shrub_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if not shrub_source.contains("_build_shrubland_detail()") or not shrub_source.contains("CoastalMeadowShrubClusters"):
		push_error("[VisualPresentationSmoke] Natural meadow must include the batched coastal shrubland layer")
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
	if not is_equal_approx(natural_terrain_ao, 1.0):
		push_error("[VisualPresentationSmoke] Flat golf-course terrain must not apply cavity or slope darkening")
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
	if absf(outer_meadow_height) > 0.001:
		push_error("[VisualPresentationSmoke] Golf-course terrain must remain level outside the starter plots; sampled height=%s" % outer_meadow_height)
		get_tree().quit(1)
		return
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
	for required_foliage_integration in [
		"StylizedFoliageSystemScript",
		"foliage_system.configure_tree_positions(positions, 2026, bark_material.albedo_texture, _is_low_graphics())",
		"TreeRootBases"
	]:
		if not world_source.contains(required_foliage_integration):
			push_error("[VisualPresentationSmoke] Stylized foliage integration is incomplete: " + required_foliage_integration)
			get_tree().quit(1)
			return
	var trunk_foliage_source := FileAccess.get_file_as_string("res://scripts/world/StylizedFoliageSystem.gd")
	for required_trunk_contract in [
		"func _build_chunk_trunks(",
		"_trunk_material.albedo_texture = bark_texture",
		"func _get_tree_crown_height(species_id: int, stable_random: float) -> float:",
		"trunks.set_instance_transform("
	]:
		if not trunk_foliage_source.contains(required_trunk_contract):
			push_error("[VisualPresentationSmoke] Crown-aligned batched tree trunks are incomplete: " + required_trunk_contract)
			get_tree().quit(1)
			return

	var road_source := FileAccess.get_file_as_string("res://scripts/roads_v3/RoadSystemV3.gd")
	var road_runtime_source := FileAccess.get_file_as_string("res://scripts/roads_v3/RoadNetworkRuntimeV3.gd")
	var road_mesh_source := FileAccess.get_file_as_string("res://scripts/roads_v3/geometry/RoadMeshGeneratorV3.gd")
	var road_detail_source := FileAccess.get_file_as_string("res://scripts/roads_v3/geometry/RoadDetailMeshGeneratorV3.gd")
	var road_junction_source := FileAccess.get_file_as_string("res://scripts/roads_v3/geometry/RoadJunctionMeshGeneratorV4.gd")
	if presentation._is_build_overlay_active():
		push_error("[VisualPresentationSmoke] The placement grid must be hidden during normal city viewing")
		get_tree().quit(1)
		return
	if not road_runtime_source.contains("func _build_path_render_meshes(source_graph: RoadGraphV3) -> Variant:") or not road_runtime_source.contains("func _commit_candidate(") or not road_mesh_source.contains("func build_surface(") or not road_detail_source.contains("func build_shoulder_surfaces(") or not road_detail_source.contains("func build_edge_markings(") or not road_junction_source.contains("static func build_junction_surface("):
		push_error("[VisualPresentationSmoke] Road V3 runtime must generate staged asphalt, shoulders, edge markings and Road V4 junction meshes from graph paths")
		get_tree().quit(1)
		return
	if not world_source.contains("grid_instance.visible = _is_build_overlay_active()") or not road_runtime_source.contains("signal road_mode_changed(active: bool)"):
		push_error("[VisualPresentationSmoke] Build grid visibility must follow building placement and road editing modes")
		get_tree().quit(1)
		return
	var tutorial_source := FileAccess.get_file_as_string("res://scripts/ui/TutorialGuide.gd")
	if not tutorial_source.contains("_build_coach_toggle_button()") or not tutorial_source.contains("_dismissed = true") or not tutorial_source.contains("_panel.hide()") or not tutorial_source.contains("func _toggle_guide_panel()"):
		push_error("[VisualPresentationSmoke] City Coach must not obscure the opening city view and must remain accessible from a compact toggle")
		get_tree().quit(1)
		return
	var expansion_panel_source := FileAccess.get_file_as_string("res://scripts/ui/LandExpansionPanel.gd")
	if not world_source.contains("marker_root.visible = _expansion_preview_active") or not world_source.contains("PlotOwnershipOverlay") or not world_source.contains("PlotOwnershipBorders") or not world_source.contains("LandExpansionManager.get_available_expansion_tiles()") or not world_source.contains("func set_expansion_preview_visible(active: bool)") or not expansion_panel_source.contains("_set_world_expansion_preview(true)") or not expansion_panel_source.contains("_set_world_expansion_preview(false)"):
		push_error("[VisualPresentationSmoke] Expansion plot outlines must stay hidden during normal play and appear only while the land-expansion panel is open")
		get_tree().quit(1)
		return
	if not expansion_panel_source.contains('Icons.make_item_icon("special"') or not expansion_panel_source.contains("ExpansionItemInventory") or not expansion_panel_source.contains("ExpansionPlotCard_"):
		push_error("[VisualPresentationSmoke] Land expansion selection must show distinct item PNGs and per-plot quantities")
		get_tree().quit(1)
		return
	# The interchange has four distinct directional ramps. Eastbound ramps
	# use guarded at-grade throats; westbound ramps pass over the opposite flow.
	var road_system := RoadSystemV3Script.new()
	road_system.set_render_scene_nodes_enabled(false)
	add_child(road_system)
	if not road_system.initialize_gateway():
		push_error("[VisualPresentationSmoke] Road V3 must initialize the permanent four-ramp interchange")
		get_tree().quit(1)
		return
	presentation._road_system_cache = road_system
	var east_clearance_gaps := presentation._get_highway_clearance_gaps(1.0)
	var west_clearance_gaps := presentation._get_highway_clearance_gaps(-1.0)
	if east_clearance_gaps.size() != 2 or west_clearance_gaps.size() != 1:
		push_error("[VisualPresentationSmoke] The interchange must open two eastbound throats and one westbound exit throat only")
		get_tree().quit(1)
		return
	var scene_road_system := road_system
	var world_ready_start := world_source.find("func _ready() -> void:")
	var highway_build_start := world_source.find("func _build_coastal_highway()")
	var road_init_position := world_source.find("_road_system_cache.initialize_gateway()", world_ready_start)
	if world_ready_start < 0 or highway_build_start < 0 or road_init_position < world_ready_start or road_init_position > highway_build_start:
		push_error("[VisualPresentationSmoke] Road V3 must initialize before highway guardrails and ramps are instantiated")
		get_tree().quit(1)
		return
	if presentation._get_highway_segment_specs(WorldPresentationScript.HIGHWAY_LENGTH).size() != 5:
		push_error("[VisualPresentationSmoke] Rendered guardrail segments must contain the two eastbound openings and one westbound exit opening")
		get_tree().quit(1)
		return
	var city_facing_rail_x := WorldPresentationScript.HIGHWAY_CENTER_X + WorldPresentationScript.HIGHWAY_EASTBOUND_OUTER_RAIL_OFFSET
	for ramp_id in [RoadSystemV3Script.EASTBOUND_ENTRY_RAMP_ID, RoadSystemV3Script.EASTBOUND_EXIT_RAMP_ID]:
		var crossing_z := presentation._get_ramp_guardrail_crossing_z(scene_road_system, ramp_id, city_facing_rail_x)
		var opening_found := false
		for gap in east_clearance_gaps:
			if absf((gap.x + gap.y) * 0.5 - crossing_z) <= 0.001 and gap.y - gap.x >= 19.9:
				opening_found = true
				break
		if not is_finite(crossing_z) or not opening_found:
			push_error("[VisualPresentationSmoke] Guardrail opening must align with the actual ramp/rail intersection: " + ramp_id)
			get_tree().quit(1)
			return
	var west_outer_rail_x := WorldPresentationScript.HIGHWAY_CENTER_X - WorldPresentationScript.HIGHWAY_WESTBOUND_OUTER_RAIL_OFFSET
	var west_exit_crossing_z := presentation._get_ramp_guardrail_crossing_z(scene_road_system, RoadSystemV3Script.WESTBOUND_EXIT_RAMP_ID, west_outer_rail_x)
	var west_exit_gap: Vector2 = west_clearance_gaps[0]
	if not is_finite(west_exit_crossing_z) or absf((west_exit_gap.x + west_exit_gap.y) * 0.5 - west_exit_crossing_z) > 0.001 or west_exit_gap.y - west_exit_gap.x < 19.9:
		push_error("[VisualPresentationSmoke] Westbound exit guardrail opening must align with the actual flyover divergence")
		get_tree().quit(1)
		return
	var west_entry_crossing_z := presentation._get_ramp_guardrail_crossing_z(scene_road_system, RoadSystemV3Script.WESTBOUND_ENTRY_RAMP_ID, west_outer_rail_x)
	if not is_finite(west_entry_crossing_z) or absf((west_exit_gap.x + west_exit_gap.y) * 0.5 - west_entry_crossing_z) < 20.0:
		push_error("[VisualPresentationSmoke] Westbound entry flyover must pass above the outer rail without reusing the exit throat")
		get_tree().quit(1)
		return
	var connector_bounds: Vector2 = presentation._get_highway_connector_bounds()
	var east_carriageway_outer_edge := WorldPresentationScript.HIGHWAY_EASTBOUND_X + WorldPresentationScript.HIGHWAY_EASTBOUND_WIDTH * 0.5
	if connector_bounds.x > east_carriageway_outer_edge - 0.15 or connector_bounds.x < east_carriageway_outer_edge - 0.25 or connector_bounds.y <= connector_bounds.x:
		push_error("[VisualPresentationSmoke] Gateway throat must remain aligned to the city-facing edge of the eastbound carriageway")
		get_tree().quit(1)
		return
	var gateway_points: PackedVector3Array = road_system._get_gateway_points()
	var gateway_widths: PackedFloat32Array = road_system._get_gateway_widths()
	if gateway_points.size() != 2 or gateway_widths.size() != 2 or not is_equal_approx(gateway_widths[0], 8.0) or not is_equal_approx(gateway_widths[1], 8.0):
		push_error("[VisualPresentationSmoke] Gateway must remain a constant-width two-lane city collector")
		get_tree().quit(1)
		return
	var starter_access: Dictionary = road_system.graph.get_path(RoadSystemV3Script.STARTER_ACCESS_PATH_ID)
	var starter_points: PackedVector3Array = starter_access.get("points", PackedVector3Array())
	var starter_widths: PackedFloat32Array = starter_access.get("widths", PackedFloat32Array())
	if starter_points.size() != 2 or starter_points[0].distance_to(gateway_points[-1]) > 0.001 or not is_equal_approx(starter_widths[0], gateway_widths[-1]) or not is_equal_approx(starter_widths[-1], 1.16):
		push_error("[VisualPresentationSmoke] City street must join the two-lane gateway continuously and taper to the starter street")
		get_tree().quit(1)
		return
	var required_highway_paths := [
		RoadSystemV3Script.HIGHWAY_EASTBOUND_PATH_ID,
		RoadSystemV3Script.HIGHWAY_WESTBOUND_PATH_ID,
		RoadSystemV3Script.GATEWAY_PATH_ID,
		RoadSystemV3Script.STARTER_ACCESS_PATH_ID
	]
	for path_id in required_highway_paths:
		if road_system.graph.get_path(path_id).is_empty() or not road_system.should_render_path(path_id):
			push_error("[VisualPresentationSmoke] Permanent Road V3 path is missing or hidden: " + path_id)
			get_tree().quit(1)
			return
	var required_ramps := [
		RoadSystemV3Script.EASTBOUND_ENTRY_RAMP_ID,
		RoadSystemV3Script.EASTBOUND_EXIT_RAMP_ID,
		RoadSystemV3Script.WESTBOUND_ENTRY_RAMP_ID,
		RoadSystemV3Script.WESTBOUND_EXIT_RAMP_ID
	]
	for ramp_id in required_ramps:
		var ramp: Dictionary = road_system.graph.get_path(ramp_id)
		var points: PackedVector3Array = ramp.get("points", PackedVector3Array())
		if points.size() != 17 or ramp.get("widths", PackedFloat32Array()).size() != 17 or not road_system.should_render_path(ramp_id) or not road_system.is_path_gateway_connected(ramp_id):
			push_error("[VisualPresentationSmoke] Directional ramp must be a smooth sampled, rendered, gateway-connected route: " + ramp_id)
			get_tree().quit(1)
			return
		for point_index in range(1, points.size()):
			if points[point_index - 1].distance_to(points[point_index]) < 0.05:
				push_error("[VisualPresentationSmoke] Ramp curve contains a degenerate segment: " + ramp_id)
				get_tree().quit(1)
				return
		if not is_equal_approx(road_system.get_path_shoulder_width(ramp_id), 0.65):
			push_error("[VisualPresentationSmoke] Ramp shoulders must use the dedicated ramp road class")
			get_tree().quit(1)
			return
		if road_system.should_render_center_dashes(ramp_id) or not road_system.should_render_direction_arrows(ramp_id):
			push_error("[VisualPresentationSmoke] Single-lane ramps must keep directional arrows and omit a false center divider")
			get_tree().quit(1)
			return
	for elevated_ramp_id in [RoadSystemV3Script.WESTBOUND_ENTRY_RAMP_ID, RoadSystemV3Script.WESTBOUND_EXIT_RAMP_ID]:
		var elevated_path: Dictionary = road_system.graph.get_path(elevated_ramp_id)
		var elevated_points: PackedVector3Array = elevated_path.get("points", PackedVector3Array())
		var crossing_clearance := 0.0
		var maximum_grade_percent := 0.0
		var minimum_loop_x := INF
		for point in elevated_points:
			minimum_loop_x = minf(minimum_loop_x, point.x)
		if minimum_loop_x > -95.0:
			push_error("[VisualPresentationSmoke] Westbound flyover must include the broad outer loop that creates a controlled vertical approach: " + elevated_ramp_id)
			get_tree().quit(1)
			return
		for point_index in range(1, elevated_points.size()):
			var first: Vector3 = elevated_points[point_index - 1]
			var second: Vector3 = elevated_points[point_index]
			var horizontal_length := Vector2(second.x - first.x, second.z - first.z).length()
			if horizontal_length > 0.001:
				maximum_grade_percent = maxf(maximum_grade_percent, absf(second.y - first.y) / horizontal_length * 100.0)
			if (first.x - RoadSystemV3Script.HIGHWAY_EASTBOUND_X) * (second.x - RoadSystemV3Script.HIGHWAY_EASTBOUND_X) > 0.0:
				continue
			var dx := second.x - first.x
			if absf(dx) < 0.0001:
				continue
			var weight := clampf((RoadSystemV3Script.HIGHWAY_EASTBOUND_X - first.x) / dx, 0.0, 1.0)
			crossing_clearance = lerpf(first.y, second.y, weight)
		if crossing_clearance < 5.5:
			push_error("[VisualPresentationSmoke] Westbound flyover must maintain at least 5.5 m road-surface clearance above eastbound traffic: " + elevated_ramp_id)
			get_tree().quit(1)
			return
		if maximum_grade_percent > 7.5:
			push_error("[VisualPresentationSmoke] Flyover ramp grade must stay below 7.5 percent: " + elevated_ramp_id)
			get_tree().quit(1)
			return
	var eastbound_ramps_are_at_grade := true
	for at_grade_ramp_id in [RoadSystemV3Script.EASTBOUND_ENTRY_RAMP_ID, RoadSystemV3Script.EASTBOUND_EXIT_RAMP_ID]:
		var at_grade_path: Dictionary = road_system.graph.get_path(at_grade_ramp_id)
		for point in at_grade_path.get("points", PackedVector3Array()):
			if point.y > 0.25:
				eastbound_ramps_are_at_grade = false
	if not eastbound_ramps_are_at_grade:
		push_error("[VisualPresentationSmoke] Eastbound ramps must remain at motorway surface level")
		get_tree().quit(1)
		return
	if not road_system.graph.get_path(RoadSystemV3Script.HIGHWAY_CONNECTOR_STUB_PATH_ID).is_empty():
		push_error("[VisualPresentationSmoke] The obsolete direct connector stub must not be generated")
		get_tree().quit(1)
		return
	var directional_routes: Dictionary = road_system.get_directional_traffic_routes()
	if directional_routes.size() != 6:
		push_error("[VisualPresentationSmoke] Road V3 must expose two through routes and four city entry/exit routes")
		get_tree().quit(1)
		return
	var expected_route_contracts := {
		"eastbound_through": [1, "through", "motorway"],
		"westbound_through": [-1, "through", "motorway"],
		"eastbound_city_entry": [1, "entry", "city"],
		"eastbound_city_exit": [1, "exit", "motorway"],
		"westbound_city_entry": [-1, "entry", "city"],
		"westbound_city_exit": [-1, "exit", "motorway"]
	}
	for route_id in expected_route_contracts:
		if not directional_routes.has(route_id):
			push_error("[VisualPresentationSmoke] Directional route is missing: " + route_id)
			get_tree().quit(1)
			return
		var route: Dictionary = directional_routes[route_id]
		var expected: Array = expected_route_contracts[route_id]
		if route.get("points", PackedVector3Array()).size() < 2 or int(route.get("direction", 0)) != int(expected[0]) or str(route.get("kind", "")) != str(expected[1]) or str(route.get("source", "")) != str(expected[2]):
			push_error("[VisualPresentationSmoke] Directional route has invalid geometry or source/sink metadata: " + route_id)
			get_tree().quit(1)
			return
	var expected_road_mesh_count := 0
	for path_id in road_system.graph.get_path_ids():
		if road_system.should_render_path(path_id):
			expected_road_mesh_count += 1
	if road_system.get_generated_path_mesh_count() != expected_road_mesh_count:
		push_error("[VisualPresentationSmoke] Road V3 must generate one asphalt mesh for every visible highway and connector path")
		get_tree().quit(1)
		return
	var gateway_markings_start := world_source.find("func _build_highway_access_markings()")
	var gateway_markings_end := world_source.find("func _build_highway_city_connector()", gateway_markings_start)
	var gateway_markings_source := world_source.substr(gateway_markings_start, gateway_markings_end - gateway_markings_start)
	if not gateway_markings_source.contains("for offset in [-0.09, 0.09]") or not gateway_markings_source.contains("#F2C84B"):
		push_error("[VisualPresentationSmoke] The two-way city connector must retain its double-yellow centre separator")
		get_tree().quit(1)
		return
	if not is_equal_approx(road_system.get_path_shoulder_width(RoadSystemV3Script.HIGHWAY_EASTBOUND_PATH_ID), 1.8) or not is_equal_approx(road_system.get_path_shoulder_width(RoadSystemV3Script.GATEWAY_PATH_ID), 0.55):
		push_error("[VisualPresentationSmoke] Highway and Gateway shoulder widths must follow their road class")
		get_tree().quit(1)
		return
	var highway_body := world_source.substr(world_source.find("func _build_coastal_highway()"), world_source.find("func _get_highway_clearance_gaps") - world_source.find("func _build_coastal_highway()"))
	for required_infrastructure in [
		"_add_highway_lane_dashes()",
		"HighwayConcreteMedian",
		"HighwayGuardrails",
		"HighwayGuardrailPosts",
		"_build_highway_access_markings()",
		"_build_highway_city_connector()",
		"_build_highway_ramp_supports()",
		"_build_highway_signage()",
		"_build_highway_reflectors()"
	]:
		if not highway_body.contains(required_infrastructure):
			push_error("[VisualPresentationSmoke] Non-asphalt motorway infrastructure is missing: " + required_infrastructure)
			get_tree().quit(1)
			return
	if highway_body.contains("HighwayCarriageway") or highway_body.contains("_create_highway_surface_mesh") or highway_body.contains("HighwayShoulder"):
		push_error("[VisualPresentationSmoke] WorldPresentation must not duplicate Road V3 highway asphalt or shoulder geometry")
		get_tree().quit(1)
		return
	if not road_runtime_source.contains("RoadSurfaceMaterialScript.create_asphalt_material()") or not road_runtime_source.contains("DetailGenerator.build_shoulder_surfaces"):
		push_error("[VisualPresentationSmoke] Road V3 must use the shared local asphalt maps and generate shoulder ribbons")
		get_tree().quit(1)
		return
	road_system.free()
	for required_city_road_route in [
		"func place_road_path(path_cells: Array[Vector2i]) -> bool:",
		"func upgrade_road(cell: Vector2i) -> bool:",
		"func remove_road(cell: Vector2i) -> bool:",
		"func get_disconnected_building_count_if_removed(cell: Vector2i) -> int:",
		"func get_road_cell_equivalent_count() -> int:"
	]:
		if not road_source.contains(required_city_road_route):
			push_error("[VisualPresentationSmoke] City-road placement, upgrade, demolition or access contract is missing: " + required_city_road_route)
			get_tree().quit(1)
			return
	# Curved-road geometry still uses the shared Road V3 centreline and mesh generator.
	var ramp_probe_points := PackedVector3Array([Vector3(0.0, 0.2, 0.0), Vector3(4.0, 0.2, 2.0), Vector3(8.0, 0.2, 0.0)])
	var ramp_probe_widths := PackedFloat32Array([3.0, 3.5, 4.0])
	var ramp_probe_mesh: ArrayMesh = RoadMeshGeneratorV3Script.build_surface(ramp_probe_points, ramp_probe_widths)
	var ramp_probe_frames: Array[Dictionary] = RoadGeometryV3Script.build_join_frames(ramp_probe_points, ramp_probe_widths)
	if ramp_probe_mesh == null or ramp_probe_mesh.get_surface_count() != 1 or ramp_probe_mesh.get_aabb().size.x < 8.0 or ramp_probe_mesh.get_aabb().size.z < 3.0 or ramp_probe_frames.size() != ramp_probe_points.size():
		push_error("[VisualPresentationSmoke] Road V3 curved ramp mesh must preserve its full-width centreline and join frames")
		get_tree().quit(1)
		return
	var ramp_detail_shoulders := RoadDetailMeshGeneratorV3Script.build_shoulder_surfaces(ramp_probe_points, ramp_probe_widths, 0.8)
	var ramp_detail_markings := RoadDetailMeshGeneratorV3Script.build_edge_markings(ramp_probe_points, ramp_probe_widths)
	if ramp_detail_shoulders.size() != 2 or ramp_detail_markings.size() != 2:
		push_error("[VisualPresentationSmoke] Road V3 ramps must generate paired shoulders and edge markings")
		get_tree().quit(1)
		return
	if not road_runtime_source.contains("RoadSurfaceMaterialScript.create_asphalt_material()") or not road_runtime_source.contains("DetailGenerator.build_shoulder_surfaces"):
		push_error("[VisualPresentationSmoke] Road V3 must use shared local asphalt material and shoulder ribbons")
		get_tree().quit(1)
		return
	var bootstrap_source := FileAccess.get_file_as_string("res://scripts/GameBootstrap.gd")
	if bootstrap_source.contains('status.text = "WORLD:'):
		push_error("[VisualPresentationSmoke] World-render diagnostics must stay out of the player-facing HUD status label")
		get_tree().quit(1)
		return
	# Compatibility/WebGL terrain uses authored, unshaded vertex colours so the palette
	# is not washed out by stacked lighting or the old procedural spatial shader.
	var terrain_material_source := world_source
	for required_terrain_layer in [
		"func _add_terrain_vertex(surface: SurfaceTool, point: Vector3) -> void:",
		"var broad := sin(point.x * 0.012 + point.z * 0.009)",
		"var fine := sin(point.x * 0.19 + point.z * 0.17)",
		"Color(\"#54864A\")",
		"Color(\"#6F9D58\")",
		"func _coastline(z: float) -> float:",
		"func _create_natural_ground_material() -> StandardMaterial3D:",
		"material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED",
		"var turf := Color(\"#54864A\").lerp(Color(\"#6F9D58\"),",
		"func _terrain_vertex_ao(_x: float, _z: float) -> float:",
		"func _terrain_height(_x: float, _z: float) -> float:",
		"return 0.0",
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
	if world_source.contains("cdn.meshy.ai") or road_source.contains("cdn.meshy.ai") or road_runtime_source.contains("cdn.meshy.ai") or world_source.contains("HTTPRequest") or road_source.contains("HTTPRequest") or road_runtime_source.contains("HTTPRequest"):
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
	var graphics_quality_source := FileAccess.get_file_as_string("res://scripts/autoload/GraphicsSettingsManager.gd")
	var low_mobile_preset := GraphicsSettingsManager.get_quality_preset("low")
	if int(low_mobile_preset.get("terrain_divisions", 999)) > 96 or int(low_mobile_preset.get("grass_instances", 999)) != 0 or int(low_mobile_preset.get("shrub_clusters", 999)) != 0 or float(low_mobile_preset.get("tree_density", 1.0)) != 0.0 or float(low_mobile_preset.get("camera_pan_sensitivity", 1.0)) > 0.70:
		push_error("[VisualPresentationSmoke] Entry-level mobile preset must remove ground-cover and minimize terrain tessellation")
		get_tree().quit(1)
		return
	var ready_block_start := world_visual_source.find("func _ready() -> void:")
	var ready_block_end := world_visual_source.find("\nfunc ", ready_block_start + 1)
	var runtime_world_setup := world_visual_source.substr(ready_block_start, ready_block_end - ready_block_start)
	if runtime_world_setup.contains("_build_tree_belts()") or runtime_world_setup.contains("_build_grass_detail()") or runtime_world_setup.contains("_build_shrubland_detail()"):
		push_error("[VisualPresentationSmoke] Decorative tree and ground-cover batches must not be instantiated in the playable world")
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
	var city_camera := main_instance.get_node_or_null("CameraRig/Camera3D") as Camera3D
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
	if not camera_source.contains("camera.fov = 62.0") or not camera_source.contains("global_position = Vector3(25.0, 0.0, 0.0)") or not camera_source.contains("rotation_degrees = Vector3(0.0, -45.0, 0.0)"):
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
