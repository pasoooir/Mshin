class_name RoadGraphV3
extends RefCounted
## New, vehicle-free road topology model.
## A path is an authored centreline with a width profile. Only coincident path
## endpoints become graph junctions; intermediate knots never create shortcuts.

const ENDPOINT_SNAP_DISTANCE := 0.02
const MIN_PATH_LENGTH := 0.05
const MIN_ROAD_WIDTH := 1.0
const MAX_ROAD_WIDTH := 64.0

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

	var start_node := _find_or_create_endpoint(points[0])
	var end_node := _find_or_create_endpoint(points[points.size() - 1])
	if start_node == end_node:
		if _nodes.has(start_node) and _nodes[start_node]["paths"].is_empty():
			_nodes.erase(start_node)
		return false
	_paths[path_id] = {
		"start_node": start_node,
		"end_node": end_node,
		"points": points.duplicate(),
		"widths": widths.duplicate(),
		"length": total_length
	}
	_nodes[start_node]["paths"].append(path_id)
	_nodes[end_node]["paths"].append(path_id)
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

func get_node_count() -> int:
	return _nodes.size()

func get_junction_count() -> int:
	var count := 0
	for node in _nodes.values():
		if node["paths"].size() >= 3:
			count += 1
	return count

func to_dict() -> Dictionary:
	var path_ids := _paths.keys()
	path_ids.sort()
	var serialized_paths: Array[Dictionary] = []
	for path_id in path_ids:
		var path: Dictionary = _paths[path_id]
		var point_data: Array[Dictionary] = []
		for index in range(path["points"].size()):
			var point: Vector3 = path["points"][index]
			point_data.append({
				"x": point.x, "y": point.y, "z": point.z,
				"width": float(path["widths"][index])
			})
		serialized_paths.append({
			"id": str(path_id),
			"start_node": int(path["start_node"]),
			"end_node": int(path["end_node"]),
			"points": point_data
		})
	return {"schema": 3, "paths": serialized_paths}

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
