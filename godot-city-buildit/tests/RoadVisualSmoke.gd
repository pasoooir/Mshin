extends Node

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const RoadSystemScript = preload("res://scripts/systems/RoadSystem.gd")
const PlacementGeometry = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const OUTPUT_DIR := "artifacts/visual-acceptance"

func _ready() -> void:
	call_deferred("_run")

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
	if not await _capture("11-mountain-horizon-normal-camera.png"):
		await _finish(1, scene, road_system)
		return
	# The initial/tutorial gameplay camera intentionally frames the central
	# buildable city and coastline; the distant tunnel mountains are outside that
	# composition. Keep this real startup capture, but validate mountain visibility
	# only from the dedicated north/south tunnel-approach cameras below.
	camera_rig.current_zoom = 88.0
	camera_rig.global_position = Vector3(24.0, 0.0, 42.0)
	camera_rig.focus_target = camera_rig.global_position
	camera_rig.focus_zoom_target = -1.0
	camera_rig.is_focus_animating = false
	camera_rig.pan_velocity = Vector2.ZERO
	camera_rig._update_camera_transform()
	for _frame in range(3):
		await get_tree().process_frame

	# LawnGroundCover scans the full coastal terrain asynchronously, yielding
	# between rows so WebGL remains responsive. Wait for its generated MultiMesh
	# chunks before taking the acceptance screenshot; a loaded source GLB alone
	# is not proof that the ground cover has actually been placed.
	var lawn_cover := scene.get_node_or_null("World/WorldPresentation/LawnGroundCover") as Node3D
	var lawn_wait_frames := 0
	while lawn_wait_frames < 1800:
		if lawn_cover == null:
			lawn_cover = scene.get_node_or_null("World/WorldPresentation/LawnGroundCover") as Node3D
		if lawn_cover != null and not lawn_cover.find_children("*", "MultiMeshInstance3D", true, false).is_empty():
			break
		await get_tree().process_frame
		lawn_wait_frames += 1
	if lawn_cover == null or lawn_cover.find_children("*", "MultiMeshInstance3D", true, false).is_empty():
		push_error("[RoadVisualSmoke] Timed out waiting for LawnGroundCover to finish generating 3D chunks after %d frames." % lawn_wait_frames)
		await _finish(1, scene, road_system)
		return
	if not await _capture("12-coastal-ground-vegetation.png"):
		await _finish(1, scene, road_system)
		return

	# Require a real wide-area 3D lawn carpet, not merely a successfully imported source mesh.
	var lawn_instance_count := 0
	var lawn_chunk_count := 0
	var lawn_min_x := INF
	var lawn_max_x := -INF
	var lawn_min_z := INF
	var lawn_max_z := -INF
	if lawn_cover != null:
		for lawn_node in lawn_cover.find_children("*", "MultiMeshInstance3D", true, false):
			var lawn_batch := lawn_node as MultiMeshInstance3D
			if lawn_batch.multimesh == null:
				continue
			lawn_chunk_count += 1
			for lawn_index in range(lawn_batch.multimesh.instance_count):
				var lawn_position := lawn_batch.multimesh.get_instance_transform(lawn_index).origin
				lawn_min_x = minf(lawn_min_x, lawn_position.x)
				lawn_max_x = maxf(lawn_max_x, lawn_position.x)
				lawn_min_z = minf(lawn_min_z, lawn_position.z)
				lawn_max_z = maxf(lawn_max_z, lawn_position.z)
				lawn_instance_count += 1
	if lawn_instance_count < 1000 or lawn_chunk_count < 10 or lawn_min_x > -250.0 or lawn_max_x < 50.0 or lawn_min_z > -250.0 or lawn_max_z < 250.0:
		push_error("[RoadVisualSmoke] Imported 3D lawn carpet is not covering the full terrain: instances=%d chunks=%d bounds=(%.1f, %.1f, %.1f, %.1f)." % [lawn_instance_count, lawn_chunk_count, lawn_min_x, lawn_max_x, lawn_min_z, lawn_max_z])
		await _finish(1, scene, road_system)
		return
	print("[RoadVisualSmoke] Verified full 3D lawn carpet: %d instances in %d chunks; bounds x=[%.1f, %.1f] z=[%.1f, %.1f]." % [lawn_instance_count, lawn_chunk_count, lawn_min_x, lawn_max_x, lawn_min_z, lawn_max_z])
	camera_rig.current_zoom = 150.0
	camera_rig.global_position = Vector3(-100.0, 0.0, 0.0)
	camera_rig.focus_target = camera_rig.global_position
	camera_rig._update_camera_transform()
	for _frame in range(3):
		await get_tree().process_frame
	if not await _capture("13-wide-city-mountain-highway-coast.png"):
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
	var tutorial_guide := scene.get_node_or_null("TutorialGuide") as CanvasLayer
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

	# Runtime acceptance for the actual imported vegetation placements.
	# Inspect every real MultiMesh instance and re-run the active-plot eligibility
	# contract against its world placement; a source-only assertion is insufficient.
	var nature_system := scene.get_node_or_null("World/WorldPresentation/ImportedNatureAssets") as Node3D
	if nature_system == null:
		push_error("[RoadVisualSmoke] Live world is missing ImportedNatureAssets.")
		await _finish(1, scene, road_system)
		return
	var checked_nature_instances := 0
	for batch_node in nature_system.find_children("*", "MultiMeshInstance3D", true, false):
		var nature_batch := batch_node as MultiMeshInstance3D
		if nature_batch.multimesh == null:
			continue
		for instance_index in range(nature_batch.multimesh.instance_count):
			var nature_position := nature_batch.multimesh.get_instance_transform(instance_index).origin
			if not nature_system.call("_is_plot_grass_position_allowed", nature_position.x, nature_position.z, 0.0):
				push_error("[RoadVisualSmoke] Imported vegetation occupies an active/buildable plot or its safety buffer at " + str(nature_position))
				await _finish(1, scene, road_system)
				return
			checked_nature_instances += 1
	if checked_nature_instances <= 0:
		push_error("[RoadVisualSmoke] No imported nature instances were available for active-plot runtime verification.")
		await _finish(1, scene, road_system)
		return

	# Runtime acceptance for the system-built western motorway landmark.
	# Source-text checks alone cannot prove that the imported GLTF meshes were
	# instantiated and rendered in the actual game scene.
	var landmark := scene.get_node_or_null("World/WorldPresentation/HighwayLandmarkDistrict") as Node3D
	if landmark == null:
		push_error("[RoadVisualSmoke] Live world is missing HighwayLandmarkDistrict.")
		await _finish(1, scene, road_system)
		return
	var imported_landmark_trees := landmark.get_node_or_null("ImportedLandmarkTrees") as Node3D
	if imported_landmark_trees == null:
		push_error("[RoadVisualSmoke] Landmark district is missing ImportedLandmarkTrees.")
		await _finish(1, scene, road_system)
		return
	var required_landmark_models: Array[String] = [
		"CommonTree_2", "Pine_2", "TwistedTree_3",
		"CommonTree_4", "Pine_4", "CommonTree_5"
	]
	for model_name in required_landmark_models:
		var model_root := imported_landmark_trees.get_node_or_null(model_name)
		if model_root == null:
			push_error("[RoadVisualSmoke] Imported landmark GLTF model did not produce a runtime node: " + model_name)
			await _finish(1, scene, road_system)
			return
		var model_batches := model_root.find_children("*", "MultiMeshInstance3D", true, false)
		if model_batches.is_empty():
			push_error("[RoadVisualSmoke] Imported landmark model has no renderable MultiMeshInstance3D batch: " + model_name)
			await _finish(1, scene, road_system)
			return
		var model_index := required_landmark_models.find(model_name)
		var expected_tree_positions: Array[Vector3] = [
			Vector3(-216.0, 0.0, -38.0),
			Vector3(-216.0, 0.0, 0.0),
			Vector3(-216.0, 0.0, 38.0),
			Vector3(-200.0, 0.0, 68.0),
			Vector3(-164.0, 0.0, 68.0),
			Vector3(-128.0, 0.0, 68.0)
		]
		var expected_tree_position: Vector3 = expected_tree_positions[model_index]
		var first_batch := model_batches[0] as MultiMeshInstance3D
		if first_batch.multimesh == null or first_batch.multimesh.instance_count != 1:
			push_error("[RoadVisualSmoke] Landmark model must have exactly one curated tree instance: " + model_name)
			await _finish(1, scene, road_system)
			return
		var actual_tree_position := first_batch.multimesh.get_instance_transform(0).origin
		if not is_equal_approx(actual_tree_position.x, expected_tree_position.x) or not is_equal_approx(actual_tree_position.z, expected_tree_position.z):
			push_error("[RoadVisualSmoke] Imported landmark tree is not on its visible outer perimeter position: " + model_name + " at " + str(actual_tree_position))
			await _finish(1, scene, road_system)
			return
		if absf(actual_tree_position.x + 164.0) < 41.0 and absf(actual_tree_position.z - 4.0) < 56.0:
			push_error("[RoadVisualSmoke] Imported landmark tree overlaps the paved tower campus footprint: " + model_name)
			await _finish(1, scene, road_system)
			return
	for obsolete_name in ["LandscapePlanter_00", "LandscapeTreeTrunk_00", "LandscapeTreeCrown_00"]:
		if landmark.find_child(obsolete_name, true, false) != null:
			push_error("[RoadVisualSmoke] Obsolete artificial landmark tree node remains: " + obsolete_name)
			await _finish(1, scene, road_system)
			return

	# Aim the real game camera at the tower campus and export a full viewport
	# capture. This makes the six imported models inspectable in the CI artifact.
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
	if not await _capture("07-landmark-imported-trees.png"):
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
	if not await _capture("08-landmark-trees-clean.png"):
		await _finish(1, scene, road_system)
		return

	# Capture both real tunnel approaches with the production CameraRig. The
	# imported mountain must occupy the camera frustum behind the portal, while
	# the stone arch and continuous highway remain in the same live scene.
	var tunnel_world_presentation := scene.get_node_or_null("World/WorldPresentation") as Node3D
	var tunnel_mountain_backdrop := tunnel_world_presentation.get_node_or_null("DistantMountainBackdrop") as Node3D if tunnel_world_presentation != null else null
	var tunnel_portals := tunnel_world_presentation.get_node_or_null("CoastalHighway/HighwayTunnelPortals") as Node3D if tunnel_world_presentation != null else null
	if tunnel_mountain_backdrop == null or tunnel_portals == null:
		push_error("[RoadVisualSmoke] Live scene is missing the mountain backdrop or production tunnel portals.")
		await _finish(1, scene, road_system)
		return
	var expected_backdrop_children := [
		"NorthMountainMassifWestWing",
		"NorthMountainMassif",
		"SouthMountainMassifWestWing",
		"SouthMountainMassif",
		"WestMountainMassifFarSouth",
		"WestMountainMassifSouth",
		"WestMountainMassifNorth",
		"WestMountainMassifFarNorth",
		"MountainFoothillTransition"
	]
	if tunnel_mountain_backdrop.get_child_count() != expected_backdrop_children.size():
		push_error("[RoadVisualSmoke] Live mountain backdrop must contain eight imported ridge segments and one foothill transition mesh.")
		await _finish(1, scene, road_system)
		return
	for required_massif_name in expected_backdrop_children:
		if tunnel_mountain_backdrop.get_node_or_null(required_massif_name) == null:
			push_error("[RoadVisualSmoke] Three-sided mountain frame component is missing %s." % required_massif_name)
			await _finish(1, scene, road_system)
			return
	var live_foothill_apron := tunnel_mountain_backdrop.get_node_or_null("MountainFoothillTransition") as MeshInstance3D
	if live_foothill_apron == null or live_foothill_apron.mesh == null or live_foothill_apron.mesh.get_surface_count() != 1:
		push_error("[RoadVisualSmoke] Live scene foothill transition must contain its generated 3D terrain mesh.")
		await _finish(1, scene, road_system)
		return
	var active_camera_for_tunnels := get_viewport().get_camera_3d()
	if active_camera_for_tunnels == null:
		push_error("[RoadVisualSmoke] No active camera is available for tunnel visual acceptance.")
		await _finish(1, scene, road_system)
		return
	for tunnel_case in [
		{"side": "north", "z": 338.0, "yaw": 170.0, "mountain_z": 610.0, "mountain_name": "NorthMountainMassif"},
		{"side": "south", "z": -338.0, "yaw": 0.0, "mountain_z": -610.0, "mountain_name": "SouthMountainMassif"}
	]:
		var side := str(tunnel_case.side)
		# Aim from the inland tunnel approach directly toward the corresponding
		# massif, centered on the highway axis X=-85 m. Keep yaw inside the production +/-170 degree limit and update
		# the smoothing target as well as the current pivot, otherwise _process()
		# eases the test camera back toward the gameplay yaw during these frames.
		var target := Vector3(-85.0, 0.0, float(tunnel_case.z))
		# This is a deterministic visual acceptance camera, not an input test.
		# Disable the rig's smoothing/inertia process while placing it; otherwise
		# a pending focus/restore interpolation from the preceding capture can
		# overwrite the south approach pose after the first frame.
		camera_rig.set_process(false)
		camera_rig.pan_velocity = Vector2.ZERO
		camera_rig.is_focus_animating = false
		if is_instance_valid(camera_rig._focus_tween):
			camera_rig._focus_tween.kill()
		camera_rig.rotation = Vector3.ZERO
		camera_rig.global_transform = Transform3D(Basis.IDENTITY, target)
		camera_rig.focus_target = target
		camera_rig.focus_zoom_target = -1.0
		# Aim from each portal directly toward its matching massif. Set both
		# pivot transforms and the local camera distance explicitly so the
		# acceptance view cannot inherit a stale zoom or smoothed orbit state.
		camera_rig.current_zoom = 35.0
		camera_rig.camera_pitch_degrees = 20.0
		camera_rig._tilt_target_degrees = 20.0
		camera_rig._orbit_target_degrees = float(tunnel_case.yaw)
		camera_rig.orbit_pivot.rotation = Vector3(0.0, deg_to_rad(float(tunnel_case.yaw)), 0.0)
		camera_rig.tilt_pivot.rotation = Vector3(deg_to_rad(-20.0), 0.0, 0.0)
		camera_rig._update_camera_transform()
		camera_rig.camera.position = Vector3(0.0, 0.0, 35.0)
		camera_rig.camera.force_update_transform()
		var expected_camera_forward: Vector3 = (Vector3(-85.0, 0.0, float(tunnel_case.mountain_z)) - camera_rig.camera.global_position).normalized()
		if camera_rig.camera.global_position.distance_to(target) > 40.0 or camera_rig.camera.global_basis.z.dot(-expected_camera_forward) < 0.90:
			push_error("[RoadVisualSmoke] Deterministic %s tunnel camera pose is invalid: camera=%s target=%s forward=%s." % [side, str(camera_rig.camera.global_position), str(target), str(-camera_rig.camera.global_basis.z)])
			await _finish(1, scene, road_system)
			return
		for _frame in range(6):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var mountain_node: Node3D = null
		for candidate in tunnel_mountain_backdrop.get_children():
			if candidate is Node3D and str((candidate as Node3D).name) == str(tunnel_case.mountain_name) and is_equal_approx((candidate as Node3D).global_position.z, float(tunnel_case.mountain_z)):
				mountain_node = candidate as Node3D
				break
		if mountain_node == null:
			push_error("[RoadVisualSmoke] Imported mountain is not behind the %s tunnel portal." % side)
			await _finish(1, scene, road_system)
			return
		# Save the real tunnel frame before validating it, so a failed run still
		# contains the exact camera evidence needed to diagnose placement.
		if not await _capture("09-tunnel-%s-mountain.png" % side):
			await _finish(1, scene, road_system)
			return
		var projected_surface_vertex_count := 0
		var sampled_surface_vertex_count := 0
		for mesh_node in mountain_node.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := mesh_node as MeshInstance3D
			if not is_instance_valid(mesh_instance) or mesh_instance.mesh == null:
				continue
			for surface_index in range(mesh_instance.mesh.get_surface_count()):
				var surface_arrays := mesh_instance.mesh.surface_get_arrays(surface_index)
				if surface_arrays.is_empty() or surface_arrays[Mesh.ARRAY_VERTEX] is not PackedVector3Array:
					continue
				var surface_vertices: PackedVector3Array = surface_arrays[Mesh.ARRAY_VERTEX]
				if surface_vertices.is_empty():
					continue
				var vertex_stride := maxi(1, int(surface_vertices.size() / 4096))
				for vertex_index in range(0, surface_vertices.size(), vertex_stride):
					var world_vertex := mesh_instance.global_transform * surface_vertices[vertex_index]
					sampled_surface_vertex_count += 1
					if not active_camera_for_tunnels.is_position_behind(world_vertex):
						var screen_vertex := active_camera_for_tunnels.unproject_position(world_vertex)
						if Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(screen_vertex):
							projected_surface_vertex_count += 1
		if projected_surface_vertex_count < 2:
			push_error("[RoadVisualSmoke] Mountain surface has no visible sampled vertices in the %s tunnel approach; projected=%d sampled=%d camera=%s mountain=%s." % [side, projected_surface_vertex_count, sampled_surface_vertex_count, str(active_camera_for_tunnels.global_position), str(mountain_node.global_position)])
			await _finish(1, scene, road_system)
			return
		var portal_name := "TunnelPortalStone_%s" % ("North" if side == "north" else "South")
		# The production arch is intentionally assembled from two piers and sixteen
		# crown segments; there is no parent node with the unsuffixed portal name.
		var portal_parts := tunnel_portals.find_children("%s_*" % portal_name, "MeshInstance3D", true, false)
		var valid_portal_parts := 0
		for portal_part in portal_parts:
			var portal_mesh := portal_part as MeshInstance3D
			if portal_mesh != null and portal_mesh.mesh != null:
				valid_portal_parts += 1
		if valid_portal_parts < 18:
			push_error("[RoadVisualSmoke] Stone portal arch is incomplete at the %s tunnel: %d/18 mesh parts." % [side, valid_portal_parts])
			await _finish(1, scene, road_system)
			return
		var dark_opening := tunnel_portals.get_node_or_null("TunnelDarkOpening_%s" % ("North" if side == "north" else "South")) as MeshInstance3D
		var dark_material := dark_opening.material_override as StandardMaterial3D if dark_opening != null else null
		if dark_opening == null or dark_opening.mesh == null or dark_material == null:
			push_error("[RoadVisualSmoke] Dark tunnel opening mesh/material is missing at the %s portal." % side)
			await _finish(1, scene, road_system)
			return
		if dark_material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or dark_material.cull_mode != BaseMaterial3D.CULL_DISABLED or dark_material.albedo_color.r > 0.02 or dark_material.albedo_color.g > 0.02 or dark_material.albedo_color.b > 0.025:
			push_error("[RoadVisualSmoke] Tunnel entrance must use a near-black unlit, double-sided opening at the %s portal." % side)
			await _finish(1, scene, road_system)
			return
		if not await _capture("09-tunnel-%s-mountain.png" % side):
			await _finish(1, scene, road_system)
			return
		# Wider acceptance frame verifies the north/south tunnel massif fills the skyline,
		# not just that the single anchor model intersects the close-up camera.
		camera_rig.current_zoom = 150.0
		camera_rig._update_camera_transform()
		for _frame in range(4):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not await _capture("10-tunnel-%s-ridge-wide.png" % side):
			await _finish(1, scene, road_system)
			return
		print("[RoadVisualSmoke] Tunnel %s spring massif row passed: %d sampled mountain surface vertices project into the approach camera." % [side, projected_surface_vertex_count])

	# Capture both mountain junctions at close range. These are separate from
	# tunnel-facing captures: the camera is aimed across the actual north-west
	# and south-west joins where the four imported GLTF pieces meet.
	for seam_case in [
			{"name": "north-west", "position": Vector3(-238.0, 0.0, 338.0), "yaw": 135.0},
			{"name": "south-west", "position": Vector3(-238.0, 0.0, -338.0), "yaw": 45.0}
	]:
		var seam_target: Vector3 = seam_case.position
		camera_rig.pan_velocity = Vector2.ZERO
		camera_rig.is_focus_animating = false
		camera_rig.global_position = seam_target
		camera_rig.focus_target = seam_target
		camera_rig.focus_zoom_target = -1.0
		camera_rig.current_zoom = 42.0
		camera_rig.camera_pitch_degrees = 24.0
		camera_rig._tilt_target_degrees = 24.0
		camera_rig._orbit_target_degrees = float(seam_case.yaw)
		camera_rig.orbit_pivot.rotation_degrees.y = float(seam_case.yaw)
		camera_rig._update_camera_transform()
		for _frame in range(6):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if not await _capture("11-mountain-seam-%s-close.png" % str(seam_case.name)):
			await _finish(1, scene, road_system)
			return

	print("[RoadVisualSmoke] PASS: road rendering, %d imported nature instances clear of active plots, and all six imported landmark GLTF trees verified; obsolete artificial tree nodes absent." % checked_nature_instances)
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

