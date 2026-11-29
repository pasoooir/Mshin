extends Node

const WorldPresentationScript = preload("res://scripts/world/WorldPresentation.gd")
const RoadSystemV3Script = preload("res://scripts/roads_v3/RoadSystemV3.gd")


func _ready() -> void:
	var presentation := WorldPresentationScript.new()
	add_child(presentation)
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
	if not world_source.contains("grid_instance.visible = _is_build_overlay_active()") or not road_source.contains("signal road_mode_changed(active: bool)"):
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
	# The gateway connector must stay on the city-facing side of the motorway.
	# The westbound guardrail and central median remain continuous; only the
	# east-side connector throat and two ramp portals are opened.
	var east_clearance_gaps := presentation._get_highway_clearance_gaps(1.0)
	var west_clearance_gaps := presentation._get_highway_clearance_gaps(-1.0)
	if east_clearance_gaps.size() != 3 or not west_clearance_gaps.is_empty():
		push_error("[VisualPresentationSmoke] Only the city-facing guardrail may open for the connector and two slip ramps")
		get_tree().quit(1)
		return
	if presentation._is_highway_clearance_gap(-1.0, 0.0) or not presentation._is_highway_clearance_gap(1.0, 0.0):
		push_error("[VisualPresentationSmoke] The central gateway throat must not cut through the westbound guardrail")
		get_tree().quit(1)
		return
	var connector_bounds: Vector2 = presentation._get_highway_connector_bounds()
	var east_carriageway_outer_edge := WorldPresentationScript.HIGHWAY_CENTER_X + WorldPresentationScript.HIGHWAY_CARRIAGEWAY_OFFSET + WorldPresentationScript.HIGHWAY_CARRIAGEWAY_WIDTH * 0.5
	if connector_bounds.x > east_carriageway_outer_edge - 0.15 or connector_bounds.x < east_carriageway_outer_edge - 0.25 or connector_bounds.y <= connector_bounds.x or connector_bounds.y - connector_bounds.x > 30.0:
		push_error("[VisualPresentationSmoke] City connector must begin at the east carriageway edge and must not cross the motorway")
		get_tree().quit(1)
		return
	var ramp_specs: Array[Dictionary] = presentation._get_highway_ramp_specs()
	var carriageway_outer_edge := WorldPresentationScript.HIGHWAY_CENTER_X + WorldPresentationScript.HIGHWAY_CARRIAGEWAY_OFFSET + WorldPresentationScript.HIGHWAY_CARRIAGEWAY_WIDTH * 0.5
	for ramp_spec in ramp_specs:
		var ramp_points: Array[Vector3] = ramp_spec["points"]
		var ramp_widths: Array[float] = ramp_spec["widths"]
		if ramp_points.size() != 7 or ramp_widths.size() != ramp_points.size():
			push_error("[VisualPresentationSmoke] Each motorway slip ramp must retain a smooth seven-point tapered path")
			get_tree().quit(1)
			return
		if ramp_points[0].x > carriageway_outer_edge - 0.15 or ramp_points[0].x < carriageway_outer_edge - 0.25:
			push_error("[VisualPresentationSmoke] Slip ramp must overlap the east carriageway edge by 15-25 cm to prevent a visible pavement seam")
			get_tree().quit(1)
			return
		var guardrail_x := WorldPresentationScript.HIGHWAY_CENTER_X + 13.35
		var portal_t := (guardrail_x - ramp_points[0].x) / (ramp_points[1].x - ramp_points[0].x)
		var portal_z := lerpf(ramp_points[0].z, ramp_points[1].z, portal_t)
		if not presentation._is_highway_clearance_gap(1.0, portal_z):
			push_error("[VisualPresentationSmoke] Slip ramp centreline must pass through its matching guardrail portal")
			get_tree().quit(1)
			return
		var portal_gap_width := 0.0
		for portal_gap in presentation._get_highway_clearance_gaps(1.0):
			if portal_z >= portal_gap.x and portal_z <= portal_gap.y:
				portal_gap_width = portal_gap.y - portal_gap.x
		if (portal_gap_width < 6.8 and not is_equal_approx(portal_gap_width, 6.8)) or ramp_widths[0] < 5.5 or ramp_widths[1] < 5.5 or ramp_widths[-1] < 3.8 or ramp_widths[-1] > 4.2:
			push_error("[VisualPresentationSmoke] Slip ramp must retain a 5.5 m motorway throat, taper to a 4 m city lane and fit its 6.8 m guardrail portal")
			get_tree().quit(1)
			return
		if absf(ramp_points[-1].x - (-16.32)) > 0.02 or absf(absf(ramp_points[-1].z) - 2.0) > 0.05:
			push_error("[VisualPresentationSmoke] Slip ramp terminal centreline must align with its half-width city connector lane")
			get_tree().quit(1)
			return
	var road_system := RoadSystemV3Script.new()
	road_system.set_render_scene_nodes_enabled(false)
	if not road_system.initialize_gateway():
		push_error("[VisualPresentationSmoke] Road V3 must initialize the permanent highway and ramp graph")
		get_tree().quit(1)
		return
	var required_highway_paths := [
		RoadSystemV3Script.HIGHWAY_EASTBOUND_PATH_ID,
		RoadSystemV3Script.HIGHWAY_WESTBOUND_PATH_ID,
		RoadSystemV3Script.HIGHWAY_CONNECTOR_STUB_PATH_ID,
		RoadSystemV3Script.GATEWAY_PATH_ID,
		RoadSystemV3Script.STARTER_ACCESS_PATH_ID,
		RoadSystemV3Script.HIGHWAY_RAMP_PREFIX + "highway_ramp_entry",
		RoadSystemV3Script.HIGHWAY_RAMP_PREFIX + "highway_ramp_exit",
		RoadSystemV3Script.RAMP_START_STUB_PREFIX + "highway_ramp_entry",
		RoadSystemV3Script.RAMP_END_STUB_PREFIX + "highway_ramp_entry",
		RoadSystemV3Script.RAMP_START_STUB_PREFIX + "highway_ramp_exit",
		RoadSystemV3Script.RAMP_END_STUB_PREFIX + "highway_ramp_exit"
	]
	for path_id in required_highway_paths:
		if road_system.graph.get_path(path_id).is_empty():
			push_error("[VisualPresentationSmoke] Permanent highway path is missing from Road V3: " + path_id)
			get_tree().quit(1)
			return
		if not road_system.should_render_path(path_id):
			push_error("[VisualPresentationSmoke] Permanent highway path is not rendered by Road V3: " + path_id)
			get_tree().quit(1)
			return
	if not road_system.should_render_path(RoadSystemV3Script.HIGHWAY_EASTBOUND_PATH_ID) or not road_system.should_render_path(RoadSystemV3Script.HIGHWAY_WESTBOUND_PATH_ID):
		push_error("[VisualPresentationSmoke] Both divided-highway carriageways must be rendered by Road V3")
		get_tree().quit(1)
		return
	var expected_road_mesh_count := 0
	for path_id in road_system.graph.get_path_ids():
		if road_system.should_render_path(path_id):
			expected_road_mesh_count += 1
	if road_system.get_generated_path_mesh_count() != expected_road_mesh_count:
		push_error("[VisualPresentationSmoke] Road V3 must generate one asphalt mesh for every visible highway, ramp and connector path")
		get_tree().quit(1)
		return
	if not is_equal_approx(road_system.get_path_shoulder_width(RoadSystemV3Script.HIGHWAY_EASTBOUND_PATH_ID), 1.8) or not is_equal_approx(road_system.get_path_shoulder_width(RoadSystemV3Script.GATEWAY_PATH_ID), 0.55):
		push_error("[VisualPresentationSmoke] Highway and Gateway shoulder widths must follow their road class")
		get_tree().quit(1)
		return
	var world_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	var highway_body := world_source.substr(world_source.find("func _build_coastal_highway()"), world_source.find("func _get_highway_clearance_gaps") - world_source.find("func _build_coastal_highway()"))
	for required_infrastructure in [
		"_add_highway_lane_dashes()",
		"HighwayConcreteMedian",
		"HighwayGuardrails",
		"HighwayGuardrailPosts",
		"_build_highway_access_markings()",
		"_build_highway_access_ramps()",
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
	var road_runtime_source := FileAccess.get_file_as_string("res://scripts/roads_v3/RoadNetworkRuntimeV3.gd")
	if not road_runtime_source.contains("RoadSurfaceMaterialScript.create_asphalt_material()") or not road_runtime_source.contains("DetailGenerator.build_shoulder_surfaces"):
		push_error("[VisualPresentationSmoke] Road V3 must use the shared local asphalt maps and generate shoulder ribbons")
		get_tree().quit(1)
		return
	road_system.free()
	for required_city_surface_route in [
		'for _surface_index in range(6):',
		'"MshinRoadAsphalt": return 0',
		'"MshinRoadSidewalkJoint": return 5',
		'_get_sidewalk_joint_material()'
	]:
		if not road_source.contains(required_city_surface_route):
			push_error("[VisualPresentationSmoke] City road chunk surface routing is incomplete: " + required_city_surface_route)
			get_tree().quit(1)
			return
	# Highway ramps must route through the shared Road System V2 geometry
	# implementation rather than retaining a second bespoke miter algorithm.
	var tapered_mesh_start := world_source.find("func _create_tapered_road_mesh(")
	var tapered_mesh_end := world_source.find("\nfunc _build_highway_signage()", tapered_mesh_start)
	var tapered_mesh_source := world_source.substr(tapered_mesh_start, tapered_mesh_end - tapered_mesh_start)
	if not tapered_mesh_source.contains("RoadMeshGeneratorScript.build_surface(path)") or not tapered_mesh_source.contains("RoadPathDataScript.new()") or not world_source.contains("RoadGeometryUtilsScript.build_join_frames(centerline, packed_widths)"):
		push_error("[VisualPresentationSmoke] Highway ramps must use the shared Road System V2 path, mesh and join-frame generators")
		get_tree().quit(1)
		return
	if not world_source.contains('ramp_material.albedo_color = Color("#555C59")') or not world_source.contains("ramp_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED"):
		push_error("[VisualPresentationSmoke] Highway slip ramps must use opaque charcoal textured motorway asphalt")
		get_tree().quit(1)
		return
	if world_source.contains("var miter_length := minf(half_width / denominator, half_width * 2.0)"):
		push_error("[VisualPresentationSmoke] WorldPresentation must not retain its legacy independent ramp-miter implementation")
		get_tree().quit(1)
		return
	var ramp_probe_points: Array[Vector3] = [Vector3(0.0, 0.2, 0.0), Vector3(4.0, 0.2, 2.0), Vector3(8.0, 0.2, 0.0)]
	var ramp_probe_widths: Array[float] = [3.0, 3.5, 4.0]
	var ramp_probe_mesh: ArrayMesh = presentation._create_tapered_road_mesh(ramp_probe_points, ramp_probe_widths)
	if ramp_probe_mesh == null or ramp_probe_mesh.get_surface_count() != 1 or ramp_probe_mesh.get_aabb().size.x < 8.0 or ramp_probe_mesh.get_aabb().size.z < 3.0:
		push_error("[VisualPresentationSmoke] Curved ramp mesh must produce a continuous full-width surface")
		get_tree().quit(1)
		return
	var ramp_probe_left: Array[Vector3] = presentation._offset_road_path(ramp_probe_points, ramp_probe_widths, -1.0)
	var ramp_probe_right: Array[Vector3] = presentation._offset_road_path(ramp_probe_points, ramp_probe_widths, 1.0)
	if ramp_probe_left.size() != ramp_probe_points.size() or ramp_probe_right.size() != ramp_probe_points.size():
		push_error("[VisualPresentationSmoke] Highway miter boundaries must preserve every path knot")
		get_tree().quit(1)
		return
	for knot_index in range(ramp_probe_points.size()):
		var measured_width := Vector2(ramp_probe_right[knot_index].x - ramp_probe_left[knot_index].x, ramp_probe_right[knot_index].z - ramp_probe_left[knot_index].z).length()
		if measured_width < ramp_probe_widths[knot_index] * 0.98 or measured_width > ramp_probe_widths[knot_index] * 2.05:
			push_error("[VisualPresentationSmoke] Highway ramp miter must preserve the authored pavement width without corner spikes")
			get_tree().quit(1)
			return
	var ramp_end_widths: Array[float] = ramp_specs[0]["widths"]
	if ramp_end_widths[0] < 5.5 or ramp_end_widths[-1] < 3.8 or ramp_end_widths[-1] > 4.2 or ramp_specs[0]["points"][0].y < 0.158 or ramp_specs[0]["points"][-1].y < 0.178:
		push_error("[VisualPresentationSmoke] Highway ramps must retain a motorway-width throat and meet the 4 m connector lane at deck height")
		get_tree().quit(1)
		return
	var exit_terminal: Vector3 = ramp_specs[0]["points"][-1]
	var entry_terminal: Vector3 = ramp_specs[1]["points"][-1]
	var exit_terminal_half_width: float = ramp_specs[0]["widths"][-1] * 0.5
	var entry_terminal_half_width: float = ramp_specs[1]["widths"][-1] * 0.5
	if absf((exit_terminal.z + exit_terminal_half_width) - (entry_terminal.z - entry_terminal_half_width)) > 0.05 or absf(exit_terminal.z - entry_terminal.z + exit_terminal_half_width + entry_terminal_half_width) > 0.05:
		push_error("[VisualPresentationSmoke] Entry and exit ramp terminal edges must meet without overlap or a pavement gap")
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
		"var macro_field := sin(point.x * 0.019 + point.z * 0.015)",
		"var secondary_field := sin(point.x * 0.043 - point.z * 0.037)",
		"var biome_soil_mask := smoothstep(0.58, 0.88, soil_field)",
		"Color(\"#987B5D\")",
		"func _create_natural_ground_material() -> StandardMaterial3D:",
		"material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED",
		"var field_mix := clampf(0.50 + macro_field * 0.43 + secondary_field * 0.07, 0.0, 1.0)",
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
