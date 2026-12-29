extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var manager := root.get_node_or_null("DayNightWeatherManager")
	if not is_instance_valid(manager):
		push_error("[WeatherEffectsSmoke] DayNightWeatherManager autoload is missing")
		quit(1)
		return

	var scene_root := Node3D.new()
	var world := Node3D.new()
	world.name = "World"
	scene_root.add_child(world)
	var key_light := DirectionalLight3D.new()
	key_light.name = "DirectionalLight3D"
	world.add_child(key_light)
	var fill_light := DirectionalLight3D.new()
	fill_light.name = "FillLight"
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
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	scene_root.add_child(camera)
	root.add_child(scene_root)

	if not manager.bind_to_scene(scene_root):
		push_error("[WeatherEffectsSmoke] Manager failed to bind")
		quit(1)
		return

	if not manager.set_weather("rain"):
		push_error("[WeatherEffectsSmoke] Rain preset could not be selected")
		quit(1)
		return
	var effects := scene_root.get_node_or_null("WeatherEffects")
	if not is_instance_valid(effects):
		push_error("[WeatherEffectsSmoke] Weather effects node was not created lazily")
		quit(1)
		return
	if not is_instance_valid(effects.get_node_or_null("RainParticles")) or not is_instance_valid(effects.get_node_or_null("SnowParticles")):
		push_error("[WeatherEffectsSmoke] Rain and snow particle emitters must both exist")
		quit(1)
		return

	camera.global_position = Vector3(0.0, 72.0, 0.0)
	effects.call("_update_emitter_geometry")
	var rain_particles := effects.get_node("RainParticles") as CPUParticles3D
	var snow_particles := effects.get_node("SnowParticles") as CPUParticles3D
	var snow_sphere := snow_particles.mesh as SphereMesh
	var snow_material := snow_sphere.material as StandardMaterial3D if is_instance_valid(snow_sphere) else null
	if not is_instance_valid(snow_sphere) or not is_instance_valid(snow_material):
		push_error("[WeatherEffectsSmoke] Snowflakes must use actual round SphereMesh geometry, not square billboards")
		quit(1)
		return
	if snow_sphere.radial_segments < 12 or snow_sphere.rings < 6 or not is_equal_approx(snow_sphere.height, snow_sphere.radius * 2.0):
		push_error("[WeatherEffectsSmoke] Snowflake geometry must be a smoothly tessellated sphere with a circular silhouette")
		quit(1)
		return
	if snow_material.billboard_mode != BaseMaterial3D.BILLBOARD_ENABLED:
		push_error("[WeatherEffectsSmoke] Snowflake round geometry must remain camera-facing")
		quit(1)
		return
	if float(effects.global_position.y) < 98.0 or rain_particles.lifetime < 3.5 or snow_particles.lifetime < 16.0:
		push_error("[WeatherEffectsSmoke] Precipitation must spawn above the camera and have enough lifetime to reach city/ocean elevation")
		quit(1)
		return
	if rain_particles.emission_box_extents.x < 30.0 or snow_particles.emission_box_extents.z < 30.0:
		push_error("[WeatherEffectsSmoke] Rain and snow footprints must cover the visible city and ocean area")
		quit(1)
		return
	effects.call("set_intensity", 0.60)
	if rain_particles.amount < 250 or snow_particles.amount < 180:
		push_error("[WeatherEffectsSmoke] Medium precipitation must remain clearly populated")
		quit(1)
		return
	var diagnostics: Dictionary = effects.call("get_visual_diagnostics")
	if float(diagnostics.get("emitter_height", 0.0)) < 98.0 or not bool(diagnostics.get("rain_emitting", false)):
		push_error("[WeatherEffectsSmoke] Runtime precipitation diagnostics must report active elevated rain")
		quit(1)
		return

	if not manager.set_weather("rain") or manager.current_weather != "rain":
		push_error("[WeatherEffectsSmoke] Rain preset could not be selected")
		quit(1)
		return
	if not manager.set_weather("snow") or manager.current_weather != "snow":
		push_error("[WeatherEffectsSmoke] Snow preset could not be selected")
		quit(1)
		return
	if not manager.set_weather("fog") or float(effects.get("_target_fog_density_boost")) <= 0.0:
		push_error("[WeatherEffectsSmoke] Fog preset must increase atmospheric density")
		quit(1)
		return
	if not manager.set_weather("clear") or float(effects.get("_target_fog_density_boost")) != 0.0:
		push_error("[WeatherEffectsSmoke] Clear preset must remove weather fog")
		quit(1)
		return
	if manager.set_weather("hail") or manager.current_weather != "clear":
		push_error("[WeatherEffectsSmoke] Unsupported weather values must be rejected")
		quit(1)
		return

	print("[WeatherEffectsSmoke] PASS")
	quit(0)
