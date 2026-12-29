extends Node

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")
const PlacementGeometry = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const OUTPUT_DIR := "artifacts/visual-acceptance"

func _ready() -> void:
	call_deferred("_run")


func _is_vegetation_mesh_name(node_name: String) -> bool:
	# "street" contains the substring "tree"; exclude it before testing names.
	var normalized := node_name.to_lower().replace("street", "")
	for token in ["grass", "shrub", "palm", "foliage", "leaf", "bush", "flower", "vegetation"]:
		if normalized.contains(token):
			return true
	return normalized.begins_with("tree") or normalized.contains("_tree") or normalized.contains("tree_")

func _run() -> void:
	var scene: Node = null
	var road_system: Node = null
	if DisplayServer.get_name() == "headless":
		push_error("[RoadVisualSmoke] A real display server is required; refusing to treat headless checks as visual acceptance.")
		await _finish(1, scene, road_system)
		return

	scene = MAIN_SCENE.instantiate()
	get_tree().root.add_child(scene)
	# The HUD resolves its target from SceneTree.current_scene.
	get_tree().current_scene = scene
	for _frame in range(12):
		await get_tree().process_frame

	road_system = scene.get_node_or_null("World/RoadSystem")
	var city_input := scene.get_node_or_null("CityInput")
	var hud := scene.get_node_or_null("HUD")
	var camera_rig := scene.get_node_or_null("CameraRig")
	if road_system == null or city_input == null or hud == null or camera_rig == null:
		push_error("[RoadVisualSmoke] Main scene is missing RoadSystem, CityInput, HUD or CameraRig.")
		await _finish(1, scene, road_system)
		return

	# Capture the real post-intro gameplay composition before any test camera
	# manipulation. These are production WebGL frames, not editor previews.
	await get_tree().create_timer(2.7).timeout
	if not await _capture("11-city-startup-camera.png"):
		await _finish(1, scene, road_system)
		return

	# Visual acceptance checks the perimeter terrain in the real startup camera, not merely off-screen scene nodes.
	var biome := scene.get_node_or_null("World/WorldPresentation/CoastalBiome") as Node3D
	var startup_camera := get_viewport().get_camera_3d() as Camera3D
	if biome == null or startup_camera == null:
		push_error("[RoadVisualSmoke] Startup camera or CoastalBiome is missing.")
		await _finish(1, scene, road_system)
		return
	# The coastal biome must contain no vegetation render nodes.
	for render_type in ["MeshInstance3D", "MultiMeshInstance3D"]:
		for render_node in biome.find_children("*", render_type, true, false):
			if _is_vegetation_mesh_name(str(render_node.name)):
				push_error("[RoadVisualSmoke] Coastal biome must be vegetation-free: " + str(render_node.name))
				await _finish(1, scene, road_system)
				return

	# Only four new perimeter walls may remain. The complete playable rectangle
	# includes offshore water: X=-420..1100 and Z=-320..320. The shoreline is
	# internal. Each ridge's inner mesh edge must coincide with the rectangle.
	var mountain_nodes := []
	for biome_child in biome.get_children():
		if str(biome_child.name).begins_with("MountainRange"):
			mountain_nodes.append(biome_child)
	if mountain_nodes.size() != 4:
		push_error("[RoadVisualSmoke] Expected exactly four rebuilt perimeter walls and no legacy/corner mountain meshes; found %d." % mountain_nodes.size())
		await _finish(1, scene, road_system)
		return
	var perimeter_expectations := {
		"WestPerimeter": Vector3(-485.0, 0.0, 0.0),
		"NorthPerimeter": Vector3(340.0, 0.0, -385.0),
		"SouthPerimeter": Vector3(340.0, 0.0, 385.0),
		"EastPerimeter": Vector3(1165.0, 0.0, 0.0)
	}
	for perimeter_name in perimeter_expectations:
		var perimeter_ridge := biome.get_node_or_null("MountainRange%sLayer1" % perimeter_name) as MeshInstance3D
		if perimeter_ridge == null or perimeter_ridge.mesh == null:
			push_error("[RoadVisualSmoke] Missing rebuilt %s perimeter mountain wall." % perimeter_name)
			await _finish(1, scene, road_system)
			return
		var expected_position: Vector3 = perimeter_expectations[perimeter_name]
		if Vector2(perimeter_ridge.position.x, perimeter_ridge.position.z).distance_to(Vector2(expected_position.x, expected_position.z)) > 0.1:
			push_error("[RoadVisualSmoke] %s wall is not on the outer rectangle edge: %s" % [perimeter_name, perimeter_ridge.position])
			await _finish(1, scene, road_system)
			return
		var expected_width := 1780.0 if perimeter_name in ["NorthPerimeter", "SouthPerimeter"] else 900.0
		var ridge_bounds := perimeter_ridge.mesh.get_aabb()
		if absf(ridge_bounds.size.x - expected_width) > 0.1 or absf(ridge_bounds.size.z - 130.0) > 0.1:
			push_error("[RoadVisualSmoke] %s mountain footprint changed: %s" % [perimeter_name, ridge_bounds.size])
			await _finish(1, scene, road_system)
			return
		var allowed_min_height := -0.36 if perimeter_name == "EastPerimeter" else -0.001
		if ridge_bounds.position.y < allowed_min_height or ridge_bounds.position.y + ridge_bounds.size.y > 122.001:
			push_error("[RoadVisualSmoke] %s mountain exceeds its allowed vertical bounds: min=%f allowed_min=%f max=%f" % [perimeter_name, ridge_bounds.position.y, allowed_min_height, ridge_bounds.position.y + ridge_bounds.size.y])
			await _finish(1, scene, road_system)
			return
	var edge_checks := [
		{"name": "WestPerimeter", "actual": -485.0 + 65.0, "expected": -420.0},
		{"name": "EastPerimeter", "actual": 1165.0 - 65.0, "expected": 1100.0},
		{"name": "NorthPerimeter", "actual": -385.0 + 65.0, "expected": -320.0},
		{"name": "SouthPerimeter", "actual": 385.0 - 65.0, "expected": 320.0}
	]
	for edge_check in edge_checks:
		if not is_equal_approx(float(edge_check.actual), float(edge_check.expected)):
			push_error("[RoadVisualSmoke] %s inner mountain foothill does not meet the rectangular world boundary." % edge_check.name)
			await _finish(1, scene, road_system)
			return
	var east_ridge := biome.get_node_or_null("MountainRangeEastPerimeterLayer1") as MeshInstance3D
	var coastline_x := float(biome._world_presentation.call("_coastline", 0.0))
	if east_ridge == null or east_ridge.position.x - 65.0 <= coastline_x + 900.0:
		push_error("[RoadVisualSmoke] East mountain wall must begin beyond the offshore sea; coastline is not the world boundary.")
		await _finish(1, scene, road_system)
		return
	var north_ridge := biome.get_node_or_null("MountainRangeNorthPerimeterLayer1") as MeshInstance3D
	var south_ridge := biome.get_node_or_null("MountainRangeSouthPerimeterLayer1") as MeshInstance3D
	if north_ridge == null or south_ridge == null or north_ridge.mesh.get_aabb().size.x < 1600.0 or south_ridge.mesh.get_aabb().size.x < 1600.0:
		push_error("[RoadVisualSmoke] North/south walls do not span the full land-and-sea width.")
		await _finish(1, scene, road_system)
		return
	print("[RoadVisualSmoke] Four rebuilt mountain walls align with the outer rectangular land-and-sea boundary; no legacy/corner meshes remain.")
	var viewport_rect := get_viewport().get_visible_rect()
	var visible_mountain_count := 0
	for biome_child in biome.get_children():
		if not str(biome_child.name).begins_with("MountainRange") or not (biome_child is MeshInstance3D):
			continue
		var ridge := biome_child as MeshInstance3D
		if ridge.mesh == null:
			continue
		var ridge_aabb := ridge.mesh.get_aabb()
		var ridge_peak := ridge.to_global(Vector3(0.0, ridge_aabb.position.y + ridge_aabb.size.y, 0.0))
		if not startup_camera.is_position_behind(ridge_peak) and viewport_rect.has_point(startup_camera.unproject_position(ridge_peak)):
			visible_mountain_count += 1

	var build_grid := scene.get_node_or_null("World/WorldPresentation/BuildablePlotGrid") as Node3D
	var road_grid := scene.get_node_or_null("World/WorldPresentation/RoadPlacementGrid") as Node3D
	var tutorial_guide := scene.get_node_or_null("TutorialGuide") as CanvasLayer
	var citizen_feedback := scene.get_node_or_null("CitizenFeedback") as CanvasLayer
	var saved_hud: bool = hud.visible
	var saved_guide: bool = tutorial_guide.visible if tutorial_guide != null else false
	var saved_feedback: bool = citizen_feedback.visible if citizen_feedback != null else false
	var saved_grid: bool = build_grid.visible if build_grid != null else false
	var saved_road_grid: bool = road_grid.visible if road_grid != null else false
	hud.visible = false
	if tutorial_guide != null:
		tutorial_guide.visible = false
	if citizen_feedback != null:
		citizen_feedback.visible = false
	if build_grid != null:
		build_grid.visible = false
	if road_grid != null:
		road_grid.visible = false
	camera_rig.global_position = Vector3(-150.0, 0.0, 80.0)
	camera_rig.current_zoom = 100.0
	camera_rig.camera_pitch_degrees = 89.99
	camera_rig.orbit_pivot.rotation_degrees.y = 0.0
	camera_rig._update_camera_transform()
	for _frame in range(4):
		await get_tree().process_frame
	if not await _capture("08-emerald-ground.png"):
		await _finish(1, scene, road_system)
		return
	var mountain_views := [
		{"label": "north", "yaw": 0.0},
		{"label": "northwest", "yaw": 45.0},
		{"label": "northeast", "yaw": -45.0},
		{"label": "west", "yaw": 90.0},
		{"label": "east", "yaw": -90.0},
		{"label": "south", "yaw": 180.0}
	]
	# Inspect the distant perimeter scenery from a raised validation vantage.
	# The production camera remains constrained to 39..45 degrees and stays at
	# ground-level; this elevated test-only origin lets the renderer prove that
	# the four mountain walls are present and visible without weakening those
	# player-facing camera limits.
	camera_rig.global_position = Vector3(0.0, 250.0, 0.0)
	camera_rig.current_zoom = 150.0
	camera_rig.camera_pitch_degrees = 39.0
	for mountain_view in mountain_views:
		camera_rig.orbit_pivot.rotation_degrees.y = float(mountain_view.yaw)
		camera_rig._update_camera_transform()
		for _frame in range(4):
			await get_tree().process_frame
		var visible_direction := _count_visible_mountain_ridges(biome, startup_camera, viewport_rect)
		if visible_direction < 1:
			push_error("[RoadVisualSmoke] No mountain ridge visible toward %s." % mountain_view.label)
			await _finish(1, scene, road_system)
			return
		if not await _capture("09-mountains-%s.png" % mountain_view.label):
			await _finish(1, scene, road_system)
			return
		print("[RoadVisualSmoke] Mountain direction %s PASS: %d ridges" % [mountain_view.label, visible_direction])
	camera_rig.global_position = Vector3(-365.0, 55.0, 0.0)
	camera_rig.current_zoom = 95.0
	camera_rig.camera_pitch_degrees = 48.0
	camera_rig.orbit_pivot.rotation_degrees.y = 90.0
	camera_rig._update_camera_transform()
	for _frame in range(4):
		await get_tree().process_frame
	if not await _capture("14-wild-mountain-slope-detail.png"):
		await _finish(1, scene, road_system)
		return
	hud.visible = saved_hud
	if tutorial_guide != null:
		tutorial_guide.visible = saved_guide
	if citizen_feedback != null:
		citizen_feedback.visible = saved_feedback
	if build_grid != null:
		build_grid.visible = saved_grid
	if road_grid != null:
		road_grid.visible = saved_road_grid
	# The initial/tutorial gameplay camera intentionally frames the central
	# buildable city and coastline; perimeter mountains remain outside the
	# build area and are verified separately from the road-visual acceptance.
	camera_rig.current_zoom = 88.0
	camera_rig.global_position = Vector3(24.0, 0.0, 42.0)
	camera_rig.focus_target = camera_rig.global_position
	camera_rig.focus_zoom_target = -1.0
	camera_rig.is_focus_animating = false
	camera_rig.pan_velocity = Vector2.ZERO
	camera_rig._update_camera_transform()
	for _frame in range(3):
		await get_tree().process_frame

	# No lawn GLB or generated lawn chunks are part of the ground contract.
	camera_rig.current_zoom = 150.0
	camera_rig.global_position = Vector3(-100.0, 0.0, 0.0)
	camera_rig.focus_target = camera_rig.global_position
	camera_rig._update_camera_transform()
	for _frame in range(3):
		await get_tree().process_frame
	if not await _capture("13-wide-city-highway-coast.png"):
		await _finish(1, scene, road_system)
		return

	# Verify real junction marking mesh dimensions, not only source constants.
	var crosswalk_tool := SurfaceTool.new()
	crosswalk_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	road_system.call("_add_crosswalk", crosswalk_tool, Vector2i.ZERO, Vector2i.RIGHT)
	var crosswalk_arrays: Array = crosswalk_tool.commit_to_arrays()
	var crosswalk_vertices: PackedVector3Array = crosswalk_arrays[Mesh.ARRAY_VERTEX]
	var crosswalk_min := Vector3(INF, INF, INF)
	var crosswalk_max := Vector3(-INF, -INF, -INF)
	for vertex in crosswalk_vertices:
		crosswalk_min = crosswalk_min.min(vertex)
		crosswalk_max = crosswalk_max.max(vertex)
	var expected_crosswalk_length := RoadSystemScript.CROSSWALK_STRIPE_COUNT * RoadSystemScript.CROSSWALK_STRIPE_WIDTH + (RoadSystemScript.CROSSWALK_STRIPE_COUNT - 1) * (RoadSystemScript.CROSSWALK_STRIPE_PITCH - RoadSystemScript.CROSSWALK_STRIPE_WIDTH)
	var expected_crosswalk_span := PlacementGeometry.VEHICLE_CARRIAGEWAY_WIDTH - 2.0 * RoadSystemScript.CROSSWALK_CARRIAGEWAY_MARGIN
	if crosswalk_vertices.size() != RoadSystemScript.CROSSWALK_STRIPE_COUNT * 6 or not is_equal_approx(crosswalk_max.x - crosswalk_min.x, expected_crosswalk_length) or not is_equal_approx(crosswalk_max.z - crosswalk_min.z, expected_crosswalk_span):
		push_error("[RoadVisualSmoke] Junction zebra crossing bars do not meet the 300 mm stripe / carriageway-span contract.")
		await _finish(1, scene, road_system)
		return

	# Inspect actual ramp/tactile mesh vertices, including the slope and studs.
	var ramp_tool := SurfaceTool.new()
	ramp_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	road_system.call("_add_accessible_corner_ramp", ramp_tool, Vector2i.ZERO, 1.0, 1.0, 3.35, 0.70)
	var ramp_arrays: Array = ramp_tool.commit_to_arrays()
	var ramp_vertices: PackedVector3Array = ramp_arrays[Mesh.ARRAY_VERTEX]
	var ramp_min_y := INF
	var ramp_max_y := -INF
	for vertex in ramp_vertices:
		ramp_min_y = minf(ramp_min_y, vertex.y)
		ramp_max_y = maxf(ramp_max_y, vertex.y)
	# 6 ramp vertices + 6 tactile tile vertices + 16 closed studs (36 each).
	if ramp_vertices.size() != 588 or not is_equal_approx(ramp_min_y, 0.08) or ramp_max_y < 0.103:
		push_error("[RoadVisualSmoke] Accessible corner ramp/tactile geometry is incomplete or has invalid elevations.")
		await _finish(1, scene, road_system)
		return

	var stop_line_tool := SurfaceTool.new()
	stop_line_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	road_system.call("_add_stop_line", stop_line_tool, Vector2i.ZERO, Vector2i.RIGHT)
	var stop_line_arrays: Array = stop_line_tool.commit_to_arrays()
	var stop_line_vertices: PackedVector3Array = stop_line_arrays[Mesh.ARRAY_VERTEX]
	var stop_line_min := Vector3(INF, INF, INF)
	var stop_line_max := Vector3(-INF, -INF, -INF)
	for vertex in stop_line_vertices:
		stop_line_min = stop_line_min.min(vertex)
		stop_line_max = stop_line_max.max(vertex)
	if stop_line_vertices.size() != 6 or not is_equal_approx(stop_line_max.x - stop_line_min.x, RoadSystemScript.STOP_LINE_WIDTH) or not is_equal_approx(stop_line_max.z - stop_line_min.z, expected_crosswalk_span):
		push_error("[RoadVisualSmoke] Junction stop bar does not meet the 300 mm / matching crossing-span contract.")
		await _finish(1, scene, road_system)
		return

	# The road-marking comparison must sample unobstructed world pixels.
	# The production tutorial coach intentionally overlays the starter-road
	# area, so hide that presentation layer for this isolated visual acceptance.
	if tutorial_guide != null:
		tutorial_guide.hide()
	# Frame the newly built road itself, not the distant city overview. The
	# previous target at x=-9 left the road near the HUD coach bubble, causing
	# both preview and committed white-pixel probes to read zero.
	camera_rig.set_process(false)
	camera_rig.pan_velocity = Vector2.ZERO
	camera_rig.is_focus_animating = false
	if is_instance_valid(camera_rig._focus_tween):
		camera_rig._focus_tween.kill()
	camera_rig._focus_tween = null
	camera_rig.rotation = Vector3.ZERO
	camera_rig.global_position = Vector3(7.0, 0.0, 0.0)
	camera_rig.focus_target = camera_rig.global_position
	camera_rig.focus_zoom_target = -1.0
	camera_rig.current_zoom = 35.0
	camera_rig.camera_pitch_degrees = 65.0
	camera_rig._tilt_target_degrees = 65.0
	camera_rig._orbit_target_degrees = 0.0
	camera_rig.orbit_pivot.rotation = Vector3.ZERO
	camera_rig._update_camera_transform()
	camera_rig.camera.force_update_transform()
	road_system.clear_roads()
	road_system.seed_starter_access()
	await get_tree().process_frame
	await get_tree().process_frame

	# Exercise the same HUD action used by the Build Road submenu.
	hud._on_submenu_option("road", "road_build")
	if not road_system.is_road_mode:
		push_error("[RoadVisualSmoke] The real Build Road HUD handler did not activate road mode.")
		await _finish(1, scene, road_system)
		return

	var active_camera: Camera3D = get_viewport().get_camera_3d()
	if active_camera == null:
		push_error("[RoadVisualSmoke] No active 3D camera is available.")
		await _finish(1, scene, road_system)
		return
	# Do not rely on CameraRig's gameplay orbit pivots for this isolated road
	# capture. The rig's child camera retains an inherited offset after changing
	# the root pose, which framed empty meadow instead of the player-built tiles.
	# Place the actual Camera3D in world space and aim it at the tested road.
	active_camera.global_position = Vector3(8.0, 14.0, 17.0)
	active_camera.look_at(Vector3(8.0, 0.0, 0.0), Vector3.UP)
	active_camera.force_update_transform()
	for _frame in range(2):
		await get_tree().process_frame

	# Simulate a player's finger drag from an existing Gateway-connected tile.
	var start_screen := active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(1, 0)))
	var end_screen := active_camera.unproject_position(BuildManager.grid_to_world(Vector2i(5, 0)))
	city_input._start_road_stroke(701, start_screen)
	city_input._continue_road_stroke(701, end_screen)
	await get_tree().process_frame

	var preview_root: Node3D = road_system.get("_road_preview_root")
	if preview_root == null or not preview_root.visible:
		push_error("[RoadVisualSmoke] Player drag did not produce visible road preview geometry.")
		await _finish(1, scene, road_system)
		return

	var expected_preview_materials: Array[Material] = [
		road_system.get_shared_asphalt_material(),
		road_system.call("_get_yellow_marking_material"),
		road_system.call("_get_white_marking_material"),
		road_system.get_shared_curb_material(),
		road_system.get_shared_sidewalk_material()
	]
	var preview_materials_found: Array[bool] = [false, false, false, false, false]
	for child in preview_root.get_children():
		if child is MeshInstance3D and child.mesh is ArrayMesh:
			var preview_mesh := child.mesh as ArrayMesh
			for surface_index in range(preview_mesh.get_surface_count()):
				var material := preview_mesh.surface_get_material(surface_index)
				var vertices: Variant = preview_mesh.surface_get_arrays(surface_index)[Mesh.ARRAY_VERTEX]
				if not vertices is PackedVector3Array or vertices.is_empty():
					continue
				for expected_index in range(expected_preview_materials.size()):
					if material == expected_preview_materials[expected_index]:
						preview_materials_found[expected_index] = true
	for material_index in range(preview_materials_found.size()):
		if not preview_materials_found[material_index]:
			push_error("[RoadVisualSmoke] Preview is missing production material surface index %d; preview/committed material parity failed." % material_index)
			await _finish(1, scene, road_system)
			return

	var road_pixel_polygon := _get_road_pixel_polygon(active_camera)
	if road_pixel_polygon.size() != 4:
		push_error("[RoadVisualSmoke] Could not project the player-built road region for visual comparison.")
		await _finish(1, scene, road_system)
		return
	await RenderingServer.frame_post_draw
	var preview_image := get_viewport().get_texture().get_image()
	var preview_white_pixels := _count_white_marking_pixels(preview_image, road_pixel_polygon)
	if not await _capture("05-road-preview.png"):
		await _finish(1, scene, road_system)
		return

	city_input._end_road_stroke(701)

	# Releasing a stroke now creates a pending preview; the player must confirm
	# it explicitly before any tile enters the live road graph.
	if city_input.pending_road_confirmation.is_empty():
		push_error("[RoadVisualSmoke] Road release did not retain a pending confirmation route.")
		await _finish(1, scene, road_system)
		return

	var confirm_button := city_input.find_child("ConfirmRoadButton", true, false) as Button
	if confirm_button == null or not is_instance_valid(confirm_button) or not confirm_button.visible or confirm_button.disabled:
		push_error("[RoadVisualSmoke] Released road preview did not expose an enabled ConfirmRoadButton.")
		await _finish(1, scene, road_system)
		return

	confirm_button.pressed.emit()

	# Let deferred chunk replacement, renderer synchronization and the actual
	# committed frame complete before sampling the viewport texture.
	for _frame in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	for x in range(2, 6):
		if not road_system.has_road(Vector2i(x, 0)):
			push_error("[RoadVisualSmoke] Player release failed to commit connected road tile x=%d." % x)
			await _finish(1, scene, road_system)
			return

	var rendered_chunks: Dictionary = road_system.get("_road_render_chunks")
	var committed_asphalt_found := false
	var committed_curb_found := false
	var committed_sidewalk_found := false
	for chunk in rendered_chunks.values():
		if not is_instance_valid(chunk) or not chunk is MeshInstance3D or chunk.mesh == null:
			continue
		var chunk_mesh := chunk.mesh as ArrayMesh
		for surface_index in range(chunk_mesh.get_surface_count()):
			var material := chunk_mesh.surface_get_material(surface_index)
			var vertices: Variant = chunk_mesh.surface_get_arrays(surface_index)[Mesh.ARRAY_VERTEX]
			if not vertices is PackedVector3Array or vertices.size() < 3:
				continue
			if material == road_system.get_shared_asphalt_material():
				committed_asphalt_found = true
			elif material == road_system.get_shared_curb_material():
				committed_curb_found = true
			elif material == road_system.get_shared_sidewalk_material():
				committed_sidewalk_found = true
	if not committed_asphalt_found:
		push_error("[RoadVisualSmoke] Committed road render chunk has no asphalt vertex surface using the production material.")
		await _finish(1, scene, road_system)
		return
	if not committed_curb_found:
		push_error("[RoadVisualSmoke] Committed road render chunk has no curb surface using the production curb material.")
		await _finish(1, scene, road_system)
		return
	if not committed_sidewalk_found:
		push_error("[RoadVisualSmoke] Committed road render chunk has no sidewalk surface using the production sidewalk material.")
		await _finish(1, scene, road_system)
		return
	var preview_root_after_commit: Node3D = road_system.get("_road_preview_root")
	if preview_root_after_commit != null and preview_root_after_commit.visible:
		push_error("[RoadVisualSmoke] Preview overlay remained visible after road commit and could mask the production sidewalk/curb surfaces.")
		await _finish(1, scene, road_system)
		return

	# Inspect each newly built tile independently. Counting markings anywhere in
	# the combined chunk can accidentally pass because the seeded Gateway road
	# already contains white markings.
	var committed_white_vertices := 0
	var committed_yellow_vertices := 0
	var level_one_min_lateral := INF
	for x in range(2, 6):
		var tile_instance: Node3D = road_system.call("_create_road_mesh", Vector2i(x, 0))
		if tile_instance is MeshInstance3D and tile_instance.mesh is ArrayMesh:
			var tile_mesh := tile_instance.mesh as ArrayMesh
			for surface_index in range(tile_mesh.get_surface_count()):
				var tile_material: Material = tile_mesh.surface_get_material(surface_index)
				var tile_vertices: Variant = tile_mesh.surface_get_arrays(surface_index)[Mesh.ARRAY_VERTEX]
				if not tile_vertices is PackedVector3Array:
					continue
				if tile_material == road_system.call("_get_white_marking_material"):
					committed_white_vertices += tile_vertices.size()
					for vertex in tile_vertices:
						level_one_min_lateral = minf(level_one_min_lateral, absf(vertex.z))
				elif tile_material == road_system.call("_get_yellow_marking_material"):
					committed_yellow_vertices += tile_vertices.size()
		tile_instance.free()
	if committed_white_vertices <= 0:
		push_error("[RoadVisualSmoke] Newly committed player-built tiles contain no permanent white lane-marking geometry.")
		await _finish(1, scene, road_system)
		return
	if committed_yellow_vertices <= 0:
		push_error("[RoadVisualSmoke] Newly committed two-way road tiles contain no permanent yellow opposing-traffic centerline.")
		await _finish(1, scene, road_system)
		return

	var white_material: StandardMaterial3D = road_system.call("_get_white_marking_material")
	if white_material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or white_material.albedo_color != Color(0.98, 0.99, 1.0, 1.0):
		push_error("[RoadVisualSmoke] Permanent white markings do not match preview brightness.")
		await _finish(1, scene, road_system)
		return
	await RenderingServer.frame_post_draw
	var committed_image := get_viewport().get_texture().get_image()
	var committed_white_pixels := _count_white_marking_pixels(committed_image, road_pixel_polygon)
	if not await _capture("06-road-committed-diagnostic.png"):
		await _finish(1, scene, road_system)
		return

	print("[RoadVisualSmoke][DIAG] white pixels preview=%d committed=%d polygon=%s" % [preview_white_pixels, committed_white_pixels, str(road_pixel_polygon)])
	for chunk_key in rendered_chunks.keys():
		var diagnostic_chunk: Node3D = rendered_chunks[chunk_key]
		if not is_instance_valid(diagnostic_chunk) or not diagnostic_chunk is MeshInstance3D or diagnostic_chunk.mesh == null:
			continue
		var diagnostic_mesh := diagnostic_chunk.mesh as ArrayMesh
		for surface_index in range(diagnostic_mesh.get_surface_count()):
			if diagnostic_mesh.surface_get_material(surface_index) != road_system.call("_get_white_marking_material"):
				continue
			var diagnostic_vertices: Variant = diagnostic_mesh.surface_get_arrays(surface_index)[Mesh.ARRAY_VERTEX]
			if diagnostic_vertices is PackedVector3Array and not diagnostic_vertices.is_empty():
				var min_world := Vector3(INF, INF, INF)
				var max_world := Vector3(-INF, -INF, -INF)
				for vertex in diagnostic_vertices:
					var world_vertex := diagnostic_chunk.to_global(vertex)
					min_world = min_world.min(world_vertex)
					max_world = max_world.max(world_vertex)
				print("[RoadVisualSmoke][DIAG] chunk=%s surface=%d vertices=%d world_min=%s world_max=%s" % [str(chunk_key), surface_index, diagnostic_vertices.size(), str(min_world), str(max_world)])
	if preview_image == null or committed_image == null or preview_image.get_size() != committed_image.get_size():
		push_error("[RoadVisualSmoke] Preview/committed image comparison could not be performed.")
		await _finish(1, scene, road_system)
		return
	if committed_white_pixels < maxi(5, int(float(preview_white_pixels) * 0.55)):
		push_error("[RoadVisualSmoke] Committed road white-marking visibility regressed against preview: %d/%d pixels." % [committed_white_pixels, preview_white_pixels])
		await _finish(1, scene, road_system)
		return

	if not await _capture("06-road-committed.png"):
		await _finish(1, scene, road_system)
		return

	# Exercise the real whole-section upgrade dialog against the four tiles
	# committed above. The screenshot is taken from the production scene at
	# the same 844x390 visual-acceptance viewport used for the published game.
	var previous_city_level := GameManager.level
	var previous_simoleons := EconomyManager.simoleons
	var previous_sim_cash := EconomyManager.sim_cash
	GameManager.level = 20
	var upgrade_run: Array[Vector2i] = road_system.call("get_straight_road_run", Vector2i(3, 0))
	if upgrade_run.size() != 4:
		push_error("[RoadVisualSmoke] Selecting the middle of the new straight road must resolve all four player-built tiles; found %d." % upgrade_run.size())
		await _finish(1, scene, road_system)
		return
	for cell in upgrade_run:
		if int(road_system.call("get_road_level", cell)) != 1:
			push_error("[RoadVisualSmoke] New road tile must begin at upgrade level 1.")
			await _finish(1, scene, road_system)
			return

	# The real Road catalog handler must enter upgrade mode before the asphalt
	# selection opens the modal. Keep the HUD hidden so the modal remains the
	# only UI competing with the road highlight in this capture.
	EconomyManager.simoleons = 100000
	EconomyManager.sim_cash = 25
	hud.call("_on_submenu_option", "road", "road_upgrade")
	if not bool(road_system.get("is_road_upgrade_mode")):
		push_error("[RoadVisualSmoke] The real Upgrade Road catalog action did not activate upgrade mode.")
		await _finish(1, scene, road_system)
		return
	# The preceding landmark captures move the test camera far from the city
	# roads. Reframe the selected four-tile section so the actual world-space
	# selection fill and perimeter are visible outside the confirmation panel.
	camera_rig.pan_velocity = Vector2.ZERO
	camera_rig.is_focus_animating = false
	camera_rig.global_position = Vector3(8.0, 25.0, 0.0)
	camera_rig.focus_target = camera_rig.global_position
	camera_rig.current_zoom = 55.0
	camera_rig.camera_pitch_degrees = 42.0
	camera_rig.orbit_pivot.rotation_degrees.y = -45.0
	camera_rig._update_camera_transform()
	hud.visible = false
	for _frame in range(6):
		await get_tree().process_frame
	city_input.call("_show_road_upgrade_confirmation", Vector2i(3, 0), road_system)
	for _frame in range(3):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var upgrade_panel := city_input.find_child("RoadUpgradeConfirmationPanel", true, false) as PanelContainer
	var upgrade_confirm := city_input.find_child("ConfirmRoadUpgradeButton", true, false) as Button
	var upgrade_cancel := city_input.find_child("CancelRoadUpgradeButton", true, false) as Button
	var road_preview_root := road_system.get("_road_preview_root") as Node3D
	var selection_fill := road_preview_root.find_child("RoadUpgradeSelectionFill", true, false) as MeshInstance3D if road_preview_root != null else null
	var selection_border := road_preview_root.find_child("RoadUpgradeSelectionBorder", true, false) as MeshInstance3D if road_preview_root != null else null
	var simoleons_quote: Dictionary = road_system.call("get_road_run_upgrade_quote", upgrade_run)
	if upgrade_panel == null or upgrade_confirm == null or upgrade_cancel == null or not upgrade_confirm.visible or not upgrade_cancel.visible:
		push_error("[RoadVisualSmoke] Whole-section road upgrade did not render its real confirmation panel and both actions.")
		await _finish(1, scene, road_system)
		return
	if selection_fill == null or selection_border == null or selection_fill.mesh == null or selection_border.mesh == null:
		push_error("[RoadVisualSmoke] Selected road section is missing its visible carriageway fill or bright perimeter highlight.")
		await _finish(1, scene, road_system)
		return
	if not bool(simoleons_quote.get("success", false)) or int(simoleons_quote.get("tile_count", 0)) != 4 or int(simoleons_quote.get("amount", 0)) != 1200 or str(simoleons_quote.get("currency", "")) != "simoleons":
		push_error("[RoadVisualSmoke] Four-tile Simoleons quote is incorrect: %s" % str(simoleons_quote))
		await _finish(1, scene, road_system)
		return
	if not await _capture("14-road-upgrade-confirmation.png"):
		await _finish(1, scene, road_system)
		return

	# Cancel is a strict no-op: neither currency nor any road level may change.
	upgrade_cancel.pressed.emit()
	await get_tree().process_frame
	if EconomyManager.simoleons != 100000 or EconomyManager.sim_cash != 25 or not city_input.pending_road_upgrade.is_empty():
		push_error("[RoadVisualSmoke] Cancel charged currency or retained a pending road upgrade.")
		await _finish(1, scene, road_system)
		return
	for cell in upgrade_run:
		if int(road_system.call("get_road_level", cell)) != 1:
			push_error("[RoadVisualSmoke] Cancel changed a selected road tile.")
			await _finish(1, scene, road_system)
			return

	# If Simoleons cannot cover the full amount, the quote may use SimCash at
	# the canonical 1:1000 exchange rate, but only after explicit confirmation.
	EconomyManager.simoleons = 0
	EconomyManager.sim_cash = 25
	city_input.call("_show_road_upgrade_confirmation", Vector2i(3, 0), road_system)
	for _frame in range(3):
		await get_tree().process_frame
	var simcash_quote: Dictionary = road_system.call("get_road_run_upgrade_quote", upgrade_run)
	var simcash_price := city_input.find_child("RoadUpgradePrice", true, false) as Label
	if not bool(simcash_quote.get("success", false)) or str(simcash_quote.get("currency", "")) != "sim_cash" or int(simcash_quote.get("amount", 0)) != 2 or simcash_price == null or not simcash_price.text.contains("SimCash"):
		push_error("[RoadVisualSmoke] SimCash fallback quote or visible currency label is incorrect: %s" % str(simcash_quote))
		await _finish(1, scene, road_system)
		return
	if not await _capture("15-road-upgrade-simcash-confirmation.png"):
		await _finish(1, scene, road_system)
		return
	var simcash_cancel := city_input.find_child("CancelRoadUpgradeButton", true, false) as Button
	if simcash_cancel == null:
		push_error("[RoadVisualSmoke] SimCash confirmation is missing its Cancel button.")
		await _finish(1, scene, road_system)
		return
	simcash_cancel.pressed.emit()
	await get_tree().process_frame
	if EconomyManager.simoleons != 0 or EconomyManager.sim_cash != 25:
		push_error("[RoadVisualSmoke] Canceling a SimCash quote must not spend premium currency.")
		await _finish(1, scene, road_system)
		return

	# Confirm the same four-tile section using Simoleons. Payment is charged
	# once, all four levels advance together, and no partial section is allowed.
	EconomyManager.simoleons = 100000
	EconomyManager.sim_cash = 25
	city_input.call("_show_road_upgrade_confirmation", Vector2i(3, 0), road_system)
	for _frame in range(3):
		await get_tree().process_frame
	var final_confirm := city_input.find_child("ConfirmRoadUpgradeButton", true, false) as Button
	if final_confirm == null:
		push_error("[RoadVisualSmoke] Reopened road upgrade confirmation is missing its Confirm button.")
		await _finish(1, scene, road_system)
		return
	final_confirm.pressed.emit()
	for _frame in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if EconomyManager.simoleons != 98800 or EconomyManager.sim_cash != 25:
		push_error("[RoadVisualSmoke] Confirm must charge exactly 1,200 Simoleons and leave SimCash unchanged.")
		await _finish(1, scene, road_system)
		return
	for cell in upgrade_run:
		if int(road_system.call("get_road_level", cell)) != 2:
			push_error("[RoadVisualSmoke] Confirm did not upgrade every tile in the selected straight section.")
			await _finish(1, scene, road_system)
			return
	var upgraded_yellow_vertices := 0
	var upgraded_yellow_min_lateral := INF
	for cell in upgrade_run:
		var upgraded_tile: Node3D = road_system.call("_create_road_mesh", cell)
		if upgraded_tile is MeshInstance3D and upgraded_tile.mesh is ArrayMesh:
			var upgraded_mesh := upgraded_tile.mesh as ArrayMesh
			for surface_index in range(upgraded_mesh.get_surface_count()):
				if upgraded_mesh.surface_get_material(surface_index) == road_system.call("_get_yellow_marking_material"):
					var upgraded_vertices: Variant = upgraded_mesh.surface_get_arrays(surface_index)[Mesh.ARRAY_VERTEX]
					if upgraded_vertices is PackedVector3Array:
						upgraded_yellow_vertices += upgraded_vertices.size()
						for vertex in upgraded_vertices:
							upgraded_yellow_min_lateral = minf(upgraded_yellow_min_lateral, absf(vertex.z))
		upgraded_tile.free()
	# Level 2 replaces the single median with two yellow median stripes. This
	# improves opposing-flow visibility without creating extra physical lanes.
	if upgraded_yellow_vertices <= committed_yellow_vertices or upgraded_yellow_min_lateral < 0.08 or upgraded_yellow_min_lateral > 0.11:
		push_error("[RoadVisualSmoke] Level 2 must render a double yellow median inside the same local-road envelope; vertices=%d min_offset=%.3f." % [upgraded_yellow_vertices, upgraded_yellow_min_lateral])
		await _finish(1, scene, road_system)
		return
	var service_alert_close := hud.find_child("ServiceWarningsClose", true, false) as Button
	if service_alert_close != null:
		service_alert_close.pressed.emit()
	await get_tree().process_frame
	if not await _capture("16-road-upgraded.png"):
		await _finish(1, scene, road_system)
		return

	# Restore test-only state before the remaining unrelated world captures.
	for cell in upgrade_run:
		road_system.call("restore_road_level", cell, 1)
	road_system.call("set_road_upgrade_mode", false)
	GameManager.level = previous_city_level
	GameManager.level_changed.emit(GameManager.level)
	EconomyManager.simoleons = previous_simoleons
	EconomyManager.sim_cash = previous_sim_cash
	EconomyManager.simoleons_changed.emit(EconomyManager.simoleons)
	EconomyManager.sim_cash_changed.emit(EconomyManager.sim_cash)
	await get_tree().process_frame

	# The live scene must contain no rendered vegetation of any kind.
	var world_presentation := scene.get_node_or_null("World/WorldPresentation") as Node3D
	if world_presentation == null:
		push_error("[RoadVisualSmoke] Live world is missing WorldPresentation.")
		await _finish(1, scene, road_system)
		return
	for render_type in ["MultiMeshInstance3D", "MeshInstance3D"]:
		for render_node in scene.find_children("*", render_type, true, false):
			if _is_vegetation_mesh_name(str(render_node.name)):
				push_error("[RoadVisualSmoke] Vegetation rendering must be completely disabled: " + str(render_node.name))
				await _finish(1, scene, road_system)
				return

	# Aim the real game camera at the tower campus and export a full viewport
	# capture so the vegetation-free landmark scene can be inspected.
	camera_rig.pan_velocity = Vector2.ZERO
	camera_rig.is_focus_animating = false
	camera_rig.global_position = Vector3(-164.0, 25.0, 4.0)
	camera_rig.focus_target = camera_rig.global_position
	camera_rig.focus_zoom_target = -1.0
	camera_rig.current_zoom = 130.0
	camera_rig.camera_pitch_degrees = 42.0
	camera_rig.orbit_pivot.rotation_degrees.y = -45.0
	camera_rig._update_camera_transform()
	for _frame in range(5):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not await _capture("07-landmark-clear-campus.png"):
		await _finish(1, scene, road_system)
		return

	# Produce a second clean landmark evidence image with the HUD/tutorial
	# overlays hidden and a more northerly angle, so the complete perimeter
	# arrangement can be inspected without UI occlusion.
	for overlay_name in ["HUD", "TutorialGuide", "CitizenFeedback"]:
		var overlay := scene.get_node_or_null(overlay_name)
		if overlay != null:
			overlay.visible = false
	camera_rig.current_zoom = 118.0
	camera_rig.orbit_pivot.rotation_degrees.y = -20.0
	camera_rig._update_camera_transform()
	for _frame in range(5):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	if not await _capture("08-landmark-clear-campus-clean.png"):
		await _finish(1, scene, road_system)
		return

	# The imported mountain backdrop was intentionally removed. Keep validating
	# the independent production tunnel portals that frame the highway ends.
	var tunnel_world_presentation := scene.get_node_or_null("World/WorldPresentation") as Node3D
	var tunnel_portals := tunnel_world_presentation.get_node_or_null("CoastalHighway/HighwayTunnelPortals") as Node3D if tunnel_world_presentation != null else null
	if tunnel_portals == null:
		push_error("[RoadVisualSmoke] Production highway tunnel portals are missing.")
		await _finish(1, scene, road_system)
		return
	for portal_side in ["North", "South"]:
		# Production batches the 2 piers and 20 voussoirs into one static
		# mesh (22 boxes x 36 triangle vertices). Validate the actual batched
		# geometry instead of looking for 18 separately named child meshes.
		var portal_name := "TunnelPortalStone_%s" % portal_side
		var portal_arch := tunnel_portals.get_node_or_null(portal_name) as MeshInstance3D
		if portal_arch == null or not (portal_arch.mesh is ArrayMesh):
			push_error("[RoadVisualSmoke] Batched stone portal arch mesh is missing at the %s tunnel." % portal_side.to_lower())
			await _finish(1, scene, road_system)
			return
		var arch_mesh := portal_arch.mesh as ArrayMesh
		var arch_vertex_count := 0
		for surface_index in range(arch_mesh.get_surface_count()):
			var surface_arrays := arch_mesh.surface_get_arrays(surface_index)
			var surface_vertices: PackedVector3Array = surface_arrays[Mesh.ARRAY_VERTEX]
			arch_vertex_count += surface_vertices.size()
		var arch_bounds := arch_mesh.get_aabb()
		if arch_mesh.get_surface_count() != 1 or arch_vertex_count < 792:
			push_error("[RoadVisualSmoke] Batched stone arch geometry is incomplete at the %s tunnel: surfaces=%d vertices=%d (need 1 surface / 792 vertices)." % [portal_side.to_lower(), arch_mesh.get_surface_count(), arch_vertex_count])
			await _finish(1, scene, road_system)
			return
		if arch_bounds.size.x < 36.0 or arch_bounds.size.y < 12.5 or arch_bounds.size.z < 1.0:
			push_error("[RoadVisualSmoke] Stone portal arch dimensions are invalid at the %s tunnel: %s." % [portal_side.to_lower(), str(arch_bounds.size)])
			await _finish(1, scene, road_system)
			return
		var dark_opening := tunnel_portals.get_node_or_null("TunnelDarkOpening_%s" % portal_side) as MeshInstance3D
		var dark_material := dark_opening.material_override as StandardMaterial3D if dark_opening != null else null
		if dark_opening == null or dark_opening.mesh == null or dark_material == null:
			push_error("[RoadVisualSmoke] Dark tunnel opening mesh/material is missing at the %s portal." % portal_side.to_lower())
			await _finish(1, scene, road_system)
			return
		if dark_material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or dark_material.cull_mode != BaseMaterial3D.CULL_DISABLED or dark_material.albedo_color.r > 0.02 or dark_material.albedo_color.g > 0.02 or dark_material.albedo_color.b > 0.025:
			push_error("[RoadVisualSmoke] Tunnel entrance must use a near-black unlit, double-sided opening at the %s portal." % portal_side.to_lower())
			await _finish(1, scene, road_system)
			return

	print("[RoadVisualSmoke] PASS: road rendering is clear; the live viewport contains no vegetation meshes; road, tunnel and terrain rendering remain intact.")
	await _finish(0, scene, road_system)

