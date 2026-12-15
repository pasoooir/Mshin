extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var manager := root.get_node_or_null("DayNightWeatherManager")
	if not is_instance_valid(manager):
		push_error("[NightBuildingLightsSmoke] DayNightWeatherManager is missing")
		quit(1)
		return

	var scene_root := Node3D.new()
	var world := Node3D.new()
	world.name = "World"
	scene_root.add_child(world)
	var key_light := DirectionalLight3D.new()
	key_light.name = "DirectionalLight3D"
	world.add_child(key_light)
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

	# Exercise the real Building implementation instead of a placeholder
	# group node, verifying an actual emissive MultiMesh window set.
	var building_script := load("res://scripts/buildings/Building.gd") as Script
	if building_script == null or not building_script.can_instantiate():
		push_error("[NightBuildingLightsSmoke] Building script could not be loaded")
		quit(1)
		return
	var building := building_script.new() as Node3D
	building.name = "NightWindowSmokeBuilding"
	building.set("building_id", "night-window-smoke-apartment")
	building.set("upgrade_stage", 3)
	for child_name in ["MeshRoot", "ScaffoldRoot", "HardHat"]:
		var child := Node3D.new()
		child.name = child_name
		building.add_child(child)
	scene_root.add_child(building)
	building.call("_create_night_window_lights", 4.0, 4.0, "residential", "apartment")
	var window_lights := building.get_node_or_null("NightWindowLights") as MultiMeshInstance3D
	if not is_instance_valid(window_lights) or not is_instance_valid(window_lights.multimesh) or window_lights.multimesh.instance_count < 10:
		push_error("[NightBuildingLightsSmoke] Real residential building must create a populated window MultiMesh")
		quit(1)
		return
	var window_material := (window_lights.multimesh.mesh as QuadMesh).material as StandardMaterial3D
	if not is_instance_valid(window_material) or not window_material.emission_enabled or window_material.emission_energy_multiplier <= 0.0:
		push_error("[NightBuildingLightsSmoke] Building windows must use an emissive material")
		quit(1)
		return
	root.add_child(scene_root)

	if not manager.bind_to_scene(scene_root):
		push_error("[NightBuildingLightsSmoke] Manager failed to bind")
		quit(1)
		return
	manager.set_cycle_enabled(false)
	manager.set_time_hours(12.0)
	if window_lights.visible or manager.is_night_time():
		push_error("[NightBuildingLightsSmoke] Window emissives must be off at noon")
		quit(1)
		return
	manager.set_time_hours(0.0)
	if not window_lights.visible or not manager.is_night_time():
		push_error("[NightBuildingLightsSmoke] Window emissives must turn on at midnight")
		quit(1)
		return
	manager.set_time_hours(12.0)
	if window_lights.visible:
		push_error("[NightBuildingLightsSmoke] Window emissives must turn off again at noon")
		quit(1)
		return

	print("[NightBuildingLightsSmoke] PASS")
	quit(0)
