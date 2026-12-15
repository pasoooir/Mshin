extends SceneTree

func _initialize() -> void:
	var script := load("res://scripts/ui/HUD.gd") as Script
	if script == null or not script.can_instantiate():
		push_error("[WeatherUIContractSmoke] HUD script could not be loaded")
		quit(1)
		return

	var hud: CanvasLayer = script.new() as CanvasLayer
	var top_right := VBoxContainer.new()
	top_right.name = "TopRight"
	hud.add_child(top_right)
	for method_name in ["_build_weather_controls", "_on_weather_button_pressed", "_on_weather_selected", "_on_weather_changed"]:
		if not hud.has_method(method_name):
			push_error("[WeatherUIContractSmoke] Missing weather UI method: " + method_name)
			hud.free()
			quit(1)
			return

	hud.call("_build_weather_controls")
	var button := top_right.get_node_or_null("WeatherButton") as Button
	var panel := hud.get_node_or_null("WeatherSelectionPanel") as PanelContainer
	if not is_instance_valid(button) or not is_instance_valid(panel):
		push_error("[WeatherUIContractSmoke] Weather button or selection panel was not created")
		hud.free()
		quit(1)
		return
	if button.text != "Weather: Clear" or panel.visible:
		push_error("[WeatherUIContractSmoke] Weather UI must start in the closed clear state")
		hud.free()
		quit(1)
		return

	hud.call("_on_weather_button_pressed")
	if not panel.visible:
		push_error("[WeatherUIContractSmoke] Weather button must open the selection panel")
		hud.free()
		quit(1)
		return
	hud.call("_on_weather_changed", "rain")
	if button.text != "Weather: Rain" or panel.visible:
		push_error("[WeatherUIContractSmoke] Weather state must update the button and close the panel")
		hud.free()
		quit(1)
		return

	hud.free()
	print("[WeatherUIContractSmoke] PASS")
	quit(0)
