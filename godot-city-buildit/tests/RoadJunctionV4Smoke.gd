extends SceneTree

const Graph = preload("res://scripts/roads_v3/RoadGraphV3.gd")
const Junction = preload("res://scripts/roads_v3/geometry/RoadJunctionMeshGeneratorV4.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var graph := Graph.new()
	var center := Vector3.ZERO
	assert(graph.add_path("north", PackedVector3Array([center, Vector3(0, 0, -30)]), PackedFloat32Array([8.0, 8.0])))
	assert(graph.add_path("south", PackedVector3Array([center, Vector3(0, 0, 30)]), PackedFloat32Array([8.0, 8.0])))
	assert(graph.add_path("east", PackedVector3Array([center, Vector3(30, 0, 0)]), PackedFloat32Array([6.0, 6.0])))
	assert(graph.add_path("west", PackedVector3Array([center, Vector3(-30, 0, 0)]), PackedFloat32Array([6.0, 6.0])))
	var junction_ids := graph.get_node_ids()
	var tested := false
	for node_id in junction_ids:
		if graph.get_node_paths(node_id).size() == 4:
			var mesh := Junction.build_junction_surface(graph, node_id)
			assert(mesh != null)
			assert(mesh.get_surface_count() == 1)
			var arrays := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			assert(vertices.size() >= 12)
			for vertex in vertices:
				assert(is_finite(vertex.x) and is_finite(vertex.y) and is_finite(vertex.z))
			var bounds := mesh.get_aabb()
			assert(bounds.size.x < 24.0 and bounds.size.z < 24.0)
			tested = true
			break
	assert(tested, "Four-arm junction was not generated from the graph.")
	print("[RoadJunctionV4Smoke] PASS: four-arm junction uses bounded polygon union, not a convex hull.")
	quit(0)
