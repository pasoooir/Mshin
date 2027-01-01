extends Node

const WorldPresentationScript = preload("res://scripts/world/WorldPresentation.gd")
const HUDScript = preload("res://scripts/ui/HUD.gd")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")
const PlacementGeometryScript = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")
const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const HighwayLandmarkDistrictScript = preload("res://scripts/world/HighwayLandmarkDistrict.gd")
const BuildingAssetModelScript = preload("res://scripts/buildings/BuildingAssetModel.gd")
const CoastalBiomeScript = preload("res://scripts/world/CoastalBiome.gd")


func _is_vegetation_mesh_name(node_name: String) -> bool:
	# "street" contains the substring "tree"; exclude it before testing names.
	var normalized := node_name.to_lower().replace("street", "")
	for token in ["grass", "shrub", "palm", "foliage", "leaf", "bush", "flower", "vegetation"]:
		if normalized.contains(token):
			return true
	return normalized.begins_with("tree") or normalized.contains("_tree") or normalized.contains("tree_")


func _vegetation_world_position(batch: Node3D, local_position: Vector3) -> Vector3:
	# Off-tree generated biome roots have no SceneTree global transform. Compose
	# the authored local transforms explicitly instead of calling to_global(),
	# which logs an engine error and returns an identity transform off-tree.
	if batch.is_inside_tree():
		return batch.to_global(local_position)
	var world_position := batch.transform * local_position
	var ancestor := batch.get_parent() as Node3D
	while ancestor != null:
		world_position = ancestor.transform * world_position
		ancestor = ancestor.get_parent() as Node3D
	return world_position


func _free_generated_biome(biome: Node3D) -> void:
	if biome != null and is_instance_valid(biome):
		biome.free()

func _release_main_instance(instance: Node) -> void:
	if instance == null or not is_instance_valid(instance):
		return
	# RoadSystem keeps logical tile meshes detached from the tree. Retain their
	# references so this smoke test can prove its _exit_tree cleanup releases them.
	var detached_road_nodes: Array[Node] = []
	var road_system := instance.get_node_or_null("World/RoadSystem")
	if is_instance_valid(road_system):
		var road_map: Dictionary = road_system.get("roads")
		for road_value in road_map.values():
			if road_value is Node and is_instance_valid(road_value) and road_value.get_parent() == null:
				detached_road_nodes.append(road_value)
	# The main scene may still be inside the city_restored signal emitter.
	# Deferred deletion plus a frame boundary lets that call stack unwind.
	instance.queue_free()
	await get_tree().process_frame
	if is_instance_valid(instance):
		push_error("[VisualPresentationSmoke] Main scene root survived deferred cleanup")
	for road_node in detached_road_nodes:
		if is_instance_valid(road_node):
			push_error("[VisualPresentationSmoke] Detached road tile node survived RoadSystem teardown")


