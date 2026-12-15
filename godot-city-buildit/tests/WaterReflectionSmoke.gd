extends SceneTree

func _initialize() -> void:
	var script := load("res://scripts/world/WorldPresentation.gd") as Script
	if script == null or not script.can_instantiate():
		push_error("[WaterReflectionSmoke] WorldPresentation script could not be loaded")
		quit(1)
		return

	var presentation: Node = script.new() as Node
	if not presentation.has_method("_create_water_material"):
		push_error("[WaterReflectionSmoke] Water material factory is missing")
		presentation.free()
		quit(1)
		return
	var material: ShaderMaterial = presentation.call("_create_water_material") as ShaderMaterial
	if not is_instance_valid(material) or not is_instance_valid(material.shader):
		push_error("[WaterReflectionSmoke] Water shader material could not be created")
		presentation.free()
		quit(1)
		return
	var shader_code := material.shader.code
	if not shader_code.contains("void light()") or not shader_code.contains("SPECULAR_LIGHT") or not shader_code.contains("LIGHT_COLOR") or not shader_code.contains("uniform float sun_reflection_strength") or not shader_code.contains("weather_roughness"):
		push_error("[WaterReflectionSmoke] Ocean shader must calculate directional sun reflections and support weather response")
		presentation.free()
		quit(1)
		return

	presentation.free()
	print("[WaterReflectionSmoke] PASS")
	quit(0)

