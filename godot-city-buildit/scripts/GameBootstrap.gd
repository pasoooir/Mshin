extends Node3D

signal city_restored
var is_city_restored := false

func _ready() -> void:
	call_deferred("_restore_city")

func _restore_city() -> void:
	var status = get_node_or_null("HUD/StatusLabel")
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinUpdateLoadingPhase === 'function') window.mshinUpdateLoadingPhase('Connecting to your city profile',2);")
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
	is_city_restored = true
	city_restored.emit()
	var tutorial_guide = get_tree().current_scene.get_node_or_null("TutorialGuide") if get_tree().current_scene else null
	var tutorial_is_active := is_instance_valid(tutorial_guide) and bool(tutorial_guide.get("tutorial_enabled")) and not bool(tutorial_guide.get("completed"))
	if status and not account_ready and not tutorial_is_active:
		status.text = "Your city is ready. Select Residential and place your first house beside a road."

	# Keep the Web loading splash visible until procedural world generation and
	# local save restoration have both completed. Native exports ignore this hook.
	var world_presentation := get_node_or_null("World/WorldPresentation")
	if is_instance_valid(world_presentation):
		if not bool(world_presentation.get("is_world_geometry_ready")):
			await world_presentation.world_geometry_ready
		if OS.has_feature("web"):
			JavaScriptBridge.eval("if (typeof window.mshinUpdateLoadingPhase === 'function') window.mshinUpdateLoadingPhase('Verifying restored roads, buildings and land',92);")
		if world_presentation.has_method("build_authored_nature_after_restore"):
			world_presentation.build_authored_nature_after_restore()
		if not bool(world_presentation.get("is_presentation_ready")):
			await world_presentation.presentation_ready
	_notify_web_startup_ready()
	# Start the cinematic fly-in only after account/save restoration and the
	# procedural world are ready. The browser loading overlay is released first.
	var camera_controller := get_node_or_null("CameraRig")
	if is_instance_valid(camera_controller) and camera_controller.has_method("play_startup_intro"):
		camera_controller.play_startup_intro()

func _notify_web_startup_ready() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinUpdateLoadingPhase === 'function') window.mshinUpdateLoadingPhase('City ready',100);")
		JavaScriptBridge.eval("if (typeof window.mshinGameReady === 'function') window.mshinGameReady();")
