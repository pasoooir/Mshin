class_name RoadJunctionMeshGeneratorV3
extends RefCounted
## Fills the shared asphalt footprint at true 3+ arm graph junctions.
## The boundary is the convex hull of the incident road-edge endpoints.

const EPSILON := 0.0001

static func build_junction_surface(graph: RoadGraphV3, node_id: int, material: Material = null) -> ArrayMesh:
	if graph == null:
		return null
	var incident := graph.get_node_paths(node_id)
	if incident.size() < 3:
		return null
	var center := graph.get_node_position(node_id)
	if not _is_finite_vector(center):
		return null
	var edge_points: Array[Vector3] = []
	for path_id in incident:
		var path := graph.get_path(path_id)
		if path.is_empty():
			return null
		var points: PackedVector3Array = path.get("points", PackedVector3Array())
		var widths: PackedFloat32Array = path.get("widths", PackedFloat32Array())
		if points.size() < 2 or widths.size() != points.size():
			return null
		var endpoints: Vector2i = graph.get_path_endpoint_nodes(path_id)
		var tangent := Vector3.ZERO
		var half_width := 0.0
		if endpoints.x == node_id:
			tangent = _endpoint_tangent(points, true)
			half_width = widths[0] * 0.5
		elif endpoints.y == node_id:
			tangent = _endpoint_tangent(points, false)
			half_width = widths[widths.size() - 1] * 0.5
		else:
			return null
		if tangent.length_squared() <= EPSILON or not is_finite(half_width) or half_width <= 0.0:
			return null
		var normal := Vector3(-tangent.z, 0.0, tangent.x)
		var left_edge := center + normal * half_width
		var right_edge := center - normal * half_width
		_append_unique(edge_points, left_edge)
		_append_unique(edge_points, right_edge)
	if edge_points.is_empty():
		return null
	var hull := _convex_hull(edge_points)
	# Three or more graph arms can still be geometrically collinear (for
	# example, a road split into multiple connected segments). Such a node has
	# no non-zero convex hull, but it still needs a finite asphalt join patch.
	# A compact octagonal cap prevents a valid graph mutation from being
	# rejected solely because its incident road edges are collinear.
	if hull.size() < 3:
		var fallback_radius := 0.0
		for path_id in incident:
			var path: Dictionary = graph.get_path(path_id)
			var widths: PackedFloat32Array = path.get("widths", PackedFloat32Array())
			if not widths.is_empty():
				fallback_radius = maxf(fallback_radius, widths[0] * 0.5)
		if fallback_radius <= 0.0 or not is_finite(fallback_radius):
			return null
		hull = _make_fallback_octagon(center, fallback_radius)
	var centroid := Vector3.ZERO
	for point in hull:
		centroid += point
	centroid /= float(hull.size())
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in range(hull.size()):
		var next_index := (index + 1) % hull.size()
		_add_triangle(surface, centroid, hull[index], hull[next_index])
	var mesh := ArrayMesh.new()
	surface.commit(mesh)
	if mesh.get_surface_count() == 0:
		return null
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh

static func _convex_hull(input_points: Array[Vector3]) -> Array[Vector3]:
	var sorted := input_points.duplicate()
	sorted.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		if is_equal_approx(a.x, b.x):
			return a.z < b.z
		return a.x < b.x
	)
	var lower: Array[Vector3] = []
	for point in sorted:
		while lower.size() >= 2 and _cross_xz(lower[lower.size() - 2], lower[lower.size() - 1], point) <= EPSILON:
			lower.pop_back()
		lower.append(point)
	var upper: Array[Vector3] = []
	for index in range(sorted.size() - 1, -1, -1):
		var point: Vector3 = sorted[index]
		while upper.size() >= 2 and _cross_xz(upper[upper.size() - 2], upper[upper.size() - 1], point) <= EPSILON:
			upper.pop_back()
		upper.append(point)
	lower.pop_back()
	upper.pop_back()
	lower.append_array(upper)
	return lower

static func _cross_xz(a: Vector3, b: Vector3, c: Vector3) -> float:
	return (b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)

static func _append_unique(points: Array[Vector3], candidate: Vector3) -> void:
	for existing in points:
		if existing.distance_squared_to(candidate) <= EPSILON * EPSILON:
			return
	points.append(candidate)

static func _endpoint_tangent(points: PackedVector3Array, at_start: bool) -> Vector3:
	if points.size() < 2:
		return Vector3.ZERO
	var endpoint := points[0] if at_start else points[points.size() - 1]
	if at_start:
		for index in range(1, points.size()):
			var direction := _horizontal_direction(points[index] - endpoint)
			if direction.length_squared() > EPSILON:
				return direction
	else:
		for index in range(points.size() - 2, -1, -1):
			var direction := _horizontal_direction(points[index] - endpoint)
			if direction.length_squared() > EPSILON:
				return direction
	return Vector3.ZERO

static func _make_fallback_octagon(center: Vector3, radius: float) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for index in range(8):
		var angle := TAU * float(index) / 8.0
		result.append(center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))
	return result

static func _horizontal_direction(value: Vector3) -> Vector3:
	var horizontal := Vector3(value.x, 0.0, value.z)
	return horizontal.normalized() if horizontal.length_squared() > EPSILON else Vector3.ZERO

static func _is_finite_vector(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)

static func _add_triangle(surface: SurfaceTool, input_a: Vector3, input_b: Vector3, input_c: Vector3) -> void:
	var b := input_b
	var c := input_c
	if (b - input_a).cross(c - input_a).dot(Vector3.UP) < 0.0:
		var swap := b
		b = c
		c = swap
	for vertex in [input_a, b, c]:
		surface.set_normal(Vector3.UP)
		surface.set_uv(Vector2(vertex.x / 8.0, vertex.z / 8.0))
		surface.add_vertex(vertex)
