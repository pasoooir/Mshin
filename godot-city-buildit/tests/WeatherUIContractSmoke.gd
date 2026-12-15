extends SceneTree

func _initialize() -> void:
	var script := load("res://scripts/ui/HUD.gd") as Script
	if script == null or not script.can_instantiate():
		push_error("[WeatherUIContractSmoke] HUD script could not be loaded")
		quit(1)
		return
	var hud := script.new()
	for method_name in ["_build_weather_controls", "_on_weather_button_pressed", "_on_weather_selected", "_on_weather_changed"]:
		if not hud.has_method(method_name):
			push_error("[WeatherUIContractSmoke] Missing weather UI method: " + method_name)
			hud.free()
			quit(1)
			return
	hud.free()
	print("[WeatherUIContractSmoke] PASS")
	quit(0)
