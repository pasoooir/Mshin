extends RefCounted
class_name HighwaySweptSurface

## Builds a continuous top surface by sweeping a fixed or linearly tapered ribbon along a
## sampled centreline. World scale is metres; points are in world coordinates.

static func validate_path(points: PackedVector3Array, width: float) -> Dictionary:
	if points.size() < 2:
		return {"valid": false, "error": "A road path requires at least two centreline points."}
	if width <= 0.1:
		return {"valid": false, "error": "Road width must be greater than 0.1 metres."}
	var length := 0.0
	for index in range(points.size()):
		var point := points[index]
		if not is_finite(point.x) or not is_finite(point.y) or not is_finite(point.z):
			return {"valid": false, "error": "Road path contains a non-finite coordinate."}
		if index > 0:
			var segment_length := points[index - 1].distance_to(point)
			if segment_length < 0.05:
				return {"valid": false, "error": "Road path contains a degenerate segment at index %d." % index}
			length += segment_length
	return {"valid": true, "length": length, "sample_count": points.size(), "width": width}


static func sample_cubic_bezier(
	start: Vector3,
	control_a: Vector3,
	control_b: Vector3,
	finish: Vector3,
	sample_count: int = 24
) -> PackedVector3Array:
	var count := maxi(sample_count, 2)
	var samples := PackedVector3Array()
	for index in range(count + 1):
		var t := float(index) / float(count)
		var inverse_t := 1.0 - t
		var point := (
			inverse_t * inverse_t * inverse_t * start
			+ 3.0 * inverse_t * inverse_t * t * control_a
			+ 3.0 * inverse_t * t * t * control_b
			+ t * t * t * finish
		)
		samples.append(point)
	return samples


static func width_at_fraction(start_width: float, end_width: float, fraction: float) -> float:
	return lerpf(start_width, end_width, clampf(fraction, 0.0, 1.0))


static func build_ribbon_mesh(
	points: PackedVector3Array,
	width: float,
	vertical_offset: float = 0.0,
	uv_repeat_metres: float = 8.0,
	end_width: float = -1.0
) -> ArrayMesh:
	var resolved_end_width := width if end_width <= 0.0 else end_width
	var validation := validate_path(points, maxf(width, resolved_end_width))
	if width <= 0.1 or resolved_end_width <= 0.1 or not bool(validation.get("valid", false)):
		push_error("[HighwaySweptSurface] Invalid variable-width road ribbon.")
		return null
	var total_length := 0.0
	for index in range(1, points.size()):
		total_length += points[index - 1].distance_to(points[index])
	if total_length <= 0.0:
		push_error("[HighwaySweptSurface] Road ribbon has no measurable length.")
		return null
	var repeat_distance := maxf(uv_repeat_metres, 0.25)
	var left_edges := PackedVector3Array()
	var right_edges := PackedVector3Array()
	var normals := PackedVector3Array()
	var cumulative := PackedFloat32Array([0.0])
	var travelled := 0.0

	for index in range(points.size()):
		if index > 0:
			travelled += points[index - 1].distance_to(points[index])
			cumulative.append(travelled)
		var tangent: Vector3
		if index == 0:
			tangent = (points[1] - points[0]).normalized()
		elif index == points.size() - 1:
			tangent = (points[index] - points[index - 1]).normalized()
		else:
			tangent = (points[index + 1] - points[index - 1]).normalized()
		var side := Vector3.UP.cross(tangent)
		if side.length_squared() < 0.0001:
			push_error("[HighwaySweptSurface] Path tangent cannot be vertical.")
			return null
		side = side.normalized()
		var normal := tangent.cross(side).normalized()
		var width_fraction := travelled / total_length
		var point_half_width := width_at_fraction(width, resolved_end_width, width_fraction) * 0.5
		var centre := points[index] + Vector3.UP * vertical_offset
		left_edges.append(centre - side * point_half_width)
		right_edges.append(centre + side * point_half_width)
		normals.append(normal)

	var vertices := PackedVector3Array()
	var vertex_normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for index in range(points.size() - 1):
		var base := vertices.size()
		vertices.append(left_edges[index])
		vertices.append(right_edges[index])
		vertices.append(right_edges[index + 1])
		vertices.append(left_edges[index + 1])
		var start_uv := float(cumulative[index]) / repeat_distance
		var end_uv := float(cumulative[index + 1]) / repeat_distance
		var start_width_uv := width_at_fraction(width, resolved_end_width, float(cumulative[index]) / total_length) / repeat_distance
		var end_width_uv := width_at_fraction(width, resolved_end_width, float(cumulative[index + 1]) / total_length) / repeat_distance
		uvs.append(Vector2(0.0, start_uv))
		uvs.append(Vector2(start_width_uv, start_uv))
		uvs.append(Vector2(end_width_uv, end_uv))
		uvs.append(Vector2(0.0, end_uv))
		for normal_index in [index, index, index + 1, index + 1]:
			vertex_normals.append(normals[normal_index])
		# Winding is counter-clockwise when viewed from above (+Y).
		indices.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = vertex_normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
