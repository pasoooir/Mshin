extends SceneTree

## Headless-safe contract and visibility-curve checks for celestial visuals.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var script := load("res://scripts/world/CelestialVisuals.gd") as Script
	if script == null or not script.can_instantiate():
		push_error("[CelestialVisualsSmoke] Celestial visual script could not be loaded")
		quit(1)
		return

	var visuals_source := FileAccess.get_file_as_string("res://scripts/world/CelestialVisuals.gd")
	for invalid_accessor in ["_sun_halo.material", "_moon_halo.material"]:
		if visuals_source.contains(invalid_accessor):
			push_error("[CelestialVisualsSmoke] MeshInstance3D halo material must be read from its Mesh resource: " + invalid_accessor)
			quit(1)
			return
	for required_accessor in ["(_sun_halo.mesh as QuadMesh).material", "(_moon_halo.mesh as QuadMesh).material"]:
		if not visuals_source.contains(required_accessor):
			push_error("[CelestialVisualsSmoke] Celestial halo material binding is missing: " + required_accessor)
			quit(1)
			return

	var scene_root := Node3D.new()
	root.add_child(scene_root)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	scene_root.add_child(camera)
	camera.global_position = Vector3(12.0, 18.0, 24.0)

	var visuals: Node3D = script.new() as Node3D
	if not visuals.has_method("configure") or not visuals.has_method("update_time_of_day") or not visuals.has_method("get_sun_visibility") or not visuals.has_method("get_star_visibility") or not visuals.has_method("get_moon_visibility") or not visuals.has_method("get_sun_direction") or not visuals.has_method("get_moon_direction"):
		push_error("[CelestialVisualsSmoke] Moon and star update contract is incomplete")
		quit(1)
		return
	scene_root.add_child(visuals)
	visuals.call("configure", scene_root)
	visuals.call("update_time_of_day", 0.0, 0.0, 0.0)

	var sun_night: float = visuals.call("get_sun_visibility", 0.0)
	var sun_dawn: float = visuals.call("get_sun_visibility", 0.35)
	var sun_noon: float = visuals.call("get_sun_visibility", 1.0)
	var star_night: float = visuals.call("get_star_visibility", 0.0)
	var moon_night: float = visuals.call("get_moon_visibility", 0.0)
	var star_day: float = visuals.call("get_star_visibility", 1.0)
	var moon_day: float = visuals.call("get_moon_visibility", 1.0)
	var sun_7: Vector3 = visuals.call("get_sun_direction", 7.0)
	var sun_12: Vector3 = visuals.call("get_sun_direction", 12.0)
	var sun_18: Vector3 = visuals.call("get_sun_direction", 18.0)
	var sun_0: Vector3 = visuals.call("get_sun_direction", 0.0)
	var moon_0: Vector3 = visuals.call("get_moon_direction", 0.0)
	if sun_night > 0.01 or sun_dawn < 0.99 or sun_noon < 0.99 or star_night < 0.99 or moon_night < 0.99 or star_day > 0.01 or moon_day > 0.01:
		push_error("[CelestialVisualsSmoke] Moon and stars must fade in at night and out by noon")
		quit(1)
		return

	if sun_7.y <= 0.0 or sun_7.y >= 0.5 or sun_12.y < 0.9 or absf(sun_18.y) > 0.02 or sun_0.y >= 0.0 or absf(moon_0.y - 0.5) > 0.02:
		push_error("[CelestialVisualsSmoke] Solar and lunar bodies must follow realistic time-based elevations")
		quit(1)
		return
	for direction in [sun_7, sun_12, sun_18, sun_0, moon_0]:
		if absf(direction.length() - 1.0) > 0.001:
			push_error("[CelestialVisualsSmoke] Celestial direction vectors must be normalized")
			quit(1)
			return

	visuals.call("_process", 0.016)
	if visuals.global_position.distance_to(camera.global_position) > 0.01:
		push_error("[CelestialVisualsSmoke] Celestial visuals must follow the active camera")
		quit(1)
		return

	visuals.free()
	scene_root.free()
	print("[CelestialVisualsSmoke] PASS")
	quit(0)
