extends SceneTree

func _initialize() -> void:
	var script := load("res://scripts/systems/RoadSystem.gd") as Script
	if script == null or not script.can_instantiate():
		push_error("[WeatherSurfaceSmoke] RoadSystem script could not be loaded")
		quit(1)
		return
	var roads = script.new()
	if not roads.has_method("set_weather_surface_state") or not roads.has_method("get_shared_asphalt_material"):
		push_error("[WeatherSurfaceSmoke] Road wetness API is incomplete")
		roads.free()
		quit(1)
		return

	roads.set_weather_surface_state("rain")
	var material: StandardMaterial3D = roads.get_shared_asphalt_material()
	if not is_equal_approx(material.roughness, 0.28) or not is_equal_approx(material.metallic_specular, 0.92):
		push_error("[WeatherSurfaceSmoke] Rain must make asphalt visibly wet and reflective")
		roads.free()
		quit(1)
		return
	roads.set_weather_surface_state("snow")
	if material.albedo_color.r < 0.80 or material.roughness < 0.80:
		push_error("[WeatherSurfaceSmoke] Snow must add a visible cool-white coating to road asphalt")
		roads.free()
		quit(1)
		return
	roads.set_weather_surface_state("clear")
	if not is_equal_approx(material.roughness, 0.97) or material.albedo_color != Color.WHITE:
		push_error("[WeatherSurfaceSmoke] Clear weather must restore dry asphalt")
		roads.free()
		quit(1)
		return
	roads.free()

	var presentation_script := load("res://scripts/world/WorldPresentation.gd") as Script
	if presentation_script == null or not presentation_script.can_instantiate():
		push_error("[WeatherSurfaceSmoke] WorldPresentation could not be loaded")
		quit(1)
		return
	var presentation: Node = presentation_script.new() as Node
	var terrain_material: ShaderMaterial = presentation.call("_create_natural_ground_material") as ShaderMaterial
	var highway_material := StandardMaterial3D.new()
	var water_material: ShaderMaterial = presentation.call("_create_water_material") as ShaderMaterial
	presentation.set("_terrain_material", terrain_material)
	presentation.set("_highway_asphalt_material", highway_material)
	presentation.set("_water_material", water_material)
	presentation.call("set_weather_surface_state", "snow")
	var snow_water_tint: Vector3 = water_material.get_shader_parameter("weather_tint")
	var snow_impact_intensity: float = water_material.get_shader_parameter("snow_intensity")
	if not is_equal_approx(float(terrain_material.get_shader_parameter("snow_coverage")), 1.0) or highway_material.albedo_color != Color("#D6E0E7") or snow_water_tint.x >= 1.0 or snow_impact_intensity < 0.8:
		push_error("[WeatherSurfaceSmoke] Snow must cover terrain and highway surfaces")
		presentation.free()
		quit(1)
		return
	presentation.call("set_weather_surface_state", "rain")
	var rain_water_roughness: float = water_material.get_shader_parameter("weather_roughness")
	var rain_reflection: float = water_material.get_shader_parameter("sun_reflection_strength")
	var rain_impact_intensity: float = water_material.get_shader_parameter("rain_intensity")
	if rain_water_roughness <= 0.0 or rain_reflection >= 1.0 or rain_impact_intensity < 0.65 or float(terrain_material.get_shader_parameter("wetness")) <= 0.0:
		push_error("[WeatherSurfaceSmoke] Rain must visibly roughen the ocean, soften reflections and enable animated impact rings")
		presentation.free()
		quit(1)
		return
	presentation.call("set_weather_surface_state", "clear")
	if float(terrain_material.get_shader_parameter("snow_coverage")) != 0.0 or float(terrain_material.get_shader_parameter("wetness")) != 0.0 or highway_material.albedo_color != Color.WHITE or water_material.get_shader_parameter("weather_tint") != Vector3.ONE or float(water_material.get_shader_parameter("rain_intensity")) != 0.0:
		push_error("[WeatherSurfaceSmoke] Clear weather must remove accumulated snow tint and disable ocean rain impacts")
		presentation.free()
		quit(1)
		return
	presentation.free()
	print("[WeatherSurfaceSmoke] PASS")
	quit(0)
