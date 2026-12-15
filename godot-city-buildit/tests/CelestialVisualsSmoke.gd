extends SceneTree

func _initialize() -> void:
	var script := load("res://scripts/world/CelestialVisuals.gd") as Script
	if script == null or not script.can_instantiate():
		push_error("[CelestialVisualsSmoke] Celestial visual script could not be loaded")
		quit(1)
		return
	var instance: Node = script.new() as Node
	if not instance.has_method("configure") or not instance.has_method("update_time_of_day"):
		push_error("[CelestialVisualsSmoke] Moon and star update contract is incomplete")
		instance.free()
		quit(1)
		return
	instance.free()
	print("[CelestialVisualsSmoke] PASS")
	quit(0)
