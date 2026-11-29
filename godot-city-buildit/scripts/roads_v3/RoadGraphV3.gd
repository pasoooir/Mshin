class_name RoadGraphV3
extends RefCounted
## New, vehicle-free road topology model.
## A path is an authored centreline with a width profile. Only coincident path
## endpoints become graph junctions; intermediate knots never create shortcuts.

const ENDPOINT_SNAP_DISTANCE := 0.35
const SEGMENT_SNAP_DISTANCE := 0.45
const SEGMENT_ENDPOINT_EXCLUSION := 0.02
const MIN_PATH_LENGTH := 0.05
const MIN_ROAD_WIDTH := 1.0
const MAX_ROAD_WIDTH := 64.0
const NetworkData = preload("res://scripts/roads_v3/data/RoadNetworkDataV3.gd")

var _nodes: Dictionary = {}
var _paths: Dictionary = {}
var _next_node_id: int = 1

func clear() -> void:
	_nodes.clear()
	_paths.clear()
	_next_node_id = 1

func add_path(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if path_id.strip_edges().is_empty() or _paths.has(path_id):
		return false
	if points.size() < 2 or widths.size() != points.size():
		return false
	var total_length := 0.0
	for index in range(points.size()):
		if not _is_finite_vector(points[index]):
			return false
		if not is_finite(widths[index]) or widths[index] < MIN_ROAD_WIDTH or widths[index] > MAX_ROAD_WIDTH:
			return false
		if index > 0:
			var segment_length := points[index - 1].distance_to(points[index])
			if segment_length < MIN_PATH_LENGTH:
				return false
			total_length += segment_length
	if total_length < MIN_PATH_LENGTH:
		return false
	var candidate := RoadGraphV3.from_dict(to_dict())
	if candidate == null or not candidate._add_path_mutating(path_id, points, widths):
		return false
	_nodes = candidate._nodes
	_paths = candidate._paths
	_next_node_id = candidate._next_node_id
	return true

func _add_path_mutating(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	var start_node := _resolve_or_split_endpoint(points[0])
	var end_node := _resolve_or_split_endpoint(points[points.size() - 1])
	if start_node < 0 or end_node < 0 or start_node == end_node:
		return false
	var normalized_points := points.duplicate()
	normalized_points[0] = _nodes[start_node]["position"]
	normalized_points[normalized_points.size() - 1] = _nodes[end_node]["position"]
	var crossings := _collect_path_crossings(normalized_points)
	if crossings.is_empty():
		return _store_path_between_nodes(path_id, normalized_points, widths, start_node, end_node)

	# Split farther points first on each existing path. Earlier intersections
	# remain in the original first half after each split, so their geometry is stable.
	crossings.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		var first_id := str(first["existing_path_id"])
		var second_id := str(second["existing_path_id"])
		if first_id != second_id:
			return first_id < second_id
		return float(first["existing_distance"]) > float(second["existing_distance"])
	)
	for crossing in crossings:
		var split_position: Vector3 = crossing["existing_position"]
		var split_node := int(crossing.get("existing_node_id", -1))
		if split_node < 0 and crossing.has("existing_knot_index"):
			split_node = _split_path_at_knot(
				str(crossing["existing_path_id"]),
				int(crossing["existing_knot_index"]),
				split_position
			)
		if split_node < 0:
			split_node = _resolve_or_split_endpoint(split_position)
		if split_node < 0:
			return false
		crossing["node_id"] = split_node
		crossing["position"] = _nodes[split_node]["position"]

	crossings.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		if int(first["new_segment_index"]) != int(second["new_segment_index"]):
			return int(first["new_segment_index"]) < int(second["new_segment_index"])
		return float(first["new_weight"]) < float(second["new_weight"])
	)
	var current_node := start_node
	var current_points := PackedVector3Array([normalized_points[0]])
	var current_widths := PackedFloat32Array([widths[0]])
	var crossing_cursor := 0
	var piece_index := 0
	for segment_index in range(normalized_points.size() - 1):
		while crossing_cursor < crossings.size() and int(crossings[crossing_cursor]["new_segment_index"]) == segment_index:
			var crossing: Dictionary = crossings[crossing_cursor]
			var crossing_position: Vector3 = crossing["position"]
			var crossing_width := lerpf(widths[segment_index], widths[segment_index + 1], float(crossing["new_weight"]))
			if current_points[current_points.size() - 1].distance_to(crossing_position) < MIN_PATH_LENGTH:
				return false
			current_points.append(crossing_position)
			current_widths.append(crossing_width)
			var piece_id := _crossing_piece_id(path_id, piece_index)
			if not _store_path_between_nodes(piece_id, current_points, current_widths, current_node, int(crossing["node_id"])):
				return false
			piece_index += 1
			current_node = int(crossing["node_id"])
			current_points = PackedVector3Array([crossing_position])
			current_widths = PackedFloat32Array([crossing_width])
			crossing_cursor += 1
		var next_point: Vector3 = normalized_points[segment_index + 1]
		if current_points[current_points.size() - 1].distance_to(next_point) < MIN_PATH_LENGTH:
			return false
		current_points.append(next_point)
		current_widths.append(widths[segment_index + 1])
	return _store_path_between_nodes(_crossing_piece_id(path_id, piece_index), current_points, current_widths, current_node, end_node)

