extends SceneTree

const DetailGenerator = preload("res://scripts/roads_v3/geometry/RoadDetailMeshGeneratorV3.gd")
const WayfindingGenerator = preload("res://scripts/roads_v3/geometry/RoadWayfindingMeshGeneratorV3.gd")
const JunctionGenerator = preload("res://scripts/roads_v3/geometry/RoadJunctionMeshGeneratorV4.gd")
const Graph = preload("res://scripts/roads_v3/RoadGraphV3.gd")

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
	var center_dashes := WayfindingGenerator.build_center_dashes(straight_points, straight_widths)
	assert(center_dashes != null and center_dashes.get_surface_count() == 1)
	var dash_vertices: PackedVector3Array = center_dashes.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert(dash_vertices.size() >= 6)
	for vertex in dash_vertices:
		assert(is_finite(vertex.x) and is_finite(vertex.y) and is_finite(vertex.z))
	var direction_arrows := WayfindingGenerator.build_direction_arrows(straight_points, straight_widths)
	assert(direction_arrows != null and direction_arrows.get_surface_count() == 1)
	var arrow_vertices: PackedVector3Array = direction_arrows.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert(arrow_vertices.size() >= 18)
	for vertex in arrow_vertices:
		assert(is_finite(vertex.x) and is_finite(vertex.y) and is_finite(vertex.z))
	assert(WayfindingGenerator.build_direction_arrows(PackedVector3Array([Vector3.ZERO, Vector3(2.0, 0.0, 0.0)]), PackedFloat32Array([1.2, 1.2])) == null)
	var straight_shoulders := DetailGenerator.build_shoulder_surfaces(straight_points, straight_widths, 2.0)
	assert(straight_shoulders.size() == 2)
	for mesh in straight_shoulders:
		assert(absf(mesh.get_aabb().size.z - 2.04) < 0.01)
	var straight_markings := DetailGenerator.build_edge_markings(straight_points, straight_widths, 0.12, 0.18)
	assert(straight_markings.size() == 2)
	var single_outer_edge := DetailGenerator.build_edge_markings(straight_points, straight_widths, 0.12, 0.16, null, [-1.0])
	assert(single_outer_edge.size() == 1)
	assert(absf(single_outer_edge[0].get_aabb().size.z - 0.12) < 0.01)
	for mesh in straight_markings:
		assert(absf(mesh.get_aabb().size.z - 0.12) < 0.01)

	# Full motorway acceptance: shoulders and outer edge lines must span the
	# complete 700 m carriageway with the expected 1.8 m paved bands.
	var highway_points := PackedVector3Array([Vector3(-49.0, 0.164, -350.0), Vector3(-49.0, 0.164, 350.0)])
	var highway_widths := PackedFloat32Array([11.2, 11.2])
	var highway_shoulders := DetailGenerator.build_shoulder_surfaces(highway_points, highway_widths, 1.8)
	assert(highway_shoulders.size() == 2)
	for mesh in highway_shoulders:
		assert(absf(mesh.get_aabb().size.z - 700.0) < 0.01)
		assert(absf(mesh.get_aabb().size.x - 1.84) < 0.02)
	var highway_outer_line := DetailGenerator.build_edge_markings(highway_points, highway_widths, 0.12, 0.16, null, [-1.0])
	assert(highway_outer_line.size() == 1)
	assert(absf(highway_outer_line[0].get_aabb().size.z - 700.0) < 0.01)

	var graph = Graph.new()
	var junction_widths := PackedFloat32Array([6.0, 6.0])
	assert(graph.add_path("west-arm", PackedVector3Array([Vector3(-8.0, 0.0, 0.0), Vector3.ZERO]), junction_widths))
	assert(graph.add_path("east-arm", PackedVector3Array([Vector3.ZERO, Vector3(8.0, 0.0, 0.0)]), junction_widths))
	assert(graph.add_path("north-arm", PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.0, -8.0)]), junction_widths))
	var junction_node := graph.get_path_endpoint_nodes("west-arm").y
	var junction_mesh := JunctionGenerator.build_junction_surface(graph, junction_node)
	assert(junction_mesh != null)
	assert(junction_mesh.get_surface_count() == 1)
	var junction_crosswalks := WayfindingGenerator.build_junction_crosswalks(graph, junction_node)
	assert(junction_crosswalks != null and junction_crosswalks.get_surface_count() == 1)
	var crosswalk_vertices: PackedVector3Array = junction_crosswalks.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert(crosswalk_vertices.size() >= 108)
	for vertex in crosswalk_vertices:
		assert(is_finite(vertex.x) and is_finite(vertex.y) and is_finite(vertex.z))
	var junction_arrays := junction_mesh.surface_get_arrays(0)
	var junction_vertices: PackedVector3Array = junction_arrays[Mesh.ARRAY_VERTEX]
	var junction_normals: PackedVector3Array = junction_arrays[Mesh.ARRAY_NORMAL]
	assert(junction_vertices.size() >= 9)
	assert(junction_normals.size() == junction_vertices.size())
	for index in range(junction_vertices.size()):
		var vertex := junction_vertices[index]
		assert(is_finite(vertex.x) and is_finite(vertex.y) and is_finite(vertex.z))
		assert(junction_normals[index].dot(Vector3.UP) > 0.99)
	assert(JunctionGenerator.build_junction_surface(graph, graph.get_path_endpoint_nodes("west-arm").x) == null)

	var corner_graph = Graph.new()
	assert(corner_graph.add_path("corner-west", PackedVector3Array([Vector3(-10.0, 0.0, 0.0), Vector3.ZERO]), junction_widths))
	assert(corner_graph.add_path("corner-north", PackedVector3Array([Vector3.ZERO, Vector3(0.0, 0.0, -10.0)]), junction_widths))
	var corner_node := corner_graph.get_path_endpoint_nodes("corner-west").y
	assert(JunctionGenerator.requires_patch(corner_graph, corner_node))
	var corner_patch := JunctionGenerator.build_junction_surface(corner_graph, corner_node)
	assert(corner_patch != null and corner_patch.get_surface_count() == 1)
	var shoulder_apron := JunctionGenerator.build_junction_surface(corner_graph, corner_node, null, {"corner-west": 1.8, "corner-north": 1.8})
	assert(shoulder_apron != null and shoulder_apron.get_surface_count() == 1)
	assert(shoulder_apron.get_aabb().size.x > corner_patch.get_aabb().size.x + 1.5)
	assert(shoulder_apron.get_aabb().size.z > corner_patch.get_aabb().size.z + 1.5)
	var straight_graph = Graph.new()
	assert(straight_graph.add_path("straight-west", PackedVector3Array([Vector3(-10.0, 0.0, 0.0), Vector3.ZERO]), junction_widths))
	assert(straight_graph.add_path("straight-east", PackedVector3Array([Vector3.ZERO, Vector3(10.0, 0.0, 0.0)]), junction_widths))
	var straight_node := straight_graph.get_path_endpoint_nodes("straight-west").y
	assert(not JunctionGenerator.requires_patch(straight_graph, straight_node))

	assert(DetailGenerator.build_shoulder_surfaces(points, widths, 0.0).is_empty())
	assert(DetailGenerator.build_edge_markings(points, widths, 0.0).is_empty())
	var invalid_points := PackedVector3Array([Vector3.ZERO, Vector3(1.0, 0.0, 0.0)])
	var invalid_widths := PackedFloat32Array([0.0, 0.0])
	assert(DetailGenerator.build_edge_markings(invalid_points, invalid_widths).is_empty())
	print("[RoadDetailV3Smoke] PASS: paired shoulder bands, narrow edge markings, bevel joins and invalid-input rejection")
	quit(0)
