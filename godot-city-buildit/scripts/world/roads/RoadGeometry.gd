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
		if widths[index] <= 0.1 or not is_finite(widths[index]):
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
		var tangent: Vector3
		if index == 0:
			tangent = points[1] - points[0]
		elif index == points.size() - 1:
			tangent = points[index] - points[index - 1]
		else:
			tangent = points[index + 1] - points[index - 1]
		tangent.y = 0.0
		if tangent.length_squared() < 0.0001:
			push_error("[RoadGeometry] A centreline tangent is degenerate.")
			return null
		tangent = tangent.normalized()
		var side := Vector3.UP.cross(tangent).normalized()
		var half_width := widths[index] * 0.5
		var left := points[index] - side * half_width
		var right := points[index] + side * half_width
		vertices.append(left)
		vertices.append(right)
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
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
