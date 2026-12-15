extends SceneTree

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
	if not visuals.has_method("configure") or not visuals.has_method("update_time_of_day"):
		push_error("[CelestialVisualsSmoke] Moon and star update contract is incomplete")
		quit(1)
		return
	scene_root.add_child(visuals)
	visuals.call("configure", scene_root)
	visuals.call("update_time_of_day", 0.0, 0.0, 0.0)

	var stars := visuals.get_node_or_null("StarField") as MultiMeshInstance3D
	var moon := visuals.get_node_or_null("Moon") as MeshInstance3D
	if not is_instance_valid(stars) or not is_instance_valid(moon):
		push_error("[CelestialVisualsSmoke] Starfield or moon mesh was not created")
		quit(1)
		return
	if not stars.visible or not moon.visible:
		push_error("[CelestialVisualsSmoke] Moon and stars must be visible at midnight")
		quit(1)
		return
	if stars.multimesh.instance_count != 144:
		push_error("[CelestialVisualsSmoke] Starfield must use one 144-instance MultiMesh batch")
		quit(1)
		return

	visuals.call("update_time_of_day", 12.0, 1.0, 0.0)
	if stars.visible or moon.visible:
		push_error("[CelestialVisualsSmoke] Moon and stars must fade out at noon")
		quit(1)
		return

	visuals.call("_process", 0.016)
	if visuals.global_position.distance_to(camera.global_position) > 0.01:
		push_error("[CelestialVisualsSmoke] Celestial visuals must follow the active camera")
		quit(1)
		return

	visuals.queue_free()
	scene_root.queue_free()
	print("[CelestialVisualsSmoke] PASS")
	quit(0)
