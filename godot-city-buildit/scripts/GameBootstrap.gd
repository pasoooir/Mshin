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
	_create_webgl_render_acceptance_probes()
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
	var world_root := get_node_or_null("World") as Node3D
	print("[WorldRenderDiagnostics] camera_current=%s camera_cull_mask=%d world_visible=%s" % [str(camera.current), camera.cull_mask, str(is_instance_valid(world_root) and world_root.visible)])
	var camera_world := camera.get_world_3d()
	var presentation_world: World3D = presentation.get_world_3d() if is_instance_valid(presentation) else null
	var root_world: World3D = world_root.get_world_3d() if is_instance_valid(world_root) else null
	print("[WorldRenderDiagnostics] active_camera_path=%s camera_id=%d camera_world_id=%d presentation_world_id=%d root_world_id=%d camera_world_matches_presentation=%s camera_world_matches_root=%s" % [str(get_path_to(camera)), camera.get_instance_id(), camera_world.get_instance_id() if is_instance_valid(camera_world) else 0, presentation_world.get_instance_id() if is_instance_valid(presentation_world) else 0, root_world.get_instance_id() if is_instance_valid(root_world) else 0, str(camera_world == presentation_world), str(camera_world == root_world)])
	var sample_stack: Array = [presentation] if is_instance_valid(presentation) else []
	var sample_count := 0
	while not sample_stack.is_empty() and sample_count < 8:
		var sample_node: Node = sample_stack.pop_back()
		if sample_node is MeshInstance3D:
			var sample_mesh := sample_node as MeshInstance3D
			if sample_mesh.mesh != null and sample_mesh.mesh.get_surface_count() > 0:
				var sample_center: Vector3 = sample_mesh.global_transform * sample_mesh.mesh.get_aabb().get_center()
				print("[WorldRenderDiagnostics] world_mesh=%s visible=%s layers=%d position=%s center=%s behind=%s screen=%s surfaces=%d" % [sample_mesh.name, str(sample_mesh.is_visible_in_tree()), sample_mesh.layers, str(sample_mesh.global_position), str(sample_center), str(camera.is_position_behind(sample_center)), str(camera.unproject_position(sample_center)), sample_mesh.mesh.get_surface_count()])
				sample_count += 1
		for sample_child in sample_node.get_children():
			sample_stack.append(sample_child)
	for world_mesh_name in ["NaturalTerrain", "CoastalWater", "ShallowWater", "ContinuousSandyBeach", "LandExpansionMarkers", "BuildablePlotGrid"]:
		var world_mesh := presentation.get_node_or_null(world_mesh_name) as MeshInstance3D if is_instance_valid(presentation) else null
		if is_instance_valid(world_mesh) and world_mesh.mesh != null:
			var world_bounds: AABB = world_mesh.global_transform * world_mesh.mesh.get_aabb()
			var world_center: Vector3 = world_bounds.get_center()
			var mesh_world := world_mesh.get_world_3d()
			var layer_match := (world_mesh.layers & camera.cull_mask) != 0
			print("[WorldRenderDiagnostics] named_mesh=%s visible=%s layers=%d layer_match=%s world_id=%d same_world=%s bounds=%s center=%s behind=%s screen=%s surfaces=%d" % [world_mesh_name, str(world_mesh.is_visible_in_tree()), world_mesh.layers, str(layer_match), mesh_world.get_instance_id() if is_instance_valid(mesh_world) else 0, str(mesh_world == camera_world), str(world_bounds), str(world_center), str(camera.is_position_behind(world_center)), str(camera.unproject_position(world_center)), world_mesh.mesh.get_surface_count()])
	if is_instance_valid(road_system):
		var road_stack: Array = [road_system]
		while not road_stack.is_empty():
			var road_node: Node = road_stack.pop_back()
			if road_node is MeshInstance3D:
				var road_mesh := road_node as MeshInstance3D
				if road_mesh.mesh != null:
					var road_bounds: AABB = road_mesh.global_transform * road_mesh.mesh.get_aabb()
					var road_material := road_mesh.mesh.surface_get_material(0) as StandardMaterial3D if road_mesh.mesh.get_surface_count() > 0 else null
					print("[WorldRenderDiagnostics] road_mesh=%s visible=%s layers=%d position=%s bounds=%s center=%s behind=%s screen=%s surfaces=%d material_color=%s cull=%s transparency=%s" % [road_mesh.name, str(road_mesh.is_visible_in_tree()), road_mesh.layers, str(road_mesh.global_position), str(road_bounds), str(road_bounds.get_center()), str(camera.is_position_behind(road_bounds.get_center())), str(camera.unproject_position(road_bounds.get_center())), road_mesh.mesh.get_surface_count(), str(road_material.albedo_color) if is_instance_valid(road_material) else "none", str(road_material.cull_mode) if is_instance_valid(road_material) else "none", str(road_material.transparency) if is_instance_valid(road_material) else "none"])
			for road_child in road_node.get_children():
				road_stack.append(road_child)
	var targets := {
		"highway_gateway": Vector3(-85.0, 0.0, 0.0),
		"starter_road": Vector3(-45.0, 0.0, 0.0),
		"starter_city": Vector3.ZERO,
		"Pacific_coastline": Vector3(110.0, 0.0, 0.0)
	}
	for target_name in targets:
		var point: Vector3 = targets[target_name]
		var terrain := presentation.get_node_or_null("NaturalTerrain") as MeshInstance3D if is_instance_valid(presentation) else null
		var terrain_sample := terrain.global_transform * Vector3(point.x, 0.0, point.z) if is_instance_valid(terrain) else Vector3.ZERO
		print("[WorldRenderDiagnostics] target=%s world_point=%s behind=%s screen=%s terrain_sample=%s" % [str(target_name), str(point), str(camera.is_position_behind(point)), str(camera.unproject_position(point)), str(terrain_sample)])


