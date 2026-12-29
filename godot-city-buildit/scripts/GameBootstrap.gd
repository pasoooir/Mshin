extends Node3D

const SymbolFontScript = preload("res://scripts/ui/SymbolFont.gd")

signal city_restored
var is_city_restored := false

func _enter_tree() -> void:
	if not SymbolFontScript.install_global_fallback():
		push_error("Unable to install the shared UI symbol-font fallback.")

func _ready() -> void:
	if OS.has_feature("web"):
		RenderingServer.frame_post_draw.connect(_mark_first_render, CONNECT_ONE_SHOT)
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

	# Authentication alone is not the city-ready boundary. Keep the parent
	# launcher splash visible until the account-scoped save has been loaded,
	# essential world geometry is ready, and the restored city has rendered.
	if OS.has_feature("web") and PlayerAccountManager.is_authenticated():
		await get_tree().process_frame
		await get_tree().process_frame
		JavaScriptBridge.eval("if (typeof window.mshinCompleteAuthenticatedLoading === 'function') window.mshinCompleteAuthenticatedLoading();")
	# Core city geometry is the startup gate. Optional presentation is not.
	# Tunnel visual acceptance reloads simulate the post-login browser view
	# without running Google sign-in again. Start the same deferred highway
	# presentation/fleet path only for those explicit CI camera query modes.
	var tunnel_visual_acceptance := false
	var sky_visual_acceptance := false
	var highway_visual_acceptance := false
	var foliage_visual_acceptance := false
	if OS.has_feature("web"):
		var acceptance_query := str(JavaScriptBridge.eval("window.location.search"))
		tunnel_visual_acceptance = acceptance_query.contains("tunnel_north_acceptance=1") or acceptance_query.contains("tunnel_south_acceptance=1")
		sky_visual_acceptance = acceptance_query.contains("mshin_sky_acceptance=1")
		highway_visual_acceptance = acceptance_query.contains("highway_acceptance=1")
		foliage_visual_acceptance = acceptance_query.contains("foliage_acceptance=1")
	if sky_visual_acceptance:
		# The sky acceptance reload simulates an already-authenticated view;
		# initialize the same optional moon/star visuals normally started after
		# successful Google sign-in.
		DayNightWeatherManager.call_deferred("initialize_optional_celestial_visuals")
	if tunnel_visual_acceptance and is_instance_valid(world_presentation):
		var start_acceptance_fleet := Callable(HighwayTrafficManager, "start_initial_fleet")
		if world_presentation.has_signal("highway_ready"):
			if not world_presentation.is_connected("highway_ready", start_acceptance_fleet):
				world_presentation.connect("highway_ready", start_acceptance_fleet, CONNECT_ONE_SHOT)
			world_presentation.start_background_presentation()
		else:
			HighwayTrafficManager.call_deferred("start_initial_fleet")
	elif highway_visual_acceptance and is_instance_valid(world_presentation):
		# Camera-only acceptance reloads do not perform a real Google sign-in.
		# Start the same optional highway stage explicitly after the core city
		# readiness boundary, and only start traffic after its road geometry
		# exists. Calling the idempotent entry point now avoids a deferred call
		# being lost while the bootstrap scene is completing.
		var start_acceptance_fleet := Callable(HighwayTrafficManager, "start_initial_fleet")
		if world_presentation.has_signal("highway_ready"):
			if not world_presentation.is_connected("highway_ready", start_acceptance_fleet):
				world_presentation.connect("highway_ready", start_acceptance_fleet, CONNECT_ONE_SHOT)
		world_presentation.start_background_presentation()
		print("[GameBootstrap] Highway visual acceptance requested; geometry_ready=%s optional_started=%s" % [
			world_presentation.get("is_world_geometry_ready"),
			world_presentation.get("_optional_world_build_started")
		])
	elif foliage_visual_acceptance and is_instance_valid(world_presentation):
		# The foliage acceptance view is a fresh authenticated WebGL session.
		# Rebuild saved-city-aware locked-land vegetation as the normal
		# post-restore account callback does.
		world_presentation.call_deferred("build_authored_nature_after_restore")
	elif not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		world_presentation.call_deferred("build_authored_nature_after_restore")
		world_presentation.call_deferred("start_background_presentation")
		DayNightWeatherManager.call_deferred("initialize_optional_celestial_visuals")
		HighwayTrafficManager.call_deferred("start_initial_fleet")
	# Publish 100% for the critical city-ready boundary. Optional scenery is
	# deliberately excluded and cannot move the login progress backwards.
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinUpdateLoadingPhase === 'function') window.mshinUpdateLoadingPhase('Preparing your city and account sign-in',100);")
	StartupProfiler.end_stage("game.bootstrap", {"roads": get_node("World/RoadSystem").roads.size(), "buildings": BuildManager.buildings.size()})
	StartupProfiler.mark_ready()
	# Native builds have no Google login reveal gate; their playable boundary is
	# the completed local city restore and essential world geometry.
	if not OS.has_feature("web"):
		StartupProfiler.mark_playable({"platform": "native", "authenticated": PlayerAccountManager.is_authenticated()})
		AudioManager.start_background_music()
	# Hold the startup bar at 70% and keep the city hidden until Google login
	# and the account-specific cloud profile have both been restored.
	if OS.has_feature("web"):
		# Reveal the login surface immediately at the ready boundary. The secure
		# nonce request and Google Identity Services initialization continue after
		# this message, without holding the login UI behind network latency.
		JavaScriptBridge.eval("window.parent.postMessage({type:'mshin-login-ready'}, window.location.origin);")
		# Direct WebGL benchmark/export pages have no top-level launcher Play
		# event. Keep their explicit acceptance flow, while normal launcher
		# sessions start Google sign-in from the actual Play gesture.
		var standalone_web := bool(JavaScriptBridge.eval("window.parent === window"))
		if standalone_web:
			PlayerAccountManager.begin_google_sign_in(PlayerAccountManager.should_auto_sign_in())
	# The authenticated callback completes the remaining 30% and reveals the city.
	# Start the cinematic fly-in only after account/save restoration.
	var camera_controller := get_node_or_null("CameraRig")
	if is_instance_valid(camera_controller) and camera_controller.has_method("play_startup_intro"):
		camera_controller.play_startup_intro()



func _mark_first_render() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinMarkFirstRender === 'function') window.mshinMarkFirstRender();")
