extends Node3D

func _ready() -> void:
	call_deferred("_restore_city")

func _restore_city() -> void:
	var status = get_node_or_null("HUD/StatusLabel")
	var account_ready: bool = await PlayerAccountManager.bootstrap()
	if account_ready and PlayerAccountManager.is_authenticated() and status:
		status.text = "Welcome back, Mayor #%d" % PlayerAccountManager.player_id
	SaveManager.load_game()
	var road_system = get_node_or_null("World/RoadSystem")

	# Keep the free starter road access, but never place a sample house.
	if road_system and road_system.roads.is_empty():
		road_system.seed_starter_access(true)

	# Remove the old automatically-generated sample house from existing saves.
	# The previous bootstrap always tried (0, 1) first on a fresh starter road.
	var old_sample := BuildManager.building_at_cell(Vector2i(0, 1))
	var removed_old_sample := false
	if is_instance_valid(old_sample) and old_sample.building_type == "residential_1" and old_sample.grid_pos == Vector2i(0, 1):
		BuildManager.unregister_building(old_sample.building_id)
		old_sample.queue_free()
		removed_old_sample = true

	if removed_old_sample:
		SaveManager.save_game()

	SaveManager.persistence_ready = true
	var tutorial_guide = get_tree().current_scene.get_node_or_null("TutorialGuide") if get_tree().current_scene else null
	var tutorial_is_active := is_instance_valid(tutorial_guide) and bool(tutorial_guide.get("tutorial_enabled")) and not bool(tutorial_guide.get("completed"))
	if status and not account_ready and not tutorial_is_active:
		status.text = "Your city is ready. Select Residential and place your first house beside a road."

	# Keep the Web loading splash visible until procedural world generation and
	# local save restoration have both completed. Native exports ignore this hook.
	var world_presentation := get_node_or_null("World/WorldPresentation")
	if is_instance_valid(world_presentation):
		if not bool(world_presentation.get("is_presentation_ready")):
			await world_presentation.presentation_ready
	_log_world_render_diagnostics()
	_notify_web_startup_ready()

func _log_world_render_diagnostics() -> void:
	var camera := get_viewport().get_camera_3d()
	var presentation := get_node_or_null("World/WorldPresentation")
	var road_system := get_node_or_null("World/RoadSystem")
	var mesh_count := 0
	var visible_mesh_count := 0
	var mesh_stack: Array = []
	if is_instance_valid(presentation):
		mesh_stack.append(presentation)
	while not mesh_stack.is_empty():
		var node: Node = mesh_stack.pop_back()
		if node is MeshInstance3D:
			var mesh_instance := node as MeshInstance3D
			if mesh_instance.mesh != null and mesh_instance.mesh.get_surface_count() > 0:
				mesh_count += 1
				if mesh_instance.is_visible_in_tree():
					visible_mesh_count += 1
		for child in node.get_children():
			mesh_stack.append(child)
	var road_cell_count := 0
	if is_instance_valid(road_system):
		var roads_variant: Variant = road_system.get("roads")
		if roads_variant is Dictionary:
			road_cell_count = roads_variant.size()
	print("[WorldRenderDiagnostics] presentation_ready=%s meshes=%d visible_meshes=%d road_cells=%d road_children=%d" % [str(is_instance_valid(presentation) and bool(presentation.get("is_presentation_ready"))), mesh_count, visible_mesh_count, road_cell_count, road_system.get_child_count() if is_instance_valid(road_system) else 0])
	if not is_instance_valid(camera):
		push_error("[WorldRenderDiagnostics] No active Camera3D after world presentation startup.")
		return
	print("[WorldRenderDiagnostics] camera_position=%s camera_forward=%s zoom=%s fov=%s viewport=%s" % [str(camera.global_position), str(-camera.global_transform.basis.z.normalized()), str(camera.position.z), str(camera.fov), str(get_viewport().get_visible_rect().size)])
	var targets := {
		"highway_gateway": Vector3(-85.0, 0.0, 0.0),
		"starter_road": Vector3(-45.0, 0.0, 0.0),
		"starter_city": Vector3.ZERO,
		"Pacific_coastline": Vector3(110.0, 0.0, 0.0)
	}
	for target_name in targets:
		var point: Vector3 = targets[target_name]
		print("[WorldRenderDiagnostics] target=%s behind=%s screen=%s" % [str(target_name), str(camera.is_position_behind(point)), str(camera.unproject_position(point))])

func _notify_web_startup_ready() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinGameReady === 'function') window.mshinGameReady();")
