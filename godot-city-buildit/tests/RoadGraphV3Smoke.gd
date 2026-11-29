extends SceneTree

const RoadGraphScript = preload("res://scripts/roads_v3/RoadGraphV3.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var graph = RoadGraphScript.new()
	var widths := PackedFloat32Array([6.0, 6.0])
	assert(graph.add_path("west", PackedVector3Array([Vector3(-10, 0, 0), Vector3(0, 0, 0)]), widths))
	assert(graph.add_path("east", PackedVector3Array([Vector3(0.01, 0, 0), Vector3(10, 0, 0)]), widths))
	assert(graph.add_path("north", PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, -10)]), widths))
	assert(graph.get_path_count() == 3)
	assert(graph.get_node_count() == 4)
	assert(graph.get_junction_count() == 1)
	assert(graph.get_connected_paths("west") == PackedStringArray(["east", "north"]))
	var nodes_before_rejected_path := graph.get_node_count()
	assert(not graph.add_path("duplicate", PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, 0)]), widths))
	assert(graph.get_node_count() == nodes_before_rejected_path)
	assert(not graph.add_path("bad-width", PackedVector3Array([Vector3(0, 0, 0), Vector3(5, 0, 0)]), PackedFloat32Array([0.0, 6.0])))
	assert(not graph.add_path("bad-points", PackedVector3Array([Vector3.ZERO]), PackedFloat32Array([6.0])))
	var saved := graph.to_dict()
	assert(int(saved.get("schema", 0)) == 3)
	assert(saved.get("paths", []).size() == 3)
	assert(graph.remove_path("north"))
	assert(graph.get_junction_count() == 0)
	assert(graph.get_connected_paths("west") == PackedStringArray(["east"]))
	assert(not graph.remove_path("missing"))
	print("[RoadGraphV3Smoke] PASS: endpoint topology, junction detection, width validation, persistence schema and path removal")
	quit(0)
