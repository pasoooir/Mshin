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
	# Exercise the same coastal biome configuration that runs in production.
	# This previously changed BG_SKY to BG_COLOR and bypassed every dynamic sky update.
	var coastal_biome := (load("res://scripts/world/CoastalBiome.gd") as GDScript).new() as Node3D
	coastal_biome.name = "CoastalBiomeSmoke"
	coastal_biome.set("_world_presentation", presentation)
	presentation.add_child(coastal_biome)
	coastal_biome.call("_configure_environment")
	var generated_cloud_cover := (sky.sky_material as ProceduralSkyMaterial).sky_cover
	presentation.call("_restore_sky_environment_contract")
	if generated_cloud_cover == null or (sky.sky_material as ProceduralSkyMaterial).sky_cover != generated_cloud_cover:
		push_error("[DayNightCycleSmoke] Environment restoration must preserve the generated procedural cloud cover")
		quit(1)
		return
	if environment.background_mode != Environment.BG_SKY:
		push_error("[DayNightCycleSmoke] CoastalBiome must preserve the production BG_SKY background")
		quit(1)
		return
	if environment.ambient_light_source != Environment.AMBIENT_SOURCE_SKY:
		push_error("[DayNightCycleSmoke] CoastalBiome must keep ambient lighting linked to the sky")
		quit(1)
		return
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
	# ProceduralSkyMaterial adds sky_cover RGB to the base sky. Clear texels
	# must be black; an alpha-only white mask washes the whole sky to white.
	var cloud_image := noon_sky_material.sky_cover.get_image()
	var cloud_min := 1.0
	var cloud_max := 0.0
	var cloud_alpha_min := 1.0
	for y in range(cloud_image.get_height()):
		for x in range(cloud_image.get_width()):
			var pixel := cloud_image.get_pixel(x, y)
			var intensity := (pixel.r + pixel.g + pixel.b) / 3.0
			cloud_min = minf(cloud_min, intensity)
			cloud_max = maxf(cloud_max, intensity)
			cloud_alpha_min = minf(cloud_alpha_min, pixel.a)
	if cloud_min > 0.05 or cloud_max < 0.08 or cloud_max > 0.25 or cloud_alpha_min < 0.99:
		push_error("[DayNightCycleSmoke] Sky cover must encode restrained cloud radiance in RGB with opaque alpha; min=%.3f max=%.3f alpha_min=%.3f" % [cloud_min, cloud_max, cloud_alpha_min])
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
	if key_light.light_energy > 0.1 or environment.ambient_light_energy < 0.5:
		push_error("[DayNightCycleSmoke] Midnight must dim the sun while retaining readable ambient illumination")
		quit(1)
		return
	if environment.ambient_light_source != Environment.AMBIENT_SOURCE_COLOR:
		push_error("[DayNightCycleSmoke] Midnight surface lighting must not be sampled from the near-black sky")
		quit(1)
		return
	if environment.ambient_light_color.r < 0.40 or environment.ambient_light_color.b < 0.50:
		push_error("[DayNightCycleSmoke] Midnight ambient fill must retain a visible cool-blue color")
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
	if midnight_material.sky_cover_modulate.r >= 0.2 or midnight_material.sky_cover_modulate.g >= 0.25:
		push_error("[DayNightCycleSmoke] Cloud cover must be dimmed with the sky at midnight")
		quit(1)
		return
	manager.set_time_hours(7.0)
	var sunrise_energy := key_light.light_energy
	var sunrise_horizon: Color = (sky.sky_material as ProceduralSkyMaterial).sky_horizon_color
	if sunrise_horizon.r <= sunrise_horizon.b:
		push_error("[DayNightCycleSmoke] 07:00 must retain a warm sunrise horizon")
		quit(1)
		return
	if MshinCelestialVisuals.get_star_visibility(0.074) > 0.01 or MshinCelestialVisuals.get_star_visibility(0.0) < 0.99:
		push_error("[DayNightCycleSmoke] Stars must remain hidden through sunset and be fully visible at midnight")
		quit(1)
		return
	manager.set_time_hours(18.0)
	var sunset_energy := key_light.light_energy
	var sunset_horizon: Color = (sky.sky_material as ProceduralSkyMaterial).sky_horizon_color
	if sunrise_energy <= 0.015 or sunset_energy <= 0.015 or sunrise_horizon.is_equal_approx(midnight_top) or sunset_horizon.is_equal_approx(midnight_top) or sunset_horizon.r <= sunset_horizon.b:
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
