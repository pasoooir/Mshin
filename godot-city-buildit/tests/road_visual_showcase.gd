extends "res://scripts/GameBootstrap.gd"

func _restore_city() -> void:
	# Deterministic, disposable visual fixture: never load or overwrite a player's save.
	await get_tree().process_frame
	SaveManager.persistence_ready = true
	var road_system = get_node_or_null("World/RoadSystem")
	if road_system == null:
		push_error("[RoadVisualShowcase] RoadSystem node is missing")
		return
	road_system.clear_roads()
	var road_cells: Array[Vector2i] = []
	# The showcase road must be logically connected to the permanent Gateway.
	# A disconnected decorative road has no valid residential road access.
	for x in range(-23, 10):
		road_cells.append(Vector2i(x, -1))
	for cell in road_cells:
		if not road_system.restore_road(cell):
			push_error("[RoadVisualShowcase] Could not restore showcase road cell %s" % cell)
			return
	road_system.invalidate_road_connectivity_cache()
	road_system.call("_refresh_all_road_render_chunks")

	# Place homes on the north sidewalk frontage. The opposite frontage is separated
	# from this one-way starter access corridor by its graph-only shadow lane.
	# Use normal player placement rules: land ownership, surface clearance and access.
	var placed_houses := 0
	for house_cell in [Vector2i(-6, -4), Vector2i(3, -4), Vector2i(-2, -4)]:
		if BuildManager.place_building(house_cell, "residential_1", 1, "complete", -1, false):
			placed_houses += 1
		else:
			push_error("[RoadVisualShowcase] Expected residential plot to be placeable at %s; road access or plot reservation is invalid" % house_cell)
			return

	var camera_rig := get_node_or_null("CameraRig")
	var camera := get_node_or_null("CameraRig/Camera3D") as Camera3D
	if camera_rig:
		camera_rig.set_process(false)
		camera_rig.set_physics_process(false)
	if camera:
		camera.set_process(false)
		camera.set_physics_process(false)
		camera.global_position = Vector3(0.0, 27.0, 35.0)
		camera.look_at(Vector3(0.0, 0.0, 0.0), Vector3.UP)
		camera.current = true

	var tutorial := get_node_or_null("TutorialGuide")
	if tutorial:
		tutorial.set_process(false)
		tutorial.hide()
	var status := get_node_or_null("HUD/StatusLabel") as Label
	if status:
		status.text = "ROAD VISUAL SHOWCASE  |  LEVEL 1  |  %d HOUSES" % placed_houses
	if placed_houses != 3:
		push_error("[RoadVisualShowcase] Expected 3 residential buildings, placed %d" % placed_houses)
		return
	print("[RoadVisualShowcase] READY roads=%d houses=%d" % [road_cells.size(), placed_houses])
