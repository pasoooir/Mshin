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

	# Keep Web startup at the pre-auth progress ceiling until core world geometry
	# and local save restoration are complete. PlayerAccountManager releases the
	# final authenticated segment after its account and save-readiness checks.
	var world_presentation := get_node_or_null("World/WorldPresentation")
	if is_instance_valid(world_presentation):
		StartupProfiler.begin_stage("game.wait_world_geometry")
		if not bool(world_presentation.get("is_world_geometry_ready")):
			await world_presentation.world_geometry_ready
		StartupProfiler.end_stage("game.wait_world_geometry", {"ready": bool(world_presentation.get("is_world_geometry_ready"))})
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
	StartupProfiler.begin_stage("blackworld.after_startup_intro")
	var camera_controller := get_node_or_null("CameraRig")
	if is_instance_valid(camera_controller) and camera_controller.has_method("play_startup_intro"):
		camera_controller.play_startup_intro()
	var audit_camera := get_viewport().get_camera_3d()
	var audit_world := get_node_or_null("World")
	var audit_presentation := audit_world.get_node_or_null("WorldPresentation") if is_instance_valid(audit_world) else null
	var audit_world_environment := audit_presentation.get_node_or_null("WorldEnvironment") as WorldEnvironment if is_instance_valid(audit_presentation) else null
	var audit_environment := audit_world_environment.environment if is_instance_valid(audit_world_environment) else null
	var audit_viewport_environment := get_viewport().world_3d.environment if get_viewport().world_3d != null else null
	var audit_key_light := audit_world.get_node_or_null("DirectionalLight3D") as DirectionalLight3D if is_instance_valid(audit_world) else null
	var audit_terrain := audit_presentation.get_node_or_null("NaturalTerrain") as MeshInstance3D if is_instance_valid(audit_presentation) else null
	var audit_terrain_material := audit_terrain.material_override if is_instance_valid(audit_terrain) else null
	var audit_terrain_aabb := audit_terrain.get_aabb() if is_instance_valid(audit_terrain) else AABB()
	StartupProfiler.end_stage("blackworld.after_startup_intro", {
		"camera": {
			"current": audit_camera.current if is_instance_valid(audit_camera) else false,
			"position": audit_camera.global_position if is_instance_valid(audit_camera) else Vector3.ZERO,
			"forward": -audit_camera.global_transform.basis.z if is_instance_valid(audit_camera) else Vector3.ZERO,
			"fov": audit_camera.fov if is_instance_valid(audit_camera) else 0.0,
			"cull_mask": audit_camera.cull_mask if is_instance_valid(audit_camera) else 0,
			"camera_environment_override": is_instance_valid(audit_camera) and is_instance_valid(audit_camera.environment),
			"rig_position": camera_controller.global_position if is_instance_valid(camera_controller) else Vector3.ZERO,
			"zoom": float(camera_controller.get("current_zoom")) if is_instance_valid(camera_controller) else 0.0
		},
		"environment": {
			"valid": is_instance_valid(audit_environment),
			"viewport_environment_matches": is_instance_valid(audit_environment) and audit_environment == audit_viewport_environment,
			"viewport_environment_valid": is_instance_valid(audit_viewport_environment),
			"background_mode": audit_environment.background_mode if is_instance_valid(audit_environment) else -1,
			"ambient_source": audit_environment.ambient_light_source if is_instance_valid(audit_environment) else -1,
			"ambient_energy": audit_environment.ambient_light_energy if is_instance_valid(audit_environment) else 0.0,
			"ambient_color": audit_environment.ambient_light_color if is_instance_valid(audit_environment) else Color.BLACK,
			"sky_valid": is_instance_valid(audit_environment.sky) if is_instance_valid(audit_environment) else false,
			"sky_top": (audit_environment.sky.sky_material as ProceduralSkyMaterial).sky_top_color if is_instance_valid(audit_environment) and is_instance_valid(audit_environment.sky) and audit_environment.sky.sky_material is ProceduralSkyMaterial else Color.BLACK,
			"sky_horizon": (audit_environment.sky.sky_material as ProceduralSkyMaterial).sky_horizon_color if is_instance_valid(audit_environment) and is_instance_valid(audit_environment.sky) and audit_environment.sky.sky_material is ProceduralSkyMaterial else Color.BLACK
		},
		"key_light": {
			"valid": is_instance_valid(audit_key_light),
			"visible": audit_key_light.is_visible_in_tree() if is_instance_valid(audit_key_light) else false,
			"energy": audit_key_light.light_energy if is_instance_valid(audit_key_light) else 0.0,
			"shadow_enabled": audit_key_light.shadow_enabled if is_instance_valid(audit_key_light) else false
		},
		"terrain": {
			"valid": is_instance_valid(audit_terrain),
			"visible": audit_terrain.is_visible_in_tree() if is_instance_valid(audit_terrain) else false,
			"layers": audit_terrain.layers if is_instance_valid(audit_terrain) else 0,
			"surface_count": audit_terrain.mesh.get_surface_count() if is_instance_valid(audit_terrain) and is_instance_valid(audit_terrain.mesh) else 0,
			"world_center": audit_terrain.global_transform * audit_terrain_aabb.get_center() if is_instance_valid(audit_terrain) else Vector3.ZERO,
			"bounds_size": audit_terrain_aabb.size,
			"material_class": audit_terrain_material.get_class() if is_instance_valid(audit_terrain_material) else "none",
			"snow_coverage": audit_terrain_material.get_shader_parameter("snow_coverage") if audit_terrain_material is ShaderMaterial else -1.0,
			"wetness": audit_terrain_material.get_shader_parameter("wetness") if audit_terrain_material is ShaderMaterial else -1.0
		}
	})



