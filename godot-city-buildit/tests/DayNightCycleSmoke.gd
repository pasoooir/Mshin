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
	var presentation := (load("res://scripts/world/WorldPresentation.gd") as GDScript).new() as Node3D
	presentation.name = "WorldPresentation"
	world.add_child(presentation)
	# Exercise the exact production environment builder so cloud texture,
	# sky energy, fog and lower-hemisphere settings are all under test.
	presentation.call("_build_environment")
	var world_environment := presentation.get_node("WorldEnvironment") as WorldEnvironment
	var environment := world_environment.environment
	var sky := environment.sky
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
	if key_light.rotation_degrees.x >= 0.0:
		push_error("[DayNightCycleSmoke] Sun must be above the horizon at noon")
		quit(1)
		return
	var noon_top: Color = (sky.sky_material as ProceduralSkyMaterial).sky_top_color
	var noon_sky_material := sky.sky_material as ProceduralSkyMaterial
	var noon_sky_energy := noon_sky_material.sky_energy_multiplier
	if noon_sky_material.sky_cover == null:
		push_error("[DayNightCycleSmoke] Procedural cloud cover texture must be assigned")
		quit(1)
		return
	var initial_sky_rotation := environment.sky_rotation.y
	manager._process(1.0)
	if is_equal_approx(environment.sky_rotation.y, initial_sky_rotation):
		push_error("[DayNightCycleSmoke] Cloud layer must drift slowly with the environment")
		quit(1)
		return
	if noon_sky_material.ground_energy_multiplier >= noon_sky_material.sky_energy_multiplier:
		push_error("[DayNightCycleSmoke] Lower hemisphere must not be brighter than the sky")
		quit(1)
		return
	if noon_sky_material.ground_horizon_color.is_equal_approx(noon_sky_material.sky_horizon_color):
		push_error("[DayNightCycleSmoke] Ground hemisphere must remain distinct from the bright sky horizon")
		quit(1)
		return
	if environment.fog_density > 0.0004:
		push_error("[DayNightCycleSmoke] Atmospheric fog must not wash out the distant skyline")
		quit(1)
		return

	manager.set_time_hours(0.0)
	if key_light.light_energy > 0.1 or environment.ambient_light_energy < 0.1:
		push_error("[DayNightCycleSmoke] Midnight must dim the sun without blacking out ambient visibility")
		quit(1)
		return
	if key_light.rotation_degrees.x <= 0.0:
		push_error("[DayNightCycleSmoke] Sun must be below the horizon at midnight")
		quit(1)
		return
	var midnight_top: Color = (sky.sky_material as ProceduralSkyMaterial).sky_top_color
	var midnight_material := sky.sky_material as ProceduralSkyMaterial
	if midnight_material.sky_energy_multiplier >= noon_sky_energy:
		push_error("[DayNightCycleSmoke] Night sky energy must be lower than daytime")
		quit(1)
		return
	manager.set_time_hours(6.0)
	var sunrise_energy := key_light.light_energy
	var sunrise_horizon: Color = (sky.sky_material as ProceduralSkyMaterial).sky_horizon_color
	manager.set_time_hours(18.0)
	var sunset_energy := key_light.light_energy
	var sunset_horizon: Color = (sky.sky_material as ProceduralSkyMaterial).sky_horizon_color
	if sunrise_energy <= 0.015 or sunset_energy <= 0.015 or sunrise_horizon.is_equal_approx(midnight_top) or sunset_horizon.is_equal_approx(midnight_top):
		push_error("[DayNightCycleSmoke] Sunrise and sunset must retain twilight illumination and sky colors")
		quit(1)
		return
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
