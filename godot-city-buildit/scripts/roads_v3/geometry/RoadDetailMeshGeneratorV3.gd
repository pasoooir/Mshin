class_name RoadDetailMeshGeneratorV3
extends RefCounted
## Generates road-edge shoulders and painted edge lines from the same V3 frames.
## The two shoulder bands are separate from asphalt so their material/texture
## and width can be tuned independently without changing the road topology.

const Geometry = preload("res://scripts/roads_v3/geometry/RoadGeometryV3.gd")
const Asphalt = preload("res://scripts/roads_v3/geometry/RoadMeshGeneratorV3.gd")
const SHOULDER_INNER_OVERLAP := 0.04
const SHOULDER_SURFACE_DROP := 0.002

static func build_shoulder_surfaces(points: PackedVector3Array, widths: PackedFloat32Array, shoulder_width: float, material: Material = null) -> Array[ArrayMesh]:
	var result: Array[ArrayMesh] = []
	if not Geometry.is_valid_centerline(points, widths) or not is_finite(shoulder_width) or shoulder_width <= Geometry.EPSILON or shoulder_width > 16.0:
		return result
	var frames := Geometry.build_join_frames(points, widths)
	if frames.size() != points.size():
		return result
	var left_mesh := _build_shoulder_side(points, widths, frames, shoulder_width, 1.0, material)
	var right_mesh := _build_shoulder_side(points, widths, frames, shoulder_width, -1.0, material)
	if left_mesh == null or right_mesh == null:
		return []
	result.append(left_mesh)
	result.append(right_mesh)
	return result

static func build_edge_markings(points: PackedVector3Array, widths: PackedFloat32Array, line_width: float = 0.12, inset: float = 0.18, material: Material = null, sides: Array = [1.0, -1.0]) -> Array[ArrayMesh]:
	var result: Array[ArrayMesh] = []
	if not Geometry.is_valid_centerline(points, widths) or not is_finite(line_width) or line_width <= Geometry.EPSILON or line_width > 0.5 or not is_finite(inset) or inset < 0.0:
		return result
	var frames := Geometry.build_join_frames(points, widths)
	if frames.size() != points.size():
		return result
	for side in sides:
		if absf(float(side)) != 1.0:
			return []
		var line_points := PackedVector3Array()
		var line_widths := PackedFloat32Array()
		for index in range(points.size()):
			var frame: Dictionary = frames[index]
			var edge: Vector3 = frame["left_out"] if side > 0.0 else frame["right_out"]
			var outward := (edge - points[index]).normalized()
			line_points.append(points[index] + outward * maxf(0.0, widths[index] * 0.5 - inset))
			line_widths.append(line_width)
		var mesh := Asphalt.build_surface(line_points, line_widths, material)
		if mesh == null:
			return []
		result.append(mesh)
	return result

static func _build_shoulder_side(points: PackedVector3Array, widths: PackedFloat32Array, frames: Array[Dictionary], shoulder_width: float, side: float, material: Material) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(points.size() - 1):
		var start: Dictionary = frames[index]
		var finish: Dictionary = frames[index + 1]
		var start_edge: Vector3 = start["left_out"] if side > 0.0 else start["right_out"]
		var finish_edge: Vector3 = finish["left_in"] if side > 0.0 else finish["right_in"]
		var start_outward := (start_edge - points[index]).normalized()
		var finish_outward := (finish_edge - points[index + 1]).normalized()
		# Sink the shoulder slightly below the carriageway and overlap beneath
		# the asphalt edge. This removes hairline raster gaps without z-fighting:
		# the higher asphalt surface remains the visible top at the seam.
		var start_inner := start_edge - start_outward * SHOULDER_INNER_OVERLAP - Vector3.UP * SHOULDER_SURFACE_DROP
		var finish_inner := finish_edge - finish_outward * SHOULDER_INNER_OVERLAP - Vector3.UP * SHOULDER_SURFACE_DROP
		var start_outer := points[index] + start_outward * (widths[index] * 0.5 + shoulder_width) - Vector3.UP * SHOULDER_SURFACE_DROP
		var finish_outer := points[index + 1] + finish_outward * (widths[index + 1] * 0.5 + shoulder_width) - Vector3.UP * SHOULDER_SURFACE_DROP
		var distance_start := _distance_to_knot(points, index) / 8.0
		var distance_finish := _distance_to_knot(points, index + 1) / 8.0
		_add_triangle(surface, start_inner, start_outer, finish_outer, Vector2(0.0, distance_start), Vector2(1.0, distance_start), Vector2(1.0, distance_finish))
		_add_triangle(surface, start_inner, finish_outer, finish_inner, Vector2(0.0, distance_start), Vector2(1.0, distance_finish), Vector2(0.0, distance_finish))
	for index in range(1, points.size() - 1):
		var frame: Dictionary = frames[index]
		if not bool(frame["bevel"]):
			continue
		var edge_in: Vector3 = frame["left_in"] if side > 0.0 else frame["right_in"]
		var edge_out: Vector3 = frame["left_out"] if side > 0.0 else frame["right_out"]
		var direction_in := (edge_in - points[index]).normalized()
		var direction_out := (edge_out - points[index]).normalized()
		var inner_in := edge_in - direction_in * SHOULDER_INNER_OVERLAP - Vector3.UP * SHOULDER_SURFACE_DROP
		var inner_out := edge_out - direction_out * SHOULDER_INNER_OVERLAP - Vector3.UP * SHOULDER_SURFACE_DROP
		var outer_in := points[index] + direction_in * (widths[index] * 0.5 + shoulder_width) - Vector3.UP * SHOULDER_SURFACE_DROP
		var outer_out := points[index] + direction_out * (widths[index] * 0.5 + shoulder_width) - Vector3.UP * SHOULDER_SURFACE_DROP
		var uv_v := _distance_to_knot(points, index) / 8.0
		_add_triangle(surface, inner_in, outer_in, outer_out, Vector2(0.0, uv_v), Vector2(1.0, uv_v), Vector2(1.0, uv_v))
		_add_triangle(surface, inner_in, outer_out, inner_out, Vector2(0.0, uv_v), Vector2(1.0, uv_v), Vector2(0.0, uv_v))
	var mesh := ArrayMesh.new()
	surface.commit(mesh)
	if mesh.get_surface_count() == 0:
		return null
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh

static func _distance_to_knot(points: PackedVector3Array, knot_index: int) -> float:
	var distance := 0.0
	for index in range(1, knot_index + 1):
		distance += points[index - 1].distance_to(points[index])
	return distance

static func _add_triangle(surface: SurfaceTool, input_a: Vector3, input_b: Vector3, input_c: Vector3, uv_a: Vector2, uv_b: Vector2, uv_c: Vector2) -> void:
	var b := input_b
	var c := input_c
	var second_uv := uv_b
	var third_uv := uv_c
	if (b - input_a).cross(c - input_a).dot(Vector3.UP) < 0.0:
		var swap_vertex := b
		b = c
		c = swap_vertex
		var swap_uv := second_uv
		second_uv = third_uv
		third_uv = swap_uv
	surface.set_normal(Vector3.UP)
	surface.set_uv(uv_a)
	surface.add_vertex(input_a)
	surface.set_normal(Vector3.UP)
	surface.set_uv(second_uv)
	surface.add_vertex(b)
	surface.set_normal(Vector3.UP)
	surface.set_uv(third_uv)
	surface.add_vertex(c)
