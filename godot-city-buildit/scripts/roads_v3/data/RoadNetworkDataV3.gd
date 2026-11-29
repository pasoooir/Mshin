class_name RoadNetworkDataV3
extends RefCounted
## Versioned, serializable snapshot of the Road V3 graph.

const SCHEMA_VERSION := 3
const PathData = preload("res://scripts/roads_v3/data/RoadPathDataV3.gd")
const JunctionData = preload("res://scripts/roads_v3/data/RoadJunctionDataV3.gd")

var paths: Array[RoadPathDataV3] = []
var junctions: Array[RoadJunctionDataV3] = []

static func from_graph(graph: RoadGraphV3) -> RoadNetworkDataV3:
	if graph == null or not graph.validate().is_empty():
		return null
	var result := RoadNetworkDataV3.new()
	for path_id in graph.get_path_ids():
		var raw_path := graph.get_path(path_id)
		var endpoints: Vector2i = graph.get_path_endpoint_nodes(path_id)
		var path := PathData.new()
		path.id = path_id
		path.start_node = endpoints.x
		path.end_node = endpoints.y
		path.points = raw_path["points"].duplicate()
		path.widths = raw_path["widths"].duplicate()
		result.paths.append(path)
	var node_ids := {}
	for path in result.paths:
		node_ids[path.start_node] = true
		node_ids[path.end_node] = true
	var sorted_node_ids: Array = node_ids.keys()
	sorted_node_ids.sort()
	for node_id in sorted_node_ids:
		var junction := JunctionData.new()
		junction.id = int(node_id)
		junction.position = graph.get_node_position(int(node_id))
		junction.connected_path_ids = graph.get_node_paths(int(node_id))
		result.junctions.append(junction)
	return result

func is_valid() -> bool:
	var path_by_id := {}
	for path in paths:
		if path == null or not path.is_valid() or path_by_id.has(path.id):
			return false
		path_by_id[path.id] = path
	var junction_by_id := {}
	for junction in junctions:
		if junction == null or not junction.is_valid() or junction_by_id.has(junction.id):
			return false
		junction_by_id[junction.id] = junction
	for path in paths:
		if not junction_by_id.has(path.start_node) or not junction_by_id.has(path.end_node):
			return false
		var start_junction: RoadJunctionDataV3 = junction_by_id[path.start_node]
		var end_junction: RoadJunctionDataV3 = junction_by_id[path.end_node]
		if not start_junction.connected_path_ids.has(path.id):
			return false
		if not end_junction.connected_path_ids.has(path.id):
			return false
		if start_junction.position.distance_to(path.points[0]) > 0.02:
			return false
		if end_junction.position.distance_to(path.points[path.points.size() - 1]) > 0.02:
			return false
	for junction in junctions:
		for path_id in junction.connected_path_ids:
			if not path_by_id.has(path_id):
				return false
			var path: RoadPathDataV3 = path_by_id[path_id]
			if path.start_node != junction.id and path.end_node != junction.id:
				return false
	return true

func to_dict() -> Dictionary:
	if not is_valid():
		return {}
	var serialized_paths: Array[Dictionary] = []
	for path in paths:
		serialized_paths.append(path.to_dict())
	var serialized_junctions: Array[Dictionary] = []
	for junction in junctions:
		serialized_junctions.append(junction.to_dict())
	return {"schema": SCHEMA_VERSION, "paths": serialized_paths, "junctions": serialized_junctions}

static func from_dict(data: Dictionary) -> RoadNetworkDataV3:
	if int(data.get("schema", -1)) != SCHEMA_VERSION:
		return null
	var result := RoadNetworkDataV3.new()
	var raw_paths: Variant = data.get("paths", [])
	var raw_junctions: Variant = data.get("junctions", [])
	if not raw_paths is Array or not raw_junctions is Array:
		return null
	for item in raw_paths:
		if not item is Dictionary:
			return null
		result.paths.append(PathData.from_dict(item))
	for item in raw_junctions:
		if not item is Dictionary:
			return null
		result.junctions.append(JunctionData.from_dict(item))
	return result if result.is_valid() else null