func _mark_first_render() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (typeof window.mshinMarkFirstRender === 'function') window.mshinMarkFirstRender();")


func _log_black_world_runtime_state(stage_name: String) -> void:
	var world := get_node_or_null("World")
	var presentation := world.get_node_or_null("WorldPresentation") if is_instance_valid(world) else null
	var camera := get_viewport().get_camera_3d()
	var world_environment := presentation.get_node_or_null("WorldEnvironment") as WorldEnvironment if is_instance_valid(presentation) else null
	var environment := world_environment.environment if is_instance_valid(world_environment) else null
	var key_light := world.get_node_or_null("DirectionalLight3D") as DirectionalLight3D if is_instance_valid(world) else null
	var mesh_count := 0
	var visible_mesh_count := 0
	var mesh_inventory: Array[Dictionary] = []
	var scene_mesh_count := 0
	var scene_visible_mesh_count := 0
	var pending: Array[Node] = [get_tree().current_scene] if is_instance_valid(get_tree().current_scene) else []
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		for child in node.get_children():
			pending.append(child)
		if node is GeometryInstance3D:
			scene_mesh_count += 1
			if node.visible and node.is_visible_in_tree():
				scene_visible_mesh_count += 1
			if node is MeshInstance3D and mesh_inventory.size() < 80:
				var mesh_node := node as MeshInstance3D
				var bounds := mesh_node.get_aabb()
				var center := mesh_node.global_transform * bounds.get_center()
				var material := mesh_node.material_override
				if material == null and is_instance_valid(mesh_node.mesh) and mesh_node.mesh.get_surface_count() > 0:
					material = mesh_node.get_active_material(0)
				var material_info: Dictionary = {"class": material.get_class() if is_instance_valid(material) else "none"}
				if material is StandardMaterial3D:
					material_info["albedo"] = material.albedo_color
					material_info["shading_mode"] = material.shading_mode
					material_info["transparency"] = material.transparency
					material_info["emission_enabled"] = material.emission_enabled
					material_info["emission"] = material.emission
				elif material is ShaderMaterial and is_instance_valid(material.shader):
					var uniforms: Array = material.shader.get_shader_uniform_list()
					var params: Dictionary = {}
					for uniform in uniforms:
						var uniform_name := str(uniform.get("name", ""))
						if uniform_name.to_lower().contains("color") or uniform_name.to_lower().contains("albedo") or uniform_name.to_lower().contains("snow") or uniform_name.to_lower().contains("alpha") or uniform_name.to_lower().contains("bright"):
							params[uniform_name] = material.get_shader_parameter(uniform_name)
					material_info["shader_params"] = params
				mesh_inventory.append({
					"name": str(mesh_node.get_path()),
					"visible": mesh_node.visible and mesh_node.is_visible_in_tree(),
					"layers": mesh_node.layers,
					"surface_count": mesh_node.mesh.get_surface_count() if is_instance_valid(mesh_node.mesh) else 0,
					"world_center": center,
					"bounds_size": bounds.size,
					"in_camera_frustum": (not camera.is_position_behind(center) and Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).has_point(camera.unproject_position(center))) if is_instance_valid(camera) else false,
					"material": material_info
				})
			if node == presentation:
				mesh_count = 0
				visible_mesh_count = 0
				var presentation_pending: Array[Node] = [presentation]
				while not presentation_pending.is_empty():
					var presentation_node: Node = presentation_pending.pop_back()
					for child in presentation_node.get_children():
						presentation_pending.append(child)
					if presentation_node is GeometryInstance3D:
						mesh_count += 1
						if presentation_node.visible and presentation_node.is_visible_in_tree():
							visible_mesh_count += 1
	var state := {
		"stage": stage_name,
		"camera": {
			"name": camera.name if is_instance_valid(camera) else "",
			"current": camera.current if is_instance_valid(camera) else false,
			"visible": camera.is_visible_in_tree() if is_instance_valid(camera) else false,
			"position": camera.global_position if is_instance_valid(camera) else Vector3.ZERO,
			"forward": -camera.global_transform.basis.z if is_instance_valid(camera) else Vector3.ZERO,
			"fov": camera.fov if is_instance_valid(camera) else 0.0,
			"near": camera.near if is_instance_valid(camera) else 0.0,
			"far": camera.far if is_instance_valid(camera) else 0.0,
			"cull_mask": camera.cull_mask if is_instance_valid(camera) else 0,
			"viewport_size": get_viewport().get_visible_rect().size,
			"world_matches_viewport": camera.get_world_3d() == get_viewport().world_3d if is_instance_valid(camera) else false
		},
		"scene_meshes": {"count": scene_mesh_count, "visible_count": scene_visible_mesh_count, "inventory": mesh_inventory},
		"presentation": {
			"valid": is_instance_valid(presentation),
			"visible": presentation.is_visible_in_tree() if is_instance_valid(presentation) else false,
			"mesh_count": mesh_count,
			"visible_mesh_count": visible_mesh_count
		},
		"environment": {
			"valid": is_instance_valid(environment),
			"background_mode": environment.background_mode if is_instance_valid(environment) else -1,
			"ambient_source": environment.ambient_light_source if is_instance_valid(environment) else -1,
			"ambient_energy": environment.ambient_light_energy if is_instance_valid(environment) else 0.0,
			"ambient_color": environment.ambient_light_color if is_instance_valid(environment) else Color.BLACK,
			"sky_valid": is_instance_valid(environment.sky) if is_instance_valid(environment) else false,
			"fog_enabled": environment.fog_enabled if is_instance_valid(environment) else false
		},
		"key_light": {
			"valid": is_instance_valid(key_light),
			"visible": key_light.is_visible_in_tree() if is_instance_valid(key_light) else false,
			"energy": key_light.light_energy if is_instance_valid(key_light) else 0.0,
			"rotation": key_light.global_rotation_degrees if is_instance_valid(key_light) else Vector3.ZERO,
			"shadow_enabled": key_light.shadow_enabled if is_instance_valid(key_light) else false
		}
	}
	print("[BlackWorldRuntimeAudit] " + JSON.stringify(state))
