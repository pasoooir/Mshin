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
	roads.set_weather_surface_state("clear")
	if not is_equal_approx(material.roughness, 0.97):
		push_error("[WeatherSurfaceSmoke] Clear weather must restore dry asphalt")
		roads.free()
		quit(1)
		return
	roads.free()
	print("[WeatherSurfaceSmoke] PASS")
	quit(0)