func _create_webgl_render_acceptance_probes() -> void:
	# Opt-in CI probes; normal gameplay and release screenshots remain unchanged.
	if not OS.has_feature("web"):
		return
	var enabled := bool(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('mshin_render_probe') === '1'"))
	if not enabled:
		return
	var camera := get_viewport().get_camera_3d()
	if not is_instance_valid(camera):
		push_error("[WorldRenderProbe] No active viewport camera.")
		return
	var camera_probe := MeshInstance3D.new()
	camera_probe.name = "WebGLCameraRenderProbe"
	var camera_box := BoxMesh.new()
	camera_box.size = Vector3(3.8, 3.8, 3.8)
	camera_probe.mesh = camera_box
	var camera_material := StandardMaterial3D.new()
	camera_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	camera_material.albedo_color = Color("#FF00D4")
	camera_material.emission_enabled = true
	camera_material.emission = Color("#FF00D4")
	camera_probe.material_override = camera_material
	camera_probe.position = Vector3(0.0, 0.0, -10.0)
	camera_probe.layers = 1
	camera.add_child(camera_probe)
	var probe_specs := [
		{"name": "City", "position": Vector3(0.0, 3.0, 0.0), "color": Color("#00E5FF")},
		{"name": "Road", "position": Vector3(-45.0, 2.0, 0.0), "color": Color("#FFB000")},
		{"name": "Gateway", "position": Vector3(-85.0, 2.0, 0.0), "color": Color("#F7FF00")},
		{"name": "Coast", "position": Vector3(110.0, 2.0, 0.0), "color": Color("#FF5A36")}
	]
	for spec in probe_specs:
		var world_probe := MeshInstance3D.new()
		world_probe.name = "WebGLWorldProbe" + str(spec["name"])
		var probe_box := BoxMesh.new()
		probe_box.size = Vector3(3.6, 3.6, 3.6)
		world_probe.mesh = probe_box
		var probe_material := StandardMaterial3D.new()
		probe_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		probe_material.albedo_color = spec["color"]
		probe_material.emission_enabled = true
		probe_material.emission = spec["color"]
		world_probe.material_override = probe_material
		world_probe.position = spec["position"]
		world_probe.layers = 1
		add_child(world_probe)
	print("[WorldRenderProbe] ENABLED camera=magenta city=cyan road=amber gateway=yellow coast=coral")

func _notify_web_startup_ready() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinGameReady === 'function') window.mshinGameReady();")