func _ready() -> void:
	var compact_landscape_scale := HUDScript.responsive_scale_for_viewport(Vector2(800.0, 360.0))
	var standard_landscape_scale := HUDScript.responsive_scale_for_viewport(Vector2(854.0, 480.0))
	var desktop_scale := HUDScript.responsive_scale_for_viewport(Vector2(1280.0, 720.0))
	if not is_equal_approx(compact_landscape_scale, 0.62) or not is_equal_approx(standard_landscape_scale, 2.0 / 3.0) or not is_equal_approx(desktop_scale, 1.0):
		push_error("[VisualPresentationSmoke] Landscape HUD scaling must use the available viewport height instead of forcing oversized 0.90 controls")
		get_tree().quit(1)
		return
	var project_settings := FileAccess.get_file_as_string("res://project.godot")
	if not project_settings.contains("window/handheld/orientation=0"):
		push_error("[VisualPresentationSmoke] Mobile project orientation must be SCREEN_LANDSCAPE (0)")
		get_tree().quit(1)
		return
	var hud_source := FileAccess.get_file_as_string("res://scripts/ui/HUD.gd")
	var building_notification_source := FileAccess.get_file_as_string("res://scripts/ui/BuildingNotificationLayer.gd")
	var citizen_feedback_source := FileAccess.get_file_as_string("res://scripts/ui/CitizenFeedbackBubbles.gd")
	for focus_contract in [
		"func set_residential_focus_mode(enabled: bool)",
		"if _residential_focus_mode:",
		"_clear_bubbles()",
		"citizen_feedback.call(\"set_residential_focus_mode\", enabled)"
	]:
		if not hud_source.contains(focus_contract) and not citizen_feedback_source.contains(focus_contract):
			push_error("[VisualPresentationSmoke] Residential focus must suppress citizen feedback: " + focus_contract)
			get_tree().quit(1)
			return
	for notification_contract in [
		"func set_residential_focus_mode(enabled: bool)",
		"button.visible = not _residential_focus_mode",
		"anchor.visible = not _residential_focus_mode",
		"if _residential_focus_mode:"
	]:
		if not building_notification_source.contains(notification_contract):
			push_error("[VisualPresentationSmoke] Residential focus must suppress unrelated building alerts: " + notification_contract)
			get_tree().quit(1)
			return
	for residential_contract in [
		"_set_residential_focus_mode(true)",
		"service_warning_panel.visible = not summary.is_empty() and not _residential_focus_mode",
		"ResidentialSpotlightOverlay",
		"uniform vec2 focus_position",
		"uniform float darkness",
		"ResidentialZoneLevel",
		"ResidentialZoneClose",
		"close_floating.text = \"×  CLOSE\"",
		"var residential_exit_canvas_scale := get_final_transform().get_scale().abs()",
		"close_floating.custom_minimum_size = Vector2(116.0 / exit_scale_x, 52.0 / exit_scale_y)",
		"close_floating.tooltip_text = \"Close home requirements and return to the city\"",
		"should_close_residential_panel(event, residential_open)",
		"ResidentialServiceDemandPanel",
		"uniform vec2 focus_radius",
		"set_shader_parameter(\"focus_position\", focus_center / viewport_size)",
		"set_shader_parameter(\"softness\", 0.28)",
		"ResidentialRewardValues",
		"_residential_touch_drag_active",
		"func _residential_floating_style()",
		"Vector2(160.0, 152.0) * _ui_scale",
		"maxi(30, _popup_font_size(32))",
		"font_outline_color",
		"ResidentialMaterialIconShadow",
		"material_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST",
		"material_icon_shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST",
		"material_icon_shadow.modulate = Color(0.005, 0.012, 0.022, 0.96)",
		"Vector2(100, 100) * _ui_scale",
		"maxi(22, _popup_font_size(20))",
		"maxi(20, _popup_font_size(18))",
		"material_name.add_theme_constant_override(\"outline_size\", 5)",
		"material_stock.add_theme_constant_override(\"outline_size\", 4)",
		"Color(\"#FFF0D0\")",
		"Color(\"#FFD27A\")"
	]:
		if not hud_source.contains(residential_contract):
			push_error("[VisualPresentationSmoke] Focused residential upgrade composition is missing: " + residential_contract)
			get_tree().quit(1)
			return
	if hud_source.contains("source.a * 0.62") or hud_source.contains("vec3(gray) * 0.72"):
		push_error("[VisualPresentationSmoke] Missing residential materials must never be grayscale or alpha-faded")
		get_tree().quit(1)
		return
	for service_alert_contract in [
		"service_warning_panel.mouse_filter = Control.MOUSE_FILTER_STOP",
		"Icons.get_advisor_tex()",
		"func _rebuild_service_warning_rows(active_specs: Array[Dictionary]) -> void:",
		"button.pressed.connect(_on_service_warning_pressed.bind(service_id))",
		"func _on_service_warning_pressed(service_id: String) -> void:",
		"var target_option := \"group_\" + service_id",
		"func _pulse_service_warning_target(option_id: String) -> void:",
		"button.grab_focus()",
		"Tween.TRANS_SINE",
		"func _dismiss_service_warning_panel() -> void:"
	]:
		if not hud_source.contains(service_alert_contract):
			push_error("[VisualPresentationSmoke] Interactive city service-alert contract is missing: " + service_alert_contract)
			get_tree().quit(1)
			return
	for toolbar_contract in [
		"var width := 116.0 * scale_factor",
		"var toolbar_width := 116.0 * _ui_scale",
		"var icon_size := 100.0 * _ui_scale",
		"Vector2(toolbar_width, 104.0 * _ui_scale)",
		"toolbar.anchor_bottom = 1.0",
		"var bottom_offset := -120.0 * scale_factor",
		"static func responsive_scale_for_viewport(viewport_size: Vector2) -> float:",
		"return clampf(minf(viewport_size.x / 1280.0, viewport_size.y / 720.0), 0.62, 1.20)",
		"bottom_offset = submenu_control.offset_top - 8.0 * scale_factor",
		"submenu_control.visible",
		"submenu_scroll.show()\n\t_apply_responsive_layout()",
		"func _finish_catalog_exit() -> void:",
		"catalog_exit.tween_callback(_finish_catalog_exit)",
		"toolbar_content.add_child(land_button)",
		"land_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL",
		"category_scroll.add_child(toolbar_content)",
		"toolbar_content.add_child(toolbar_items)",
		"toolbar_content.mouse_filter = Control.MOUSE_FILTER_PASS",
		"land_button.mouse_filter = Control.MOUSE_FILTER_PASS",
		"category_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO",
		"actions.anchor_left = 0.0",
		"actions.offset_left = 14.0 * scale_factor",
		"actions.offset_right = 94.0 * scale_factor",
		"actions.offset_top = -94.0 * scale_factor",
		"bottom_actions.alignment = BoxContainer.ALIGNMENT_BEGIN",
		"settings_button.name = \"SettingsAction\"",
		"RightToolbar/CategoryScroll/RightToolbarContent/Tool_LandExpansion"
	]:
		if not hud_source.contains(toolbar_contract):
			push_error("[VisualPresentationSmoke] Right-side menu sizing contract is missing: " + toolbar_contract)
			get_tree().quit(1)
			return
	var presentation := WorldPresentationScript.new()
	add_child(presentation)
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
	var foliage_source := FileAccess.get_file_as_string("res://scripts/world/LockedLandFoliage.gd")
	if not foliage_source.contains("const FACILITY_CLEAR_RECTS: Array[Rect2]") or not foliage_source.contains("facility_rect.has_point(Vector2(position.x, position.z))"):
		push_error("[VisualPresentationSmoke] Locked-land vegetation must be excluded only from the actual facility aprons; meadow grass must remain between them.")
		get_tree().quit(1)
		return
	var landmark_source := FileAccess.get_file_as_string("res://scripts/world/HighwayLandmarkDistrict.gd")
	var world_source_for_landmarks := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	for facility_contract in [
		"func _build_airport()",
		"func _build_space_center()",
		"func _build_military_base()",
		"func _make_airliner(",
		"func _animate_aircraft(",
		"func _make_soldier(",
		"func _animate_people(",
		"NASAReusableShuttleStack",
		"NationalFlagPole",
		"SalutingSoldier_",
		"PassengerAircraft",
		"_make_flight_route",
		"20.0"
	]:
		if not landmark_source.contains(facility_contract):
			push_error("[VisualPresentationSmoke] Procedural facility feature is missing: " + facility_contract)
			get_tree().quit(1)
			return
	var facility_instance := HighwayLandmarkDistrictScript.new()
	var aircraft_curve: Curve3D
	var aircraft_state: Dictionary
	if DisplayServer.get_name() == "headless":
		# Godot 4.3's dummy renderer logs mesh_get_surface_count errors for
		# procedural MeshInstance3D nodes. Exercise the exact route/timer logic
		# without constructing renderer-backed facility geometry in this test.
		aircraft_curve = facility_instance._make_flight_route()
		var timer_test_aircraft := Node3D.new()
		facility_instance.add_child(timer_test_aircraft)
		aircraft_state = {"node": timer_test_aircraft, "curve": aircraft_curve, "elapsed": 82.0, "wait": 0.0, "wheels": []}
		facility_instance._aircraft.append(aircraft_state)
	else:
		add_child(facility_instance)
		await get_tree().process_frame
		if facility_instance._aircraft.size() != 1 or facility_instance.get_node_or_null("PassengerAircraft") == null or facility_instance.get_node_or_null("LandingPassengerJet") != null or facility_instance.get_node_or_null("DepartingPassengerJet") != null:
			push_error("[VisualPresentationSmoke] The facility district must contain exactly one passenger aircraft node.")
			get_tree().quit(1)
			return
		aircraft_curve = facility_instance._aircraft[0].curve
		facility_instance.set_process(false)
		aircraft_state = facility_instance._aircraft[0]
	aircraft_state.elapsed = 82.0
	facility_instance._animate_aircraft(0.001)
	if not is_equal_approx(float(aircraft_state.wait), 20.0):
		push_error("[VisualPresentationSmoke] Aircraft must wait exactly 20 seconds after stopping.")
		get_tree().quit(1)
		return
	facility_instance._animate_aircraft(5.0)
	if not is_equal_approx(float(aircraft_state.wait), 15.0):
		push_error("[VisualPresentationSmoke] Aircraft turnaround timer is not counting down correctly.")
		get_tree().quit(1)
		return
	facility_instance._animate_aircraft(15.0)
	facility_instance._animate_aircraft(0.1)
	if float(aircraft_state.elapsed) < 0.09 or float(aircraft_state.elapsed) > 0.11:
		push_error("[VisualPresentationSmoke] Aircraft did not restart after its 20-second turnaround.")
		get_tree().quit(1)
		return
	if aircraft_curve.get_baked_length() < 900.0:
		push_error("[VisualPresentationSmoke] Passenger aircraft route does not cover a full city circuit.")
		get_tree().quit(1)
		return
	if aircraft_curve.get_point_count() < 20:
		push_error("[VisualPresentationSmoke] Aircraft circuit is missing controlled route segments.")
		get_tree().quit(1)
		return
	var route_start := aircraft_curve.get_point_position(0)
	var route_end := aircraft_curve.get_point_position(aircraft_curve.get_point_count() - 1)
	var route_min_x := 99999.0
	var route_max_x := -99999.0
	var route_min_z := 99999.0
	var route_max_z := -99999.0
	var route_max_y := -99999.0
	for point_index in range(aircraft_curve.get_point_count()):
		var route_point := aircraft_curve.get_point_position(point_index)
		route_min_x = minf(route_min_x, route_point.x)
		route_max_x = maxf(route_max_x, route_point.x)
		route_min_z = minf(route_min_z, route_point.z)
		route_max_z = maxf(route_max_z, route_point.z)
		route_max_y = maxf(route_max_y, route_point.y)
	if route_start.distance_to(route_end) > 0.01 or route_min_x > -230.0 or route_max_x < 230.0 or route_min_z > -210.0 or route_max_z < 210.0 or route_max_y < 80.0:
		push_error("[VisualPresentationSmoke] Flight route must close smoothly and circle the city at altitude.")
		get_tree().quit(1)
		return
	if facility_instance.is_inside_tree():
		facility_instance.queue_free()
		await get_tree().process_frame
	else:
		facility_instance.free()
	await get_tree().process_frame
	if landmark_source.contains("res://tower/3d-model.fbx") or landmark_source.contains("res://assets/3d/tower/Radio_Antenna_01.glb"):
		push_error("[VisualPresentationSmoke] Previous owner-uploaded tower asset must be completely removed from the live facility builder.")
		get_tree().quit(1)
		return
	for removed_builder in ["func _build_manhattan_modern_tower(", "func _build_art_deco_landmark(", "func _build_sculptural_contemporary_tower("]:
		if landmark_source.contains(removed_builder):
			push_error("[VisualPresentationSmoke] Procedural landmark tower builder remains: " + removed_builder)
			get_tree().quit(1)
			return
	for removed_node_name in ["ManhattanModernTower", "ArtDecoLandmarkTower", "SculpturalContemporaryTower"]:
		if landmark_source.contains('"' + removed_node_name + '"'):
			push_error("[VisualPresentationSmoke] Legacy generated tower identity remains in the district script: " + removed_node_name)
			get_tree().quit(1)
			return
	if not world_source_for_landmarks.contains('load("res://scripts/world/HighwayLandmarkDistrict.gd")') or not world_source_for_landmarks.contains('landmark_script.call("build", self)'):
		push_error("[VisualPresentationSmoke] The procedural facility district must remain lazy-loaded in the live world.")
		get_tree().quit(1)
		return
	var highway_west_clear_edge := HighwaySystemScript.HIGHWAY_CENTER_X - HighwaySystemScript.CARRIAGEWAY_OFFSET - HighwaySystemScript.CARRIAGEWAY_WIDTH * 0.5 - HighwaySystemScript.SHOULDER_WIDTH
	var facility_east_edge := HighwayLandmarkDistrictScript.SPACE_CENTER.x + 28.0
	if facility_east_edge >= highway_west_clear_edge:
		push_error("[VisualPresentationSmoke] Procedural facilities must remain outside the motorway shoulder and safety edge")
		get_tree().quit(1)
		return
	var airport_footprint := Rect2(HighwayLandmarkDistrictScript.AIRPORT_CENTER.x - 53.0, HighwayLandmarkDistrictScript.AIRPORT_CENTER.z - 34.0, 106.0, 68.0)
	var space_footprint := Rect2(HighwayLandmarkDistrictScript.SPACE_CENTER.x - 27.5, HighwayLandmarkDistrictScript.SPACE_CENTER.z - 29.0, 55.0, 66.0)
	var military_footprint := Rect2(HighwayLandmarkDistrictScript.BASE_CENTER.x - 27.0, HighwayLandmarkDistrictScript.BASE_CENTER.z - 23.0, 54.0, 46.0)
	if airport_footprint.intersects(space_footprint) or airport_footprint.intersects(military_footprint) or space_footprint.intersects(military_footprint):
		push_error("[VisualPresentationSmoke] Facility ground footprints overlap: airport=%s space=%s military=%s" % [airport_footprint, space_footprint, military_footprint])
		get_tree().quit(1)
		return
	if airport_footprint.end.x >= highway_west_clear_edge or space_footprint.end.x >= highway_west_clear_edge or military_footprint.end.x >= highway_west_clear_edge:
		push_error("[VisualPresentationSmoke] Facility footprint enters the motorway safety envelope")
		get_tree().quit(1)
		return
	if HighwayLandmarkDistrictScript.AIRPORT_CENTER.x + 53.0 >= highway_west_clear_edge:
		push_error("[VisualPresentationSmoke] Airport campus must remain on the western side of the motorway")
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
	if shrub_source.contains("StylizedFoliageSystem") or shrub_source.contains("CoastalMeadowShrubClusters") or shrub_source.contains("ColorfulGrassDetail") or shrub_source.contains("PacificPalmCrowns"):
		push_error("[VisualPresentationSmoke] World presentation must not retain runtime vegetation mesh builders or render nodes")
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
	if not presentation._is_owned_plot_or_terrain_buffer(66.0, 8.0):
		push_error("[VisualPresentationSmoke] Purchased-plot terrain transition must remain reserved from other world geometry")
		LandExpansionManager.from_save_dict(original_land_snapshot)
		get_tree().quit(1)
		return
	var terrain_rebuild_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	var land_change_start := terrain_rebuild_source.find("func _on_land_expansion_changed()")
	var land_change_end := terrain_rebuild_source.find("func build_authored_nature_after_restore", land_change_start)
	var land_change_block := terrain_rebuild_source.substr(land_change_start, land_change_end - land_change_start) if land_change_start >= 0 and land_change_end > land_change_start else ""
	var initial_geometry_guard_index := land_change_block.find("if not is_world_geometry_ready")
	var full_terrain_rebuild_index := land_change_block.find("_build_terrain(false)")
	if not land_change_block.contains("_build_terrain(false)") or land_change_block.contains("CoastalWater") or land_change_block.contains("ShallowWater"):
		push_error("[VisualPresentationSmoke] Claiming land must rebuild terrain/ownership meshes without recreating the unchanged coastal water meshes")
		LandExpansionManager.from_save_dict(original_land_snapshot)
		get_tree().quit(1)
		return
	if initial_geometry_guard_index < 0 or full_terrain_rebuild_index < initial_geometry_guard_index or not land_change_block.contains("saved_restore_preserved_terrain=true"):
		push_error("[VisualPresentationSmoke] Saved-city land restoration must defer during initial world construction and preserve the live terrain mesh during later restores")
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
	var ground_material_source := world_source.substr(world_source.find("func _create_natural_ground_material()"), 3200)
	var terrain_build_start := world_source.find("func _build_terrain(")
	var terrain_build_end := world_source.find("\n\nfunc _build_", terrain_build_start + 1)
	var terrain_build_source := world_source.substr(terrain_build_start, terrain_build_end - terrain_build_start)
	var terrain_vertex_start := world_source.find("func _add_terrain_vertex(")
	var terrain_vertex_end := world_source.find("\n\nfunc _owned_plot_edge_distance(", terrain_vertex_start)
	var terrain_vertex_source := world_source.substr(terrain_vertex_start, terrain_vertex_end - terrain_vertex_start)
	if not terrain_build_source.contains("range(divisions + 1)") or not terrain_build_source.contains("var row_stride := divisions + 1") or not terrain_build_source.contains("surface.add_index(top_left)") or not terrain_build_source.contains("surface.add_index(bottom_right)"):
		push_error("[VisualPresentationSmoke] Natural terrain must share grid vertices through an indexed mesh instead of duplicating six vertices per cell")
		presentation.free()
		get_tree().quit(1)
		return
	if not ground_material_source.contains("shader_type spatial;") or not ground_material_source.contains("uniform float snow_coverage") or not ground_material_source.contains("uniform float wetness") or not ground_material_source.contains("meadow_noise") or not ground_material_source.contains("ALBEDO = grass") or ground_material_source.contains("NoiseTexture2D.new()") or ground_material_source.contains("ImageTexture.create_from_image"):
		push_error("[VisualPresentationSmoke] City terrain must use the lightweight world-space procedural meadow shader with weather support")
		presentation.free()
		get_tree().quit(1)
		return
	if not terrain_vertex_source.contains("surface.add_vertex(terrain_point)"):
		push_error("[VisualPresentationSmoke] City terrain must retain its authored ground mesh geometry")
		presentation.free()
		get_tree().quit(1)
		return
	if not world_source.contains("LandExpansionManager.is_cell_inside_coastal_build_boundary(terrain_cell)"):
		push_error("[VisualPresentationSmoke] Every active and inactive city parcel must remain exactly level at Y=0")
		presentation.free()
		get_tree().quit(1)
		return
	var nature_world_source := world_source
	var locked_foliage_source := FileAccess.get_file_as_string("res://scripts/world/LockedLandFoliage.gd")
	var foliage_wind_source := FileAccess.get_file_as_string("res://shaders/foliage_wind.gdshader")
	if not nature_world_source.contains('load("res://scripts/world/LockedLandFoliage.gd")') or not nature_world_source.contains('foliage.call("build", self)') or not locked_foliage_source.contains("LandExpansionManager.is_cell_unlocked(cell)") or not locked_foliage_source.contains("LandExpansionManager.is_tile_owned(tile)") or not locked_foliage_source.contains("LandExpansionManager.HIGHWAY_RESERVED_CELL_MIN_X and cell.x <= LandExpansionManager.HIGHWAY_RESERVED_CELL_MAX_X") or not locked_foliage_source.contains("LandExpansionManager.is_cell_inside_coastal_build_boundary(cell)") or not locked_foliage_source.contains("_blocked_road_cells.has(cell)") or not locked_foliage_source.contains("absf(position.x - HIGHWAY_CENTER_X) <= HIGHWAY_CLEARANCE") or not locked_foliage_source.contains("BEACH_CLEARANCE") or not locked_foliage_source.contains("BuildManager.building_at_cell(cell) != null"):
		push_error("[VisualPresentationSmoke] Locked-land foliage must retain unlocked-plot and road placement guards")
		get_tree().quit(1)
		return
	if not foliage_wind_source.contains("INSTANCE_CUSTOM.x") or not foliage_wind_source.contains("wind_amplitude"):
		push_error("[VisualPresentationSmoke] MultiMesh foliage must use the instance-aware vertex wind shader")
		get_tree().quit(1)
		return

	if not locked_foliage_source.contains("func _append_organic_blob(") or not locked_foliage_source.contains("func _append_branch("):
		push_error("[VisualPresentationSmoke] Tree meshes must contain irregular organic crowns and tapered branch structure")
		get_tree().quit(1)
		return
	var tree_mesh_builder_start := locked_foliage_source.find("func _make_tree_mesh(")
	var tree_mesh_builder_end := locked_foliage_source.find("func _is_valid_locked_position", tree_mesh_builder_start)
	var tree_mesh_builder := locked_foliage_source.substr(tree_mesh_builder_start, tree_mesh_builder_end - tree_mesh_builder_start)
	if tree_mesh_builder.contains("SphereMesh.new()"):
		push_error("[VisualPresentationSmoke] Tree crowns must not regress to primitive sphere meshes")
		get_tree().quit(1)
		return
	for scale_contract in [
		"_rng.randf_range(2.95, 3.25)",
		"_rng.randf_range(3.80, 4.20)",
		"_rng.randf_range(2.85, 3.15)",
		"_rng.randf_range(3.60, 4.00)",
		"_rng.randf_range(3.00, 3.40)",
		"_rng.randf_range(3.10, 3.50)",
		"_rng.randf_range(2.85, 3.15)",
		"_rng.randf_range(1.80, 2.05)",
		"func _make_grass_mesh()",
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
		"if _is_valid_locked_footprint(grass_point, \"grass\")",
		"species_positions[\"grass\"].append(grass_point)",
		"batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low or species == \"grass\"",
		"\"LockedLandGrass\""
	]:
		if not locked_foliage_source.contains(scale_contract):
			push_error("[VisualPresentationSmoke] Locked-land vegetation size/grass acceptance contract is missing: " + scale_contract)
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
		"const CARRIAGEWAY_WIDTH := 14.8",
		"const CARRIAGEWAY_OFFSET := 7.8",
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

	# The city ground must remain terrain-only; no grass overlay is allowed.
	var biome_source := FileAccess.get_file_as_string("res://scripts/world/CoastalBiome.gd")
	for required_biome_contract in [
		
		"func _create_mountain_backdrop() -> void:",
		"func _build_ridge_mesh(",
		"Color(\"#2F4A38\")",
		"Color(\"#7A8A85\")",
		"func _configure_environment() -> void:",
		"environment.background_mode = Environment.BG_SKY",
		"environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY",
		"environment.ambient_light_sky_contribution = 1.0",
		"Environment.TONE_MAPPER_FILMIC",
		"environment.adjustment_enabled = true"
	]:
		if not biome_source.contains(required_biome_contract):
			push_error("[VisualPresentationSmoke] Procedural coastal biome contract is incomplete: " + required_biome_contract)
			get_tree().quit(1)
			return
	if biome_source.contains("environment.background_mode = Environment.BG_COLOR"):
		push_error("[VisualPresentationSmoke] Coastal biome must not replace the dynamic sky with a flat-color background")
		get_tree().quit(1)
		return
	for unsupported_flag in ["environment.glow_enabled = true", "environment.ssao_enabled = true", "environment.ssil_enabled = true"]:
		if biome_source.contains(unsupported_flag):
			push_error("[VisualPresentationSmoke] Compatibility renderer must not enable unsupported feature: " + unsupported_flag)
			get_tree().quit(1)
			return
	var ground_material_start := world_source.find("func _create_natural_ground_material()")
	var ground_material_end := world_source.find("\nfunc ", ground_material_start + 1)
	ground_material_source = world_source.substr(ground_material_start, ground_material_end - ground_material_start if ground_material_end >= 0 else -1)
	if ground_material_source.contains("NoiseTexture2D.new()") or ground_material_source.contains("albedo_texture") or biome_source.contains("NoiseTexture2D.new()") or biome_source.contains("albedo_texture"):
		push_error("[VisualPresentationSmoke] City and perimeter ground must not generate or use runtime textures")
		get_tree().quit(1)
		return
	if not world_source.contains("const CoastalBiomeScript = preload(\"res://scripts/world/CoastalBiome.gd\")") or not world_source.contains("coastal_biome.build(self)"):
		push_error("[VisualPresentationSmoke] Coastal biome must be attached to the live WorldPresentation scene")
		get_tree().quit(1)
		return
	if world_source.contains("cdn.meshy.ai") or road_source.contains("cdn.meshy.ai") or world_source.contains("HTTPRequest") or road_source.contains("HTTPRequest"):
		push_error("[VisualPresentationSmoke] Terrain and road textures must be fully local; runtime CDN/HTTP requests are forbidden")
		get_tree().quit(1)
		return
	var world_visual_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	for required_coastal_feature in [
		"const COASTLINE_BASE_X := 110.0",
		"const BEACH_WIDTH := 8.0",
		"func _build_shoreline_foam(",
		"PacificShoreFoam",
		"_build_sandy_beach()",
		"_build_shoreline_foam()",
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
	for required_visual_feature in [
		"func _terrain_height(",
		"func _build_dirt_tracks(",
		"func _build_creek_channel(",
		"func _build_creek_rock_edges(",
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
	# This acceptance test validates rendering geometry, not audio. Disable music before
	# instantiating the live main scene so AudioManager never decodes/starts MP3 playback;
	# otherwise Godot 4.3 can retain an AudioStreamMP3 playback resource at headless exit.
	OS.set_environment("MSHIN_DISABLE_BACKGROUND_MUSIC", "1")
	if OS.get_environment("MSHIN_DISABLE_BACKGROUND_MUSIC") != "1":
		push_error("[VisualPresentationSmoke] Headless visual validation must disable background music before main-scene startup")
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
	if AudioManager.music_loading_started or AudioManager.music_ready or not AudioManager._music_streams.is_empty():
		push_error("[VisualPresentationSmoke] Visual-only headless validation must not load or retain background music resources")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	var runtime_world := main_instance.get_node_or_null("World/WorldPresentation") as Node3D
	if runtime_world == null:
		push_error("[VisualPresentationSmoke] Restored main scene must expose WorldPresentation")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	if runtime_world.get_node_or_null("CoastalBiome") == null:
		push_error("[VisualPresentationSmoke] Runtime world must contain the procedural coastal biome node")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	var live_biome := runtime_world.get_node_or_null("CoastalBiome") as Node3D
	var generated_biome: Node3D = null
	if live_biome.get_child_count() == 0:
		# The headless world contains an empty marker. Generate the same authored
		# biome hierarchy off-tree: the dummy renderer cannot safely register and
		# tear down these temporary MultiMesh resources during a smoke test.
		# Node3D transforms and placement metadata remain fully testable off-tree.
		generated_biome = CoastalBiomeScript.new()
		generated_biome.name = "CoastalBiome"
		generated_biome.build(runtime_world)
		live_biome = generated_biome
		if DisplayServer.get_name() == "headless":
			var mesh_nodes := generated_biome.find_children("*", "MeshInstance3D", true, false)
			var multimesh_nodes := generated_biome.find_children("*", "MultiMeshInstance3D", true, false)
			if not mesh_nodes.is_empty() or not multimesh_nodes.is_empty():
				push_error("[VisualPresentationSmoke] Headless biome construction must not allocate renderer-backed mesh nodes")
				_free_generated_biome(generated_biome)
				await _release_main_instance(main_instance)
				get_tree().quit(1)
				return
	# All vegetation render nodes must be absent from the generated coastal biome.
	for render_type in ["MeshInstance3D", "MultiMeshInstance3D"]:
		for render_node in live_biome.find_children("*", render_type, true, false):
			if _is_vegetation_mesh_name(str(render_node.name)):
				push_error("[VisualPresentationSmoke] Vegetation rendering must be completely disabled: " + str(render_node.name))
				_free_generated_biome(generated_biome)
				await _release_main_instance(main_instance)
				get_tree().quit(1)
				return
	var city_camera := main_instance.get_node_or_null("CameraRig/OrbitPivot/TiltPivot/Camera3D") as Camera3D
	if city_camera == null:
		push_error("[VisualPresentationSmoke] Main scene must expose its playable city camera")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	var camera_rig := main_instance.get_node_or_null("CameraRig")
	if camera_rig == null or not is_equal_approx(float(camera_rig.get("max_zoom")), 190.0) or float(camera_rig.get("current_zoom")) > float(camera_rig.get("max_zoom")):
		push_error("[VisualPresentationSmoke] Camera zoom-out must honor the redesigned 190-unit coastal overview bound")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	var camera_source := FileAccess.get_file_as_string("res://scripts/systems/CameraController.gd")
	if not camera_source.contains("camera.fov = 62.0") or not camera_source.contains('"center": Vector3(25.0, 0.0, 0.0)') or not camera_source.contains("fit_zoom_for_bounds(") or not camera_source.contains("orbit_pivot.rotation_degrees.y = -45.0"):
		push_error("[VisualPresentationSmoke] Opening camera must frame the ocean and buildable city together")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	var wide_ocean: ArrayMesh = presentation._create_coastal_water_mesh(32.0, 1500.0, 180, 48, 0.015)
	if wide_ocean == null or wide_ocean.get_aabb().size.x < 500.0 or wide_ocean.get_aabb().size.z < 280.0:
		push_error("[VisualPresentationSmoke] Pacific ocean must form a broad visible water body, not a narrow shoreline strip")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	var ocean_source := FileAccess.get_file_as_string("res://scripts/world/WorldPresentation.gd")
	if not ocean_source.contains("const TERRAIN_HALF_DEPTH := 320.0") or not ocean_source.contains("const BEACH_WIDTH := 8.0") or not ocean_source.contains("_create_coastal_water_mesh(32.0, OFFSHORE_WATER_EDGE, water_rows, water_columns, 0.015)") or not ocean_source.contains("cull_disabled, diffuse_burley, specular_schlick_ggx"):
		push_error("[VisualPresentationSmoke] Expanded coastal world bounds and broad ocean mesh must remain in the playable scene")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	var sandy_beach_mesh := presentation._create_sandy_beach_mesh() as ArrayMesh
	if sandy_beach_mesh == null or sandy_beach_mesh.get_surface_count() == 0 or sandy_beach_mesh.get_aabb().size.z < 500.0:
		push_error("[VisualPresentationSmoke] A continuous visible sandy beach mesh must cover the full coastline")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	var shoreline_foam_mesh := presentation._create_shoreline_foam_mesh() as ArrayMesh
	if shoreline_foam_mesh == null or shoreline_foam_mesh.get_surface_count() == 0 or shoreline_foam_mesh.get_aabb().size.z < 500.0:
		push_error("[VisualPresentationSmoke] The beach must have a visible irregular surf/foam edge")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	if not ocean_source.contains("beach.mesh = _create_sandy_beach_mesh()") or not ocean_source.contains("foam.mesh = _create_shoreline_foam_mesh()"):
		push_error("[VisualPresentationSmoke] Production beach and surf builders must attach the tested mesh geometry")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	if not ocean_source.contains("float cross_wave") or not ocean_source.contains("float glint_pattern") or not ocean_source.contains("vec3 clear_turquoise") or not ocean_source.contains("float foam_breakup"):
		push_error("[VisualPresentationSmoke] Pacific water must retain layered directional waves, natural turquoise shallows, specular glints and animated broken surf")
		await _release_main_instance(main_instance)
		get_tree().quit(1)
		return
	# Shoreline stones remain environmental rock detail, not vegetation.
	var pebble_batch: MultiMeshInstance3D = presentation._create_shoreline_pebble_multimesh()
	if pebble_batch.multimesh == null or pebble_batch.multimesh.instance_count != 38:
		push_error("[VisualPresentationSmoke] Shoreline pebbles must be batched into exactly 38 instances")
		pebble_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	if not pebble_batch.multimesh.use_colors or pebble_batch.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
		push_error("[VisualPresentationSmoke] Shoreline batch must preserve per-instance color and avoid unnecessary pebble shadows")
		pebble_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	var pebble_first: Transform3D = presentation._shoreline_pebble_transform(0)
	var pebble_last: Transform3D = presentation._shoreline_pebble_transform(37)
	if pebble_first.is_equal_approx(pebble_last) or pebble_first.origin.distance_to(pebble_last.origin) < 100.0:
		push_error("[VisualPresentationSmoke] Shoreline pebble transforms must retain the full coast distribution")
		pebble_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	if presentation._shoreline_pebble_color(0).is_equal_approx(presentation._shoreline_pebble_color(1)):
		push_error("[VisualPresentationSmoke] Shoreline stones must retain per-instance color variation")
		pebble_batch.free()
		presentation.free()
		get_tree().quit(1)
		return
	pebble_batch.free()

	var warm_fill_light: DirectionalLight3D = presentation._create_warm_fill_light()
	if warm_fill_light.shadow_enabled or not is_equal_approx(warm_fill_light.light_energy, 0.34):
		push_error("[VisualPresentationSmoke] Warm secondary sunlight must remain a non-shadowing fill light; the main scene key light is the only shadow source")
		warm_fill_light.free()
		presentation.free()
		get_tree().quit(1)
		return
	warm_fill_light.free()

	# Release every standalone ArrayMesh returned by the geometry probes before
	# quitting. They are RefCounted resources, not scene children, so freeing the
	# scene roots alone does not release the references held by this coroutine.
	ocean_mesh = null
	shallow_mesh = null
	production_shallow_mesh = null
	wide_ocean = null
	sandy_beach_mesh = null
	shoreline_foam_mesh = null
	print("[VisualPresentationSmoke] cleanup: standalone validation meshes released")
	print("[VisualPresentationSmoke] cleanup: vegetation-free terrain validation complete")
	# Free the two off-tree/root Node3D instances synchronously. queue_free()
	# defers deletion until after process_frame; quitting in the same coroutine
	# otherwise leaves both Nodes in ObjectDB at process exit.
	_free_generated_biome(generated_biome)
	presentation.free()
	# Wait for city_restored's signal-emission stack to unwind before the
	# deferred deletion of the instantiated main scene is processed.
	await _release_main_instance(main_instance)
	print("[VisualPresentationSmoke] cleanup: scene roots released after signal unwind")
	print("[VisualPresentationSmoke] PASS")
	get_tree().quit(0)