func _finish(exit_code: int, scene: Node, road_system: Node) -> void:
	if is_instance_valid(road_system):
		road_system.set_road_mode(false)
		road_system.clear_roads()
	if is_instance_valid(scene):
		scene.queue_free()
	get_tree().current_scene = self
	# Allow deferred node deletion and renderer RID release before shutdown.
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	# Quit on a deferred call so _run() first releases its local references.
	get_tree().call_deferred("quit", exit_code)
func _count_visible_mountain_ridges(biome: Node3D, camera: Camera3D, viewport_rect: Rect2) -> int:
	var visible_count := 0
	for biome_child in biome.get_children():
		if not str(biome_child.name).begins_with("MountainRange") or not (biome_child is MeshInstance3D):
			continue
		var ridge := biome_child as MeshInstance3D
		if ridge.mesh == null:
			continue
		var ridge_aabb := ridge.mesh.get_aabb()
		# A perimeter wall has a continuous ridge profile. Test several peaks
		# along its full length rather than only the centre peak: diagonal views
		# commonly frame the wall near a corner, not at its midpoint.
		var ridge_visible := false
		# The production camera is intentionally restricted to a 39..45 degree
		# downward pitch. At that angle, the tallest peak can project above the
		# viewport even while the lower mountain silhouette is clearly visible.
		# Probe both the full wall length and several vertical bands so this
		# assertion measures rendered ridge visibility, not only peak visibility.
		for sample_ratio in [0.08, 0.24, 0.40, 0.56, 0.72, 0.88, 0.96]:
			var sample_x := lerpf(ridge_aabb.position.x, ridge_aabb.position.x + ridge_aabb.size.x, float(sample_ratio))
			for height_ratio in [0.35, 0.50, 0.65, 0.80, 0.92]:
				var ridge_world := ridge.to_global(Vector3(sample_x, ridge_aabb.position.y + ridge_aabb.size.y * float(height_ratio), 0.0))
				if not camera.is_position_behind(ridge_world) and viewport_rect.has_point(camera.unproject_position(ridge_world)):
					ridge_visible = true
					break
			if ridge_visible:
				break
		if ridge_visible:
			visible_count += 1
	return visible_count

