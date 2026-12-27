extends Node3D

const SymbolFontScript = preload("res://scripts/ui/SymbolFont.gd")

signal city_restored
var is_city_restored := false

func _enter_tree() -> void:
	if not SymbolFontScript.install_global_fallback():
		push_error("Unable to install the shared UI symbol-font fallback.")

func _ready() -> void:
	StartupProfiler.begin_stage("game.bootstrap")
	call_deferred("_restore_city")

func _restore_city() -> void:
	var status = get_node_or_null("HUD/StatusLabel")
	StartupProfiler.begin_stage("game.account_bootstrap")
	var account_ready: bool = await PlayerAccountManager.bootstrap()
	StartupProfiler.end_stage("game.account_bootstrap", {"authenticated": PlayerAccountManager.is_authenticated(), "bootstrap_result": account_ready})
	if account_ready and PlayerAccountManager.is_authenticated() and status:
		status.text = "Welcome back, Mayor #%d" % PlayerAccountManager.player_id
	StartupProfiler.begin_stage("game.save_restore")
	var save_loaded: bool = SaveManager.load_game()
	var road_system = get_node_or_null("World/RoadSystem")
	StartupProfiler.end_stage("game.save_restore", {
		"loaded": save_loaded,
		"roads": road_system.roads.size() if is_instance_valid(road_system) else 0,
		"buildings": BuildManager.buildings.size()
	})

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
		StartupProfiler.begin_stage("game.wait_world_geometry")
		if not bool(world_presentation.get("is_world_geometry_ready")):
			await world_presentation.world_geometry_ready
		StartupProfiler.end_stage("game.wait_world_geometry", {"ready": bool(world_presentation.get("is_world_geometry_ready"))})
		StartupProfiler.begin_stage("game.authored_nature")
		if world_presentation.has_method("build_authored_nature_after_restore"):
			await world_presentation.build_authored_nature_after_restore()
		StartupProfiler.end_stage("game.authored_nature", {"presentation_ready": bool(world_presentation.get("is_presentation_ready"))})
		StartupProfiler.begin_stage("game.wait_presentation")
		if not bool(world_presentation.get("is_presentation_ready")):
			await world_presentation.presentation_ready
		StartupProfiler.end_stage("game.wait_presentation", {"ready": bool(world_presentation.get("is_presentation_ready"))})
	# Publish the final pre-authentication phase only after every presentation
	# task (including authored foliage) has completed. Earlier phase reporters
	# must never move the visible progress bar backwards from the 70% gate.
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinUpdateLoadingPhase === 'function') window.mshinUpdateLoadingPhase('Preparing your city and account sign-in',100);")
	StartupProfiler.end_stage("game.bootstrap", {"roads": get_node("World/RoadSystem").roads.size(), "buildings": BuildManager.buildings.size()})
	StartupProfiler.mark_ready()
	# Native builds have no Google login reveal gate; defer music until the city is fully restored.
	if not OS.has_feature("web"):
		AudioManager.start_background_music()
	# Hold the startup bar at 70% and keep the city hidden until Google login
	# and the account-specific cloud profile have both been restored.
	if OS.has_feature("web"):
		# Reveal the login surface immediately at the ready boundary. The secure
		# nonce request and Google Identity Services initialization continue after
		# this message, without holding the login UI behind network latency.
		JavaScriptBridge.eval("window.parent.postMessage({type:'mshin-login-ready'}, window.location.origin);")
		PlayerAccountManager.begin_google_sign_in(PlayerAccountManager.should_auto_sign_in())
	# The authenticated callback completes the remaining 30% and reveals the city.
	# Start the cinematic fly-in only after account/save restoration.
	var camera_controller := get_node_or_null("CameraRig")
	if is_instance_valid(camera_controller) and camera_controller.has_method("play_startup_intro"):
		camera_controller.play_startup_intro()