func _crossing_piece_id(base_id: String, piece_index: int) -> String:
	if piece_index == 0:
		return base_id
	var candidate := "%s#cross-%d" % [base_id, piece_index]
	while _paths.has(candidate):
		candidate += "-x"
	return candidate

func _store_path_between_nodes(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array, start_node: int, end_node: int) -> bool:
	if _paths.has(path_id) or not _nodes.has(start_node) or not _nodes.has(end_node) or start_node == end_node:
		return false
	if points.size() < 2 or widths.size() != points.size():
		return false
	var normalized_points := points.duplicate()
	normalized_points[0] = _nodes[start_node]["position"]
	normalized_points[normalized_points.size() - 1] = _nodes[end_node]["position"]
	var normalized_length := 0.0
	for index in range(1, normalized_points.size()):
		var segment_length := normalized_points[index - 1].distance_to(normalized_points[index])
		if segment_length < MIN_PATH_LENGTH:
			return false
		normalized_length += segment_length
	_paths[path_id] = {
		"start_node": start_node,
		"end_node": end_node,
		"points": normalized_points,
		"widths": widths.duplicate(),
		"length": normalized_length
	}
	_nodes[start_node]["paths"].append(path_id)
	_nodes[end_node]["paths"].append(path_id)
	return true

func _collect_path_crossings(new_points: PackedVector3Array) -> Array[Dictionary]:
	var crossings: Array[Dictionary] = []
	var new_distance_before := PackedFloat32Array()
	var distance := 0.0
	for index in range(new_points.size() - 1):
		new_distance_before.append(distance)
		distance += new_points[index].distance_to(new_points[index + 1])
	# A new route can pass through an existing graph node (for example,
	# turning a two-way bend into a four-way crossing). Segment intersections
	# alone miss these because the old road segments end exactly at the node.
	for node_id in _nodes.keys():
		var node_position: Vector3 = _nodes[node_id]["position"]
		for new_index in range(new_points.size() - 1):
			var new_start: Vector3 = new_points[new_index]
			var new_end: Vector3 = new_points[new_index + 1]
			var segment := Vector2(new_end.x - new_start.x, new_end.z - new_start.z)
			var segment_length_squared := segment.length_squared()
			if segment_length_squared <= 0.00000001:
				continue
			var offset := Vector2(node_position.x - new_start.x, node_position.z - new_start.z)
			var weight := clampf(offset.dot(segment) / segment_length_squared, 0.0, 1.0)
			if weight <= SEGMENT_ENDPOINT_EXCLUSION or weight >= 1.0 - SEGMENT_ENDPOINT_EXCLUSION:
				continue
			var projection := new_start.lerp(new_end, weight)
			var horizontal_distance := Vector2(node_position.x - projection.x, node_position.z - projection.z).length()
			if horizontal_distance > ENDPOINT_SNAP_DISTANCE or absf(node_position.y - projection.y) > SEGMENT_SNAP_DISTANCE:
				continue
			crossings.append({
				"new_segment_index": new_index,
				"new_weight": weight,
				"new_distance": float(new_distance_before[new_index]) + new_start.distance_to(new_end) * weight,
				"existing_path_id": "",
				"existing_distance": 0.0,
				"existing_position": node_position,
				"existing_node_id": int(node_id)
			})
	# Interior authored knots are not graph nodes until a route actually
	# joins them. Detect a new stroke passing through one and promote it.
	for existing_path_id in _paths.keys():
		var knot_path: Dictionary = _paths[existing_path_id]
		var knot_points: PackedVector3Array = knot_path["points"]
		var knot_distance := 0.0
		for knot_index in range(1, knot_points.size() - 1):
			knot_distance += knot_points[knot_index - 1].distance_to(knot_points[knot_index])
			var knot_position: Vector3 = knot_points[knot_index]
			for new_index in range(new_points.size() - 1):
				var new_start: Vector3 = new_points[new_index]
				var new_end: Vector3 = new_points[new_index + 1]
				var segment := Vector2(new_end.x - new_start.x, new_end.z - new_start.z)
				var segment_length_squared := segment.length_squared()
				if segment_length_squared <= 0.00000001:
					continue
				var offset := Vector2(knot_position.x - new_start.x, knot_position.z - new_start.z)
				var weight := clampf(offset.dot(segment) / segment_length_squared, 0.0, 1.0)
				if weight <= SEGMENT_ENDPOINT_EXCLUSION or weight >= 1.0 - SEGMENT_ENDPOINT_EXCLUSION:
					continue
				var projection := new_start.lerp(new_end, weight)
				var horizontal_distance := Vector2(knot_position.x - projection.x, knot_position.z - projection.z).length()
				if horizontal_distance > ENDPOINT_SNAP_DISTANCE or absf(knot_position.y - projection.y) > SEGMENT_SNAP_DISTANCE:
					continue
				crossings.append({
					"new_segment_index": new_index,
					"new_weight": weight,
					"new_distance": float(new_distance_before[new_index]) + new_start.distance_to(new_end) * weight,
					"existing_path_id": str(existing_path_id),
					"existing_distance": knot_distance,
					"existing_position": knot_position,
					"existing_knot_index": knot_index
				})
		var existing: Dictionary = _paths[existing_path_id]
		var existing_points: PackedVector3Array = existing["points"]
		var existing_distance_before := 0.0
		for existing_index in range(existing_points.size() - 1):
			var existing_start: Vector3 = existing_points[existing_index]
			var existing_end: Vector3 = existing_points[existing_index + 1]
			var existing_length := existing_start.distance_to(existing_end)
			for new_index in range(new_points.size() - 1):
				var intersection := _segment_intersection_weights(new_points[new_index], new_points[new_index + 1], existing_start, existing_end)
				if intersection.is_empty():
					continue
				var new_weight := float(intersection["first"])
				var existing_weight := float(intersection["second"])
				var new_position := new_points[new_index].lerp(new_points[new_index + 1], new_weight)
				var existing_position := existing_start.lerp(existing_end, existing_weight)
				if absf(new_position.y - existing_position.y) > SEGMENT_SNAP_DISTANCE:
					continue
				crossings.append({
					"new_segment_index": new_index,
					"new_weight": new_weight,
					"new_distance": float(new_distance_before[new_index]) + new_points[new_index].distance_to(new_points[new_index + 1]) * new_weight,
					"existing_path_id": str(existing_path_id),
					"existing_distance": existing_distance_before + existing_length * existing_weight,
					"existing_position": existing_position
				})
			existing_distance_before += existing_length
	return crossings