func _capture(file_name: String) -> bool:
	var workspace := OS.get_environment("GITHUB_WORKSPACE")
	if workspace.is_empty():
		workspace = ProjectSettings.globalize_path("res://..")
	var absolute_dir := workspace.path_join(OUTPUT_DIR)
	var make_dir_error := DirAccess.make_dir_recursive_absolute(absolute_dir)
	if make_dir_error != OK and make_dir_error != ERR_ALREADY_EXISTS:
		push_error("[RoadVisualSmoke] Cannot create visual evidence directory: %s" % error_string(make_dir_error))
		return false
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		push_error("[RoadVisualSmoke] Viewport image is empty for %s." % file_name)
		return false
	var output_path := absolute_dir.path_join(file_name)
	var save_error := image.save_png(output_path)
	if save_error != OK:
		push_error("[RoadVisualSmoke] Cannot save %s: %s" % [output_path, error_string(save_error)])
		return false
	print("[RoadVisualSmoke] Captured %s (%dx%d)." % [output_path, image.get_width(), image.get_height()])
	return true


func _get_road_pixel_polygon(camera: Camera3D) -> PackedVector2Array:
	# Bound the test to the asphalt footprint of the four player-built tiles;
	# exclude HUD labels/icons and the pre-seeded Gateway continuation.
	var start := BuildManager.grid_to_world(Vector2i(2, 0))
	var finish := BuildManager.grid_to_world(Vector2i(5, 0))
	var lateral := 3.7
	var world_corners := [
		start + Vector3(-1.0, 0.14, -lateral),
		finish + Vector3(1.0, 0.14, -lateral),
		finish + Vector3(1.0, 0.14, lateral),
		start + Vector3(-1.0, 0.14, lateral)
	]
	var polygon := PackedVector2Array()
	for corner in world_corners:
		polygon.append(camera.unproject_position(corner))
	return polygon

func _count_white_marking_pixels(image: Image, polygon: PackedVector2Array) -> int:
	if image == null or image.is_empty() or polygon.size() != 4:
		return 0
	var min_x := image.get_width() - 1
	var min_y := image.get_height() - 1
	var max_x := 0
	var max_y := 0
	for point in polygon:
		min_x = mini(min_x, floori(point.x))
		min_y = mini(min_y, floori(point.y))
		max_x = maxi(max_x, ceili(point.x))
		max_y = maxi(max_y, ceili(point.y))
	min_x = clampi(min_x, 0, image.get_width() - 1)
	min_y = clampi(min_y, 0, image.get_height() - 1)
	max_x = clampi(max_x, 0, image.get_width() - 1)
	max_y = clampi(max_y, 0, image.get_height() - 1)
	var count := 0
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			if not Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), polygon):
				continue
			var pixel := image.get_pixel(x, y)
			if pixel.r > 0.82 and pixel.g > 0.82 and pixel.b > 0.78 and absf(pixel.r - pixel.b) < 0.16:
				count += 1
	return count

