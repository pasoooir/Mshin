extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var manager := root.get_node_or_null("DayNightWeatherManager")
	if not is_instance_valid(manager):
		push_error("[DayNightCycleSmoke] DayNightWeatherManager autoload is missing")
		quit(1)
		return

	var scene_root := Node3D.new()
	scene_root.name = "DayNightSmokeRoot"
	var world := Node3D.new()
	world.name = "World"
	scene_root.add_child(world)
	var key_light := DirectionalLight3D.new()
	key_light.name = "DirectionalLight3D"
	key_light.shadow_enabled = true
	world.add_child(key_light)
	var fill_light := DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.shadow_enabled = false
	world.add_child(fill_light)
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
	root.add_child(scene_root)

	if not manager.bind_to_scene(scene_root) or not manager.is_system_bound():
		push_error("[DayNightCycleSmoke] Manager failed to bind to the production scene contract")
		quit(1)
		return

	manager.set_cycle_enabled(false)
	manager.set_time_hours(12.0)
	if key_light.light_energy < 1.0 or environment.ambient_light_energy < 0.6:
		push_error("[DayNightCycleSmoke] Noon must restore strong daylight and ambient illumination")
		quit(1)
		return
	var noon_top: Color = (sky.sky_material as ProceduralSkyMaterial).sky_top_color

	manager.set_time_hours(0.0)
	if key_light.light_energy > 0.1 or environment.ambient_light_energy < 0.1:
		push_error("[DayNightCycleSmoke] Midnight must dim the sun without blacking out ambient visibility")
		quit(1)
		return
	var midnight_top: Color = (sky.sky_material as ProceduralSkyMaterial).sky_top_color
	if noon_top.is_equal_approx(midnight_top):
		push_error("[DayNightCycleSmoke] Sky palette must visibly differ between noon and midnight")
		quit(1)
		return
	if fill_light.shadow_enabled:
		push_error("[DayNightCycleSmoke] Fill light must never allocate a second shadow map")
		quit(1)
		return

	print("[DayNightCycleSmoke] PASS")
	quit(0)
