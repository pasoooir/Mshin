extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var manager := root.get_node_or_null("DayNightWeatherManager")
	if not is_instance_valid(manager):
		push_error("[NightBuildingLightsSmoke] DayNightWeatherManager is missing")
		quit(1)
		return

	var scene_root := Node3D.new()
	var world := Node3D.new()
	world.name = "World"
	scene_root.add_child(world)
	var key_light := DirectionalLight3D.new()
	key_light.name = "DirectionalLight3D"
	world.add_child(key_light)
	var presentation := Node3D.new()
	presentation.name = "WorldPresentation"
	world.add_child(presentation)
	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	environment.sky = sky
	world_environment.environment = environment
	presentation.add_child(world_environment)
	var window_lights := Node3D.new()
	window_lights.name = "NightWindowLights"
	window_lights.visible = false
	window_lights.add_to_group("mshin_night_windows")
	scene_root.add_child(window_lights)
	root.add_child(scene_root)

	if not manager.bind_to_scene(scene_root):
		push_error("[NightBuildingLightsSmoke] Manager failed to bind")
		quit(1)
		return
	manager.set_cycle_enabled(false)
	manager.set_time_hours(12.0)
	if window_lights.visible or manager.is_night_time():
		push_error("[NightBuildingLightsSmoke] Window emissives must be off at noon")
		quit(1)
		return
	manager.set_time_hours(0.0)
	if not window_lights.visible or not manager.is_night_time():
		push_error("[NightBuildingLightsSmoke] Window emissives must turn on at midnight")
		quit(1)
		return
	manager.set_time_hours(12.0)
	if window_lights.visible:
		push_error("[NightBuildingLightsSmoke] Window emissives must turn off again at noon")
		quit(1)
		return

	print("[NightBuildingLightsSmoke] PASS")
	quit(0)
