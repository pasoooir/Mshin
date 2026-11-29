extends RefCounted
class_name RoadMeshGenerator

## Builds a continuous top-surface ribbon from a path resource.
## Collision, shoulders, sidewalks, markings, and junction patches are separate
## responsibilities and must not be baked into this pavement surface.

const RoadGeometryUtilsScript = preload("res://scripts/roads/geometry/RoadGeometryUtils.gd")


static func build_surface(path: RoadPathData, miter_limit: float = RoadGeometryUtilsScript.DEFAULT_MITER_LIMIT) -> ArrayMesh:
	if path == null or not path.is_valid():
		return null
	var frames: Array[Dictionary] = RoadGeometryUtilsScript.build_join_frames(path.centerline, path.widths, miter_limit)
	if frames.size() != path.centerline.size():
		return null

	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var distance_along: float = 0.0

	for index in range(frames.size() - 1):
		var start: Dictionary = frames[index]
		var finish: Dictionary = frames[index + 1]
		var start_center: Vector3 = start["center"]
		var finish_center: Vector3 = finish["center"]
		var segment_length: float = start_center.distance_to(finish_center)
		if segment_length <= RoadGeometryUtilsScript.EPSILON:
			return null

		var left_start: Vector3 = start["left_out"]
		var right_start: Vector3 = start["right_out"]
		var left_finish: Vector3 = finish["left_in"]
		var right_finish: Vector3 = finish["right_in"]
		var next_distance: float = distance_along + segment_length
		var start_u: float = path.widths[index] / 8.0
		var finish_u: float = path.widths[index + 1] / 8.0
		var start_v: float = distance_along / 8.0
		var finish_v: float = next_distance / 8.0

		# Asphalt maps repeat at an eight-metre world scale, matching the
		# legacy city roads and motorway carriageways.
		_append_triangle(surface, left_start, right_start, right_finish,
			Vector2(0.0, start_v), Vector2(start_u, start_v),
			Vector2(finish_u, finish_v))
		_append_triangle(surface, left_start, right_finish, left_finish,
			Vector2(0.0, start_v), Vector2(finish_u, finish_v),
			Vector2(0.0, finish_v))
		distance_along = next_distance

	# A bevel join is closed with a small top-face wedge on each road edge.
	# This prevents the capped offset boundaries from leaving an open notch.
	for index in range(1, frames.size() - 1):
		var frame: Dictionary = frames[index]
		if not bool(frame["bevel"]):
			continue
		var center: Vector3 = frame["center"]
		var left_in: Vector3 = frame["left_in"]
		var left_out: Vector3 = frame["left_out"]
		var right_in: Vector3 = frame["right_in"]
		var right_out: Vector3 = frame["right_out"]
		var uv_v: float = _distance_to_knot(path.centerline, index) / 8.0
		var center_u: float = path.widths[index] / 16.0
		var edge_u: float = path.widths[index] / 8.0
		_append_triangle(surface, center, left_in, left_out,
			Vector2(center_u, uv_v), Vector2(0.0, uv_v), Vector2(0.0, uv_v))
		_append_triangle(surface, center, right_out, right_in,
			Vector2(center_u, uv_v), Vector2(edge_u, uv_v), Vector2(edge_u, uv_v))

	var mesh := ArrayMesh.new()
	surface.commit(mesh)
	if mesh.get_surface_count() == 0:
		return null
	return mesh


static func _distance_to_knot(points: PackedVector3Array, knot_index: int) -> float:
	var distance: float = 0.0
	for index in range(1, knot_index + 1):
		distance += points[index - 1].distance_to(points[index])
	return distance


static func _append_triangle(
	surface: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	uv_a: Vector2,
	uv_b: Vector2,
	uv_c: Vector2
) -> void:
	surface.set_normal(Vector3.UP)
	surface.set_uv(uv_a)
	surface.add_vertex(a)
	surface.set_normal(Vector3.UP)
	surface.set_uv(uv_b)
	surface.add_vertex(b)
	surface.set_normal(Vector3.UP)
	surface.set_uv(uv_c)
	surface.add_vertex(c)
