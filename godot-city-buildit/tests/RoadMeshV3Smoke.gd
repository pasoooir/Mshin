extends SceneTree

const Geometry = preload("res://scripts/roads_v3/geometry/RoadGeometryV3.gd")
const MeshGenerator = preload("res://scripts/roads_v3/geometry/RoadMeshGeneratorV3.gd")
const Graph = preload("res://scripts/roads_v3/RoadGraphV3.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var straight_points := PackedVector3Array([Vector3(-10, 0, 0), Vector3(10, 0, 0)])
	var straight_widths := PackedFloat32Array([8.0, 8.0])
	assert(Geometry.is_valid_centerline(straight_points, straight_widths))
	var straight_frames := Geometry.build_join_frames(straight_points, straight_widths)
	assert(straight_frames.size() == 2)
	assert(not bool(straight_frames[0]["bevel"]))
	var straight_mesh := MeshGenerator.build_surface(straight_points, straight_widths)
	assert(straight_mesh != null)
	assert(straight_mesh.get_surface_count() == 1)
	var straight_arrays := straight_mesh.surface_get_arrays(0)
	var straight_vertices: PackedVector3Array = straight_arrays[Mesh.ARRAY_VERTEX]
	var straight_normals: PackedVector3Array = straight_arrays[Mesh.ARRAY_NORMAL]
	assert(straight_vertices.size() == 6)
	assert(straight_normals.size() == straight_vertices.size())
	for normal in straight_normals:
		assert(normal.dot(Vector3.UP) > 0.99)
	var bounds := straight_mesh.get_aabb()
	assert(absf(bounds.size.x - 20.0) < 0.01)
	assert(absf(bounds.size.z - 8.0) < 0.01)

	var bend_points := PackedVector3Array([Vector3(-10, 0, 0), Vector3(0, 0, 0), Vector3(0, 0, -10)])
	var bend_widths := PackedFloat32Array([8.0, 8.0, 8.0])
	var bend_frames := Geometry.build_join_frames(bend_points, bend_widths)
	assert(bend_frames.size() == 3)
	assert(not bool(bend_frames[1]["bevel"]))
	var bend_mesh := MeshGenerator.build_surface(bend_points, bend_widths)
	assert(bend_mesh != null)
	assert(bend_mesh.get_surface_count() == 1)
	var bend_arrays := bend_mesh.surface_get_arrays(0)
	var bend_vertices: PackedVector3Array = bend_arrays[Mesh.ARRAY_VERTEX]
	var bend_normals: PackedVector3Array = bend_arrays[Mesh.ARRAY_NORMAL]
	assert(bend_vertices.size() >= 12)
	for normal in bend_normals:
		assert(normal.dot(Vector3.UP) > 0.99)
	for vertex in bend_vertices:
		assert(is_finite(vertex.x) and is_finite(vertex.y) and is_finite(vertex.z))

	var sharp_points := PackedVector3Array([Vector3(-10, 0, 0), Vector3(0, 0, 0), Vector3(-8.66, 0, -5.0)])
	var sharp_widths := PackedFloat32Array([8.0, 8.0, 8.0])
	var sharp_frames := Geometry.build_join_frames(sharp_points, sharp_widths)
	assert(sharp_frames.size() == 3)
	assert(bool(sharp_frames[1]["bevel"]))
	var sharp_mesh := MeshGenerator.build_surface(sharp_points, sharp_widths)
	assert(sharp_mesh != null)
	assert(sharp_mesh.get_surface_count() == 1)
	var sharp_vertices: PackedVector3Array = sharp_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert(sharp_vertices.size() >= 18)

	var graph = Graph.new()
	assert(graph.add_path("arterial", bend_points, bend_widths))
	var graph_mesh := MeshGenerator.build_path_surface(graph, "arterial")
	assert(graph_mesh != null)
	assert(MeshGenerator.build_path_surface(graph, "missing") == null)
	print("[RoadMeshV3Smoke] PASS: continuous ribbon, miter and bevel joins, upward normals, finite vertices and graph-backed generation")
	quit(0)
