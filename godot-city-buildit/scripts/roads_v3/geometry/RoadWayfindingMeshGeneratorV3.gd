class_name RoadWayfindingMeshGeneratorV3
extends RefCounted
## Generates top-down lane guidance independently from the asphalt ribbon.
## Center dashes and paired directional arrows follow the same polyline geometry.

const Geometry = preload("res://scripts/roads_v3/geometry/RoadGeometryV3.gd")
const SURFACE_LIFT := 0.018

static func build_center_dashes(points: PackedVector3Array, widths: PackedFloat32Array, dash_length: float = 0.72, gap_length: float = 0.48, line_width: float = 0.035, material: Material = null) -> ArrayMesh:
	if not Geometry.is_valid_centerline(points, widths):
		return null
	if dash_length <= Geometry.EPSILON or gap_length < 0.0 or line_width <= Geometry.EPSILON:
		return null
	var total := _polyline_length(points)
	if total < dash_length:
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cursor := 0.35
	while cursor + dash_length < total - 0.35:
		var first := _sample(points, widths, cursor)
		var last := _sample(points, widths, cursor + dash_length)
		if first.is_empty() or last.is_empty():
			return null
		var tangent: Vector3 = (last.position - first.position).normalized()
		var side := Vector3(-tangent.z, 0.0, tangent.x) * line_width * 0.5
		var a: Vector3 = first.position + Vector3.UP * SURFACE_LIFT
		var b: Vector3 = last.position + Vector3.UP * SURFACE_LIFT
		_add_quad(surface, a - side, a + side, b + side, b - side)
		cursor += dash_length + gap_length
	var mesh := ArrayMesh.new()
	surface.commit(mesh)
	if mesh.get_surface_count() == 0:
		return null
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh

static func build_direction_arrows(points: PackedVector3Array, widths: PackedFloat32Array, material: Material = null, spacing: float = 18.0) -> ArrayMesh:
	if not Geometry.is_valid_centerline(points, widths) or spacing <= Geometry.EPSILON:
		return null
	var total := _polyline_length(points)
	if total < 3.2:
		return null
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cursor := minf(4.0, total * 0.25)
	var emitted := 0
	while cursor < total - 1.6:
		var sample := _sample(points, widths, cursor)
		if sample.is_empty():
			return null
		var tangent: Vector3 = sample.tangent
		var side := Vector3(-tangent.z, 0.0, tangent.x)
		var road_width: float = float(sample.width)
		var lateral := minf(road_width * 0.23, 0.34)
		var center: Vector3 = sample.position + Vector3.UP * (SURFACE_LIFT + 0.001)
		_add_arrow(surface, center + side * lateral, tangent, road_width)
		_add_arrow(surface, center - side * lateral, -tangent, road_width)
		emitted += 2
		cursor += spacing
	if emitted == 0:
		return null
	var mesh := ArrayMesh.new()
	surface.commit(mesh)
	if mesh.get_surface_count() == 0:
		return null
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh

static func _add_arrow(surface: SurfaceTool, center: Vector3, direction: Vector3, road_width: float) -> void:
	var forward := Vector3(direction.x, 0.0, direction.z).normalized()
	var side := Vector3(-forward.z, 0.0, forward.x)
	var length := clampf(road_width * 0.62, 0.42, 0.86)
	var shaft_width := clampf(road_width * 0.055, 0.045, 0.075)
	var head_width := clampf(road_width * 0.20, 0.16, 0.28)
	var head_length := length * 0.38
	var tail := center - forward * (length * 0.5)
	var neck := center + forward * (length * 0.5 - head_length)
	var tip := center + forward * (length * 0.5)
	var shaft_left := tail + side * shaft_width
	var shaft_right := tail - side * shaft_width
	var neck_left := neck + side * shaft_width
	var neck_right := neck - side * shaft_width
	var head_left := neck + side * head_width
	var head_right := neck - side * head_width
	_add_triangle(surface, shaft_left, shaft_right, neck_right)
	_add_triangle(surface, shaft_left, neck_right, neck_left)
	_add_triangle(surface, head_left, head_right, tip)

static func _polyline_length(points: PackedVector3Array) -> float:
	var result := 0.0
	for index in range(1, points.size()):
		result += points[index - 1].distance_to(points[index])
	return result

static func _sample(points: PackedVector3Array, widths: PackedFloat32Array, distance: float) -> Dictionary:
	var remaining := distance
	for index in range(1, points.size()):
		var segment := points[index] - points[index - 1]
		var segment_length := segment.length()
		if segment_length <= Geometry.EPSILON:
			continue
		if remaining <= segment_length or index == points.size() - 1:
			var ratio := clampf(remaining / segment_length, 0.0, 1.0)
			return {
				"position": points[index - 1].lerp(points[index], ratio),
				"tangent": segment.normalized(),
				"width": lerpf(widths[index - 1], widths[index], ratio)
			}
		remaining -= segment_length
	return {}

static func _add_quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_add_triangle(surface, a, b, c)
	_add_triangle(surface, a, c, d)

static func _add_triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var second := b
	var third := c
	if (second - a).cross(third - a).dot(Vector3.UP) < 0.0:
		second = c
		third = b
	surface.set_normal(Vector3.UP)
	surface.add_vertex(a)
	surface.set_normal(Vector3.UP)
	surface.add_vertex(second)
	surface.set_normal(Vector3.UP)
	surface.add_vertex(third)
