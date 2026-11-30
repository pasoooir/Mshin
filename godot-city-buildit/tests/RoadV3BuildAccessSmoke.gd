extends SceneTree

const RoadSystem = preload("res://scripts/roads_v3/RoadSystemV3.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := Node3D.new()
	scene.name = "RoadV3BuildAccessTestScene"
	var world := Node3D.new()
	world.name = "World"
	scene.add_child(world)
	var roads := RoadSystem.new()
	roads.name = "RoadSystem"
	roads.set_render_scene_nodes_enabled(false)
	world.add_child(roads)
	get_root().add_child(scene)
	current_scene = scene
	assert(roads.get_path_count() >= 6)

	var frontage_points := PackedVector3Array([
		Vector3(-16.5, 0.175, 0.0),
		Vector3(1.0, 0.175, -1.0)
	])
	var widths := PackedFloat32Array([1.16, 1.16])
	assert(roads.place_build_path("residential_frontage", frontage_points, widths))
	assert(BuildManager.has_road_access(Vector2i.ZERO, Vector2i(2, 2)))

	var isolated_highway_points := PackedVector3Array([
		Vector3(-61.0, 0.164, 1.0),
		Vector3(-61.0, 0.164, 5.0)
	])
	assert(roads.add_path("isolated_westbound", isolated_highway_points, widths))
	assert(not BuildManager.has_road_access(Vector2i(-32, 0), Vector2i(2, 2)))
	assert(BuildManager.is_cell_free(Vector2i.ZERO, Vector2i(2, 2)))
	var isolated_city_points := PackedVector3Array([Vector3(1.0, 0.175, 1.0), Vector3(5.0, 0.175, 1.0)])
	assert(roads.add_path("isolated_city_surface", isolated_city_points, widths))
	assert(not BuildManager.is_cell_free(Vector2i.ZERO, Vector2i(2, 2)))
	get_root().remove_child(scene)
	scene.free()
	print("[RoadV3BuildAccessSmoke] PASS: frontage on connected V3 roads, isolated highway rejection and road-footprint collision")
	quit(0)
