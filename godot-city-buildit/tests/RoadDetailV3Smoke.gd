extends SceneTree

const DetailGenerator = preload("res://scripts/roads_v3/geometry/RoadDetailMeshGeneratorV3.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var points := PackedVector3Array([Vector3(-10.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, -10.0)])
	var widths := PackedFloat32Array([8.0, 8.0, 8.0])
	var shoulders := DetailGenerator.build_shoulder_surfaces(points, widths, 2.0)
	assert(shoulders.size() == 2)
	for mesh in shoulders:
		assert(mesh != null)
		assert(mesh.get_surface_count() == 1)
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		assert(vertices.size() >= 6)
		assert(normals.size() == vertices.size())
		for index in range(vertices.size()):
			var vertex := vertices[index]
			assert(is_finite(vertex.x) and is_finite(vertex.y) and is_finite(vertex.z))
			assert(normals[index].dot(Vector3.UP) > 0.99)

	var markings := DetailGenerator.build_edge_markings(points, widths, 0.12, 0.18)
	assert(markings.size() == 2)
	for mesh in markings:
		assert(mesh != null)
		assert(mesh.get_surface_count() == 1)
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		assert(vertices.size() >= 6)
		assert(normals.size() == vertices.size())
		for index in range(vertices.size()):
			var vertex := vertices[index]
			assert(is_finite(vertex.x) and is_finite(vertex.y) and is_finite(vertex.z))
			assert(normals[index].dot(Vector3.UP) > 0.99)

	var straight_points := PackedVector3Array([Vector3(-10.0, 0.0, 0.0), Vector3(10.0, 0.0, 0.0)])
	var straight_widths := PackedFloat32Array([8.0, 8.0])
	var straight_shoulders := DetailGenerator.build_shoulder_surfaces(straight_points, straight_widths, 2.0)
	assert(straight_shoulders.size() == 2)
	for mesh in straight_shoulders:
		assert(absf(mesh.get_aabb().size.z - 2.0) < 0.01)
	var straight_markings := DetailGenerator.build_edge_markings(straight_points, straight_widths, 0.12, 0.18)
	assert(straight_markings.size() == 2)
	for mesh in straight_markings:
		assert(absf(mesh.get_aabb().size.z - 0.12) < 0.01)

	assert(DetailGenerator.build_shoulder_surfaces(points, widths, 0.0).is_empty())
	assert(DetailGenerator.build_edge_markings(points, widths, 0.0).is_empty())
	var invalid_points := PackedVector3Array([Vector3.ZERO, Vector3(1.0, 0.0, 0.0)])
	var invalid_widths := PackedFloat32Array([0.0, 0.0])
	assert(DetailGenerator.build_edge_markings(invalid_points, invalid_widths).is_empty())
	print("[RoadDetailV3Smoke] PASS: paired shoulder bands, narrow edge markings, bevel joins and invalid-input rejection")
	quit(0)
