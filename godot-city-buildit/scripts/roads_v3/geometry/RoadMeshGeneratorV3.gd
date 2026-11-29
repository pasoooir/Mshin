class_name RoadMeshGeneratorV3
extends RefCounted
## Creates continuous asphalt ribbon meshes from Road V3 path geometry.
## Shoulders, markings and junction surfaces are separate mesh passes.

const Geometry = preload("res://scripts/roads_v3/geometry/RoadGeometryV3.gd")

static func build_surface(points: PackedVector3Array, widths: PackedFloat32Array, material: Material = null, miter_limit: float = Geometry.DEFAULT_MITER_LIMIT) -> ArrayMesh:
	if not Geometry.is_valid_centerline(points, widths):
		return null
	var frames := Geometry.build_join_frames(points, widths, miter_limit)
	if frames.size() != points.size():
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var distance_along := 0.0
	for index in range(frames.size() - 1):
		var start: Dictionary = frames[index]
		var finish: Dictionary = frames[index + 1]
		var segment_length: float = (points[index + 1] - points[index]).length()
		if segment_length <= Geometry.EPSILON:
			return null
		var next_distance := distance_along + segment_length
		var start_u := widths[index] / 8.0
		var finish_u := widths[index + 1] / 8.0
		var start_v := distance_along / 8.0
		var finish_v := next_distance / 8.0
		_triangle(surface, start["left_out"], start["right_out"], finish["right_in"], Vector2(0.0, start_v), Vector2(start_u, start_v), Vector2(finish_u, finish_v))
		_triangle(surface, start["left_out"], finish["right_in"], finish["left_in"], Vector2(0.0, start_v), Vector2(finish_u, finish_v), Vector2(0.0, finish_v))
		distance_along = next_distance
	for index in range(1, frames.size() - 1):
		var frame: Dictionary = frames[index]
		if not frame["bevel"]:
			continue
		var center: Vector3 = frame["center"]
		var uv_v := _distance_to_knot(points, index) / 8.0
		var center_u := widths[index] / 16.0
		var edge_u := widths[index] / 8.0
		_triangle(surface, center, frame["left_in"], frame["left_out"], Vector2(center_u, uv_v), Vector2(0.0, uv_v), Vector2(0.0, uv_v))
		_triangle(surface, center, frame["right_out"], frame["right_in"], Vector2(center_u, uv_v), Vector2(edge_u, uv_v), Vector2(edge_u, uv_v))
	var mesh := ArrayMesh.new()
	surface.commit(mesh)
	if mesh.get_surface_count() == 0:
		return null
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh

static func build_path_surface(graph: RoadGraphV3, path_id: String, material: Material = null) -> ArrayMesh:
	if graph == null:
		return null
	var path := graph.get_path(path_id)
	if path.is_empty():
		return null
	return build_surface(path["points"], path["widths"], material)

static func _distance_to_knot(points: PackedVector3Array, knot_index: int) -> float:
	var distance := 0.0
	for index in range(1, knot_index + 1):
		distance += points[index - 1].distance_to(points[index])
	return distance

static func _triangle(surface: SurfaceTool, a: Vector3, input_b: Vector3, input_c: Vector3, uv_a: Vector2, input_uv_b: Vector2, input_uv_c: Vector2) -> void:
	var b := input_b
	var c := input_c
	var uv_b := input_uv_b
	var uv_c := input_uv_c
	if (b - a).cross(c - a).dot(Vector3.UP) < 0.0:
		var swap_vertex := b
		b = c
		c = swap_vertex
		var swap_uv := uv_b
		uv_b = uv_c
		uv_c = swap_uv
	surface.set_normal(Vector3.UP)
	surface.set_uv(uv_a)
	surface.add_vertex(a)
	surface.set_normal(Vector3.UP)
	surface.set_uv(uv_b)
	surface.add_vertex(b)
	surface.set_normal(Vector3.UP)
	surface.set_uv(uv_c)
	surface.add_vertex(c)
