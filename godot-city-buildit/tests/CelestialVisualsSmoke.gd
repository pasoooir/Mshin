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

	var scene_root := Node3D.new()
	root.add_child(scene_root)
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	scene_root.add_child(camera)
	camera.global_position = Vector3(12.0, 18.0, 24.0)

	var visuals: Node3D = script.new() as Node3D
	if not visuals.has_method("configure") or not visuals.has_method("update_time_of_day") or not visuals.has_method("get_sun_visibility") or not visuals.has_method("get_star_visibility") or not visuals.has_method("get_moon_visibility"):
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
	if sun_night > 0.01 or sun_dawn < 0.99 or sun_noon < 0.99 or star_night < 0.99 or moon_night < 0.99 or star_day > 0.01 or moon_day > 0.01:
		push_error("[CelestialVisualsSmoke] Moon and stars must fade in at night and out by noon")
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
