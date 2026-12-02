extends RefCounted
class_name RoadGeometry

## Small, Compatibility-renderer-safe road mesh builder.
## Input points are world-space centreline samples; widths are full widths.

static func sample_cubic(
	start: Vector3,
	control_a: Vector3,
	control_b: Vector3,
	finish: Vector3,
	steps: int = 24
) -> PackedVector3Array:
	var result := PackedVector3Array()
	var count := maxi(steps, 2)
	for index in range(count + 1):
		var t := float(index) / float(count)
		var u := 1.0 - t
		result.append(
			start * (u * u * u)
			+ control_a * (3.0 * u * u * t)
			+ control_b * (3.0 * u * t * t)
			+ finish * (t * t * t)
		)
	return result


static func validate_path(points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if points.size() < 2 or widths.size() != points.size():
		return false
	for index in range(points.size()):
		var p := points[index]
		if not is_finite(p.x) or not is_finite(p.y) or not is_finite(p.z):
			return false
		# Thin road markings (for example 75 mm centre lines) are valid
		# ribbons too; reject only zero/near-zero widths, not paint stripes.
		if widths[index] <= 0.01 or not is_finite(widths[index]):
			return false
		if index > 0 and points[index - 1].distance_to(p) < 0.025:
			return false
	return true


static func constant_widths(points: PackedVector3Array, width: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	for _point in points:
		result.append(width)
	return result


static func build_ribbon_mesh(
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	uv_repeat_metres: float = 8.0
) -> ArrayMesh:
	if not validate_path(points, widths):
		push_error("[RoadGeometry] Invalid centreline or width profile.")
		return null

	var cumulative := PackedFloat32Array()
	cumulative.resize(points.size())
	var total_length := 0.0
	for index in range(points.size()):
		if index > 0:
			total_length += points[index - 1].distance_to(points[index])
		cumulative[index] = total_length
	if total_length < 0.05:
		push_error("[RoadGeometry] Road path is too short.")
		return null

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var repeat_distance := maxf(uv_repeat_metres, 0.25)

	for index in range(points.size()):
		# Use a horizontal miter at each sample so adjoining cross-sections meet
		# without pinholes or folded slivers on curved ramps.
		var previous_tangent := Vector3.ZERO
		var next_tangent := Vector3.ZERO
		if index > 0:
			previous_tangent = points[index] - points[index - 1]
			previous_tangent.y = 0.0
		if index < points.size() - 1:
			next_tangent = points[index + 1] - points[index]
			next_tangent.y = 0.0
		if previous_tangent.length_squared() < 0.0001:
			previous_tangent = next_tangent
		if next_tangent.length_squared() < 0.0001:
			next_tangent = previous_tangent
		if previous_tangent.length_squared() < 0.0001 or next_tangent.length_squared() < 0.0001:
			push_error("[RoadGeometry] A centreline tangent is degenerate.")
			return null
		previous_tangent = previous_tangent.normalized()
		next_tangent = next_tangent.normalized()
		var previous_side := Vector3.UP.cross(previous_tangent).normalized()
		var next_side := Vector3.UP.cross(next_tangent).normalized()
		var miter := (previous_side + next_side).normalized()
		if miter.length_squared() < 0.0001:
			miter = next_side
		var denominator := maxf(absf(miter.dot(next_side)), 0.35)
		var half_width := widths[index] * 0.5
		var miter_length := minf(half_width / denominator, half_width * 2.5)
		var left := points[index] - miter * miter_length
		var right := points[index] + miter * miter_length
		vertices.append(left)
		vertices.append(right)
		var full_tangent := points[min(index + 1, points.size() - 1)] - points[maxi(index - 1, 0)]
		if full_tangent.length_squared() < 0.0001:
			full_tangent = next_tangent
		var normal := full_tangent.cross(next_side).normalized()
		if normal.y < 0.0:
			normal = -normal
		normals.append(normal)
		normals.append(normal)
		var v := cumulative[index] / repeat_distance
		uvs.append(Vector2(0.0, v))
		uvs.append(Vector2(widths[index] / repeat_distance, v))

	for index in range(points.size() - 1):
		var base := index * 2
		# Winding faces +Y for both X- and Z-aligned paths.
		indices.append_array(PackedInt32Array([
			base, base + 2, base + 1,
			base + 1, base + 2, base + 3
		]))

	# Give every generated road ribbon a shallow vertical asphalt edge.
	# This applies equally to highway carriageways, ramps and the city gateway,
	# avoiding zero-thickness exposed edges and terrain pinholes.
	const EDGE_DROP := 0.08
	for index in range(points.size() - 1):
		var base := index * 2
		var tangent := points[index + 1] - points[index]
		tangent.y = 0.0
		tangent = tangent.normalized()
		var side := Vector3.UP.cross(tangent).normalized()
		var left_top_start: Vector3 = vertices[base]
		var left_top_end: Vector3 = vertices[base + 2]
		var right_top_start: Vector3 = vertices[base + 1]
		var right_top_end: Vector3 = vertices[base + 3]
		var left_bottom_end := left_top_end - Vector3.UP * EDGE_DROP
		var left_bottom_start := left_top_start - Vector3.UP * EDGE_DROP
		var right_bottom_start := right_top_start - Vector3.UP * EDGE_DROP
		var right_bottom_end := right_top_end - Vector3.UP * EDGE_DROP
		var side_base := vertices.size()
		vertices.append_array(PackedVector3Array([left_top_start, left_top_end, left_bottom_end, left_bottom_start]))
		normals.append_array(PackedVector3Array([-side, -side, -side, -side]))
		uvs.append_array(PackedVector2Array([Vector2(0.0, cumulative[index] / repeat_distance), Vector2(0.0, cumulative[index + 1] / repeat_distance), Vector2(0.01, cumulative[index + 1] / repeat_distance), Vector2(0.01, cumulative[index] / repeat_distance)]))
		indices.append_array(PackedInt32Array([side_base, side_base + 1, side_base + 2, side_base, side_base + 2, side_base + 3]))
		side_base = vertices.size()
		vertices.append_array(PackedVector3Array([right_top_start, right_bottom_start, right_bottom_end, right_top_end]))
		normals.append_array(PackedVector3Array([side, side, side, side]))
		uvs.append_array(PackedVector2Array([Vector2(0.0, cumulative[index] / repeat_distance), Vector2(0.01, cumulative[index] / repeat_distance), Vector2(0.01, cumulative[index + 1] / repeat_distance), Vector2(0.0, cumulative[index + 1] / repeat_distance)]))
		indices.append_array(PackedInt32Array([side_base, side_base + 1, side_base + 2, side_base, side_base + 2, side_base + 3]))

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func create_road_instance(
	node_name: String,
	points: PackedVector3Array,
	widths: PackedFloat32Array,
	material: Material,
	uv_repeat_metres: float = 8.0
) -> MeshInstance3D:
	var mesh := build_ribbon_mesh(points, widths, uv_repeat_metres)
	if mesh == null:
		return null
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return instance