func _segment_intersection_weights(first_start: Vector3, first_end: Vector3, second_start: Vector3, second_end: Vector3) -> Dictionary:
	var first_origin := Vector2(first_start.x, first_start.z)
	var first_direction := Vector2(first_end.x - first_start.x, first_end.z - first_start.z)
	var second_origin := Vector2(second_start.x, second_start.z)
	var second_direction := Vector2(second_end.x - second_start.x, second_end.z - second_start.z)
	var denominator := first_direction.cross(second_direction)
	if absf(denominator) <= 0.00001:
		return {}
	var offset := second_origin - first_origin
	var first_weight := offset.cross(second_direction) / denominator
	var second_weight := offset.cross(first_direction) / denominator
	if first_weight <= SEGMENT_ENDPOINT_EXCLUSION or first_weight >= 1.0 - SEGMENT_ENDPOINT_EXCLUSION:
		return {}
	if second_weight <= SEGMENT_ENDPOINT_EXCLUSION or second_weight >= 1.0 - SEGMENT_ENDPOINT_EXCLUSION:
		return {}
	return {"first": first_weight, "second": second_weight}

func _resolve_or_split_endpoint(position: Vector3) -> int:
	for node_id in _nodes.keys():
		var existing: Vector3 = _nodes[node_id]["position"]
		if existing.distance_to(position) <= ENDPOINT_SNAP_DISTANCE:
			return int(node_id)
	for path_id in _paths.keys():
		var path: Dictionary = _paths[path_id]
		var path_points: PackedVector3Array = path["points"]
		for knot_index in range(1, path_points.size() - 1):
			var knot := path_points[knot_index]
			var horizontal_distance := Vector2(position.x - knot.x, position.z - knot.z).length()
			if horizontal_distance <= ENDPOINT_SNAP_DISTANCE and absf(position.y - knot.y) <= SEGMENT_SNAP_DISTANCE:
				return _split_path_at_knot(str(path_id), knot_index, knot)
	var best_path_id := ""
	var best_segment_index := -1
	var best_weight := 0.0
	var best_projection := Vector3.ZERO
	var best_distance := SEGMENT_SNAP_DISTANCE
	for path_id in _paths.keys():
		var path: Dictionary = _paths[path_id]
		var path_points: PackedVector3Array = path["points"]
		for index in range(path_points.size() - 1):
			var start := path_points[index]
			var finish := path_points[index + 1]
			var segment := Vector2(finish.x - start.x, finish.z - start.z)
			var segment_length_squared := segment.length_squared()
			if segment_length_squared <= 0.00000001:
				continue
			var offset := Vector2(position.x - start.x, position.z - start.z)
			var weight := clampf(offset.dot(segment) / segment_length_squared, 0.0, 1.0)
			if weight <= SEGMENT_ENDPOINT_EXCLUSION or weight >= 1.0 - SEGMENT_ENDPOINT_EXCLUSION:
				continue
			var projection := start.lerp(finish, weight)
			var horizontal_distance := Vector2(position.x - projection.x, position.z - projection.z).length()
			var vertical_distance := absf(position.y - projection.y)
			if vertical_distance > SEGMENT_SNAP_DISTANCE or horizontal_distance >= best_distance:
				continue
			best_distance = horizontal_distance
			best_path_id = str(path_id)
			best_segment_index = index
			best_weight = weight
			best_projection = projection
	if not best_path_id.is_empty():
		return _split_path_at(best_path_id, best_segment_index, best_weight, best_projection)
	return _find_or_create_endpoint(position)

