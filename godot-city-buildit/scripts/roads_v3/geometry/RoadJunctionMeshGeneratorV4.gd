class_name RoadJunctionMeshGeneratorV4
extends RefCounted
## Builds a junction from the actual incident road footprints.
## Each arm contributes a short, width-aware terminal ribbon. The ribbons
## are boolean-unioned with Geometry2D; no convex hull or centroid fan is used.

const EPSILON := 0.0001
const MIN_PATCH_LENGTH := 1.5
const PATCH_LENGTH_WIDTH_FACTOR := 1.35

static func requires_patch(graph: RoadGraphV3, node_id: int) -> bool:
	if graph == null:
		return false
	var incident: Array = graph.get_node_paths(node_id)
	if incident.size() >= 3:
		return true
	if incident.size() != 2:
		return false
	var directions: Array[Vector3] = []
	for path_id in incident:
		var path: Dictionary = graph.get_path(path_id)
		var points: PackedVector3Array = path.get("points", PackedVector3Array())
		var endpoints: Vector2i = graph.get_path_endpoint_nodes(path_id)
		if points.size() < 2:
			return false
		var outward := points[1] - points[0] if endpoints.x == node_id else points[points.size() - 2] - points[points.size() - 1]
		outward.y = 0.0
		if outward.length_squared() <= EPSILON:
			return false
		directions.append(outward.normalized())
	# A degree-two node only needs a patch when the two ribbons turn into
	# one another. Collinear path splits already meet edge-to-edge.
	return directions[0].dot(directions[1]) > -0.995

static func build_junction_surface(graph: RoadGraphV3, node_id: int, material: Material = null, shoulder_widths: Dictionary = {}) -> ArrayMesh:
	if graph == null:
		return null
	var incident: Array = graph.get_node_paths(node_id)
	if incident.size() < 2:
		return null
	var center: Vector3 = graph.get_node_position(node_id)
	if not _is_finite_vector(center):
		return null

	var union_polygons: Array[PackedVector2Array] = []
	for path_id in incident:
		var path: Dictionary = graph.get_path(path_id)
		if path.is_empty():
			return null
		var points: PackedVector3Array = path.get("points", PackedVector3Array())
		var widths: PackedFloat32Array = path.get("widths", PackedFloat32Array())
		if points.size() < 2 or widths.size() != points.size():
			return null

		var endpoint_nodes: Vector2i = graph.get_path_endpoint_nodes(path_id)
		var at_start := endpoint_nodes.x == node_id
		if not at_start and endpoint_nodes.y != node_id:
			return null

		var endpoint_index := 0 if at_start else points.size() - 1
		var adjacent_index := 1 if at_start else points.size() - 2
		var endpoint_width := widths[endpoint_index]
		var adjacent_width := widths[adjacent_index]
		var shoulder_width := maxf(0.0, float(shoulder_widths.get(str(path_id), 0.0)))
		if not is_finite(endpoint_width) or endpoint_width <= EPSILON or not is_finite(shoulder_width):
			return null
		# The junction patch includes each incident paved shoulder. This creates
		# one continuous asphalt-colored apron across the intersection instead
		# of ending the shoulder ribbons at the junction boundary.
		endpoint_width += shoulder_width * 2.0
		adjacent_width += shoulder_width * 2.0

		var outward := _horizontal_direction(points[adjacent_index] - points[endpoint_index])
		if outward == Vector3.ZERO:
			return null
		# The node coordinate is authoritative. The adjacent graph sample gives
		# the true first-segment direction and limits the patch to that segment.
		var first_segment_length := Vector2(
			points[adjacent_index].x - points[endpoint_index].x,
			points[adjacent_index].z - points[endpoint_index].z
		).length()
		if first_segment_length <= EPSILON:
			return null
		var patch_length := minf(
			maxf(MIN_PATCH_LENGTH, endpoint_width * PATCH_LENGTH_WIDTH_FACTOR),
			first_segment_length * 0.9
		)
		if patch_length <= EPSILON:
			return null

		var width_t := clampf(patch_length / first_segment_length, 0.0, 1.0)
		var inner_width := lerpf(endpoint_width, adjacent_width, width_t)
		if not is_finite(inner_width) or inner_width <= EPSILON:
			return null

		var direction := Vector2(outward.x, outward.z).normalized()
		var normal := Vector2(-direction.y, direction.x)
		var node_2d := Vector2(center.x, center.z)
		var inner_center := node_2d + direction * patch_length
		var endpoint_half := endpoint_width * 0.5
		var inner_half := inner_width * 0.5
		var arm_polygon := PackedVector2Array([
			node_2d + normal * endpoint_half,
			inner_center + normal * inner_half,
			inner_center - normal * inner_half,
			node_2d - normal * endpoint_half
		])
		if not _is_valid_polygon(arm_polygon):
			return null
		union_polygons = _union_polygon(union_polygons, arm_polygon)
		if union_polygons.is_empty():
			return null

	return _build_union_mesh(union_polygons, center.y, material)


static func _union_polygon(existing: Array[PackedVector2Array], incoming: PackedVector2Array) -> Array[PackedVector2Array]:
	if existing.is_empty():
		return [incoming]
	var pending: Array[PackedVector2Array] = [incoming]
	var output: Array[PackedVector2Array] = []
	for current in existing:
		var next_pending: Array[PackedVector2Array] = []
		var current_consumed := false
		for candidate in pending:
			var merged: Array[PackedVector2Array] = Geometry2D.merge_polygons(current, candidate)
			if merged.is_empty():
				next_pending.append(candidate)
			else:
				current_consumed = true
				for polygon in merged:
					if _is_valid_polygon(polygon):
						output.append(polygon)
		if not current_consumed:
			output.append(current)
		pending = next_pending
	output.append_array(pending)
	return output


static func _build_union_mesh(polygons: Array[PackedVector2Array], height: float, material: Material) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangle_count := 0
	for polygon in polygons:
		if not _is_valid_polygon(polygon):
			continue
		var indices := Geometry2D.triangulate_polygon(polygon)
		if indices.is_empty() or indices.size() % 3 != 0:
			return null
		for index in range(0, indices.size(), 3):
			var a := polygon[indices[index]]
			var b := polygon[indices[index + 1]]
			var c := polygon[indices[index + 2]]
			_add_triangle(surface, Vector3(a.x, height, a.y), Vector3(b.x, height, b.y), Vector3(c.x, height, c.y))
			triangle_count += 1
	if triangle_count == 0:
		return null
	var mesh := ArrayMesh.new()
	surface.commit(mesh)
	if mesh.get_surface_count() == 0:
		return null
	if material != null:
		mesh.surface_set_material(0, material)
	return mesh


static func _is_valid_polygon(polygon: PackedVector2Array) -> bool:
	if polygon.size() < 3:
		return false
	for point in polygon:
		if not is_finite(point.x) or not is_finite(point.y):
			return false
	return absf(_signed_area(polygon)) > EPSILON


static func _signed_area(polygon: PackedVector2Array) -> float:
	var area := 0.0
	for index in range(polygon.size()):
		var next_index := (index + 1) % polygon.size()
		area += polygon[index].x * polygon[next_index].y - polygon[next_index].x * polygon[index].y
	return area * 0.5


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