func _split_path_at_knot(path_id: String, knot_index: int, split_position: Vector3) -> int:
	if not _paths.has(path_id):
		return -1
	var original: Dictionary = _paths[path_id]
	var old_points: PackedVector3Array = original["points"]
	var old_widths: PackedFloat32Array = original["widths"]
	if knot_index <= 0 or knot_index >= old_points.size() - 1:
		return -1
	var split_node_id := _next_node_id
	_next_node_id += 1
	var first_points := PackedVector3Array()
	var first_widths := PackedFloat32Array()
	var second_points := PackedVector3Array()
	var second_widths := PackedFloat32Array()
	for index in range(knot_index + 1):
		first_points.append(old_points[index])
		first_widths.append(old_widths[index])
	for index in range(knot_index, old_points.size()):
		second_points.append(old_points[index])
		second_widths.append(old_widths[index])
	var first_length := 0.0
	for index in range(1, first_points.size()):
		first_length += first_points[index - 1].distance_to(first_points[index])
	var second_length := 0.0
	for index in range(1, second_points.size()):
		second_length += second_points[index - 1].distance_to(second_points[index])
	if first_length < MIN_PATH_LENGTH or second_length < MIN_PATH_LENGTH:
		_next_node_id -= 1
		return -1
	return _commit_path_split(path_id, split_node_id, split_position, first_points, first_widths, second_points, second_widths, first_length, second_length)

func _split_path_at(path_id: String, segment_index: int, weight: float, split_position: Vector3) -> int:
	if not _paths.has(path_id):
		return -1
	var original: Dictionary = _paths[path_id]
	var old_points: PackedVector3Array = original["points"]
	var old_widths: PackedFloat32Array = original["widths"]
	if segment_index < 0 or segment_index >= old_points.size() - 1:
		return -1
	var split_node_id := _next_node_id
	_next_node_id += 1
	var split_width := lerpf(old_widths[segment_index], old_widths[segment_index + 1], weight)
	var first_points := PackedVector3Array()
	var first_widths := PackedFloat32Array()
	for index in range(segment_index + 1):
		first_points.append(old_points[index])
		first_widths.append(old_widths[index])
	first_points.append(split_position)
	first_widths.append(split_width)
	var second_points := PackedVector3Array([split_position])
	var second_widths := PackedFloat32Array([split_width])
	for index in range(segment_index + 1, old_points.size()):
		second_points.append(old_points[index])
		second_widths.append(old_widths[index])
	var first_length := 0.0
	for index in range(1, first_points.size()):
		first_length += first_points[index - 1].distance_to(first_points[index])
	var second_length := 0.0
	for index in range(1, second_points.size()):
		second_length += second_points[index - 1].distance_to(second_points[index])
	if first_length < MIN_PATH_LENGTH or second_length < MIN_PATH_LENGTH:
		_next_node_id -= 1
		return -1
	return _commit_path_split(path_id, split_node_id, split_position, first_points, first_widths, second_points, second_widths, first_length, second_length)

func _commit_path_split(path_id: String, split_node_id: int, split_position: Vector3, first_points: PackedVector3Array, first_widths: PackedFloat32Array, second_points: PackedVector3Array, second_widths: PackedFloat32Array, first_length: float, second_length: float) -> int:
	var original: Dictionary = _paths[path_id]
	var second_path_id := "%s#split-%d" % [path_id, split_node_id]
	while _paths.has(second_path_id):
		second_path_id += "-x"
	var old_start_node := int(original["start_node"])
	var old_end_node := int(original["end_node"])
	_nodes[old_end_node]["paths"].erase(path_id)
	_nodes[old_end_node]["paths"].append(second_path_id)
	_paths[path_id] = {
		"start_node": old_start_node,
		"end_node": split_node_id,
		"points": first_points,
		"widths": first_widths,
		"length": first_length
	}
	_paths[second_path_id] = {
		"start_node": split_node_id,
		"end_node": old_end_node,
		"points": second_points,
		"widths": second_widths,
		"length": second_length
	}
	_nodes[split_node_id] = {
		"position": split_position,
		"paths": [path_id, second_path_id]
	}
	return split_node_id

func set_path_widths(path_id: String, widths: PackedFloat32Array) -> bool:
	if not _paths.has(path_id):
		return false
	var current: Dictionary = _paths[path_id]
	var points: PackedVector3Array = current["points"]
	if widths.size() != points.size():
		return false
	for width in widths:
		if not is_finite(width) or width < MIN_ROAD_WIDTH or width > MAX_ROAD_WIDTH:
			return false
	_paths[path_id]["widths"] = widths.duplicate()
	return true

func remove_path(path_id: String) -> bool:
	if not _paths.has(path_id):
		return false
	var path: Dictionary = _paths[path_id]
	for node_id in [int(path["start_node"]), int(path["end_node"])]:
		if _nodes.has(node_id):
			_nodes[node_id]["paths"].erase(path_id)
			if _nodes[node_id]["paths"].is_empty():
				_nodes.erase(node_id)
	_paths.erase(path_id)
	return true

func get_path(path_id: String) -> Dictionary:
	if not _paths.has(path_id):
		return {}
	var result: Dictionary = _paths[path_id].duplicate(true)
	return result

func get_node_paths(node_id: int) -> PackedStringArray:
	if not _nodes.has(node_id):
		return PackedStringArray()
	var result := PackedStringArray()
	for path_id in _nodes[node_id]["paths"]:
		result.append(str(path_id))
	result.sort()
	return result

func get_connected_paths(path_id: String) -> PackedStringArray:
	if not _paths.has(path_id):
		return PackedStringArray()
	var result := PackedStringArray()
	var path: Dictionary = _paths[path_id]
	for node_id in [int(path["start_node"]), int(path["end_node"])]:
		for adjacent_id in get_node_paths(node_id):
			if adjacent_id != path_id and not result.has(adjacent_id):
				result.append(adjacent_id)
	result.sort()
	return result

func get_path_count() -> int:
	return _paths.size()

func get_path_ids() -> PackedStringArray:
	var result := PackedStringArray()
	for path_id in _paths.keys():
		result.append(str(path_id))
	result.sort()
	return result

func get_node_ids() -> PackedInt32Array:
	var result := PackedInt32Array()
	for node_id in _nodes.keys():
		result.append(int(node_id))
	result.sort()
	return result

func get_node_position(node_id: int) -> Vector3:
	if not _nodes.has(node_id):
		return Vector3.INF
	return _nodes[node_id]["position"]

func get_path_endpoint_nodes(path_id: String) -> Vector2i:
	if not _paths.has(path_id):
		return Vector2i(-1, -1)
	var path: Dictionary = _paths[path_id]
	return Vector2i(int(path["start_node"]), int(path["end_node"]))

func get_connected_component(path_id: String) -> PackedStringArray:
	if not _paths.has(path_id):
		return PackedStringArray()
	var visited := {}
	var pending: Array[String] = [path_id]
	while not pending.is_empty():
		var current: String = pending.pop_front()
		if visited.has(current):
			continue
		visited[current] = true
		for adjacent in get_connected_paths(current):
			if not visited.has(adjacent):
				pending.append(adjacent)
	var result := PackedStringArray()
	for connected_id in visited.keys():
		result.append(str(connected_id))
	result.sort()
	return result

func are_paths_connected(first_path_id: String, second_path_id: String) -> bool:
	if not _paths.has(first_path_id) or not _paths.has(second_path_id):
		return false
	return get_connected_component(first_path_id).has(second_path_id)

func validate() -> Array[String]:
	var errors: Array[String] = []
	for path_id in _paths.keys():
		var path: Dictionary = _paths[path_id]
		var start_id := int(path.get("start_node", -1))
		var end_id := int(path.get("end_node", -1))
		if start_id == end_id or not _nodes.has(start_id) or not _nodes.has(end_id):
			errors.append("Path %s has missing or identical endpoint nodes." % str(path_id))
			continue
		if not _nodes[start_id]["paths"].has(path_id):
			errors.append("Start node does not reference path %s." % str(path_id))
		if not _nodes[end_id]["paths"].has(path_id):
			errors.append("End node does not reference path %s." % str(path_id))
		var points: PackedVector3Array = path.get("points", PackedVector3Array())
		var widths: PackedFloat32Array = path.get("widths", PackedFloat32Array())
		if points.size() < 2 or widths.size() != points.size():
			errors.append("Path %s has invalid point/width arrays." % str(path_id))
			continue
		if _nodes[start_id]["position"].distance_to(points[0]) > ENDPOINT_SNAP_DISTANCE:
			errors.append("Path %s start point does not match its graph node." % str(path_id))
		if _nodes[end_id]["position"].distance_to(points[points.size() - 1]) > ENDPOINT_SNAP_DISTANCE:
			errors.append("Path %s end point does not match its graph node." % str(path_id))
	for node_id in _nodes.keys():
		var node: Dictionary = _nodes[node_id]
		var attached: Array = node.get("paths", [])
		if attached.is_empty():
			errors.append("Graph node %s is orphaned." % str(node_id))
		for path_id in attached:
			if not _paths.has(path_id):
				errors.append("Graph node %s references missing path %s." % [str(node_id), str(path_id)])
				continue
			var endpoints := get_path_endpoint_nodes(str(path_id))
			if endpoints.x != int(node_id) and endpoints.y != int(node_id):
				errors.append("Graph node %s references non-incident path %s." % [str(node_id), str(path_id)])
	return errors

func get_node_count() -> int:
	return _nodes.size()

func get_junction_count() -> int:
	var count := 0
	for node in _nodes.values():
		if node["paths"].size() >= 3:
			count += 1
	return count

func to_dict() -> Dictionary:
	var snapshot := NetworkData.from_graph(self)
	return snapshot.to_dict() if snapshot != null else {}

static func from_dict(data: Dictionary) -> RoadGraphV3:
	var snapshot := NetworkData.from_dict(data)
	if snapshot == null:
		return null
	var graph := RoadGraphV3.new()
	var maximum_node_id := 0
	for junction in snapshot.junctions:
		var attached: Array[String] = []
		for path_id in junction.connected_path_ids:
			attached.append(path_id)
		graph._nodes[junction.id] = {
			"position": junction.position,
			"paths": attached
		}
		maximum_node_id = maxi(maximum_node_id, junction.id)
	for path in snapshot.paths:
		var total_length := 0.0
		for index in range(1, path.points.size()):
			total_length += path.points[index - 1].distance_to(path.points[index])
		graph._paths[path.id] = {
			"start_node": path.start_node,
			"end_node": path.end_node,
			"points": path.points.duplicate(),
			"widths": path.widths.duplicate(),
			"length": total_length
		}
	graph._next_node_id = maximum_node_id + 1
	if not graph.validate().is_empty():
		return null
	return graph

func _find_or_create_endpoint(position: Vector3) -> int:
	for node_id in _nodes.keys():
		var existing: Vector3 = _nodes[node_id]["position"]
		if existing.distance_to(position) <= ENDPOINT_SNAP_DISTANCE:
			return int(node_id)
	var node_id := _next_node_id
	_next_node_id += 1
	_nodes[node_id] = {"position": position, "paths": []}
	return node_id

func _is_finite_vector(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)
