class_name RoadSystemV3
extends "res://scripts/roads_v3/RoadNetworkRuntimeV3.gd"
## City road domain layer over the independent V3 graph/runtime.
## Highway carriageways and connector are graph-owned but rendered by
## WorldPresentation; ramps and city roads are rendered by the V3 runtime.

const GATEWAY_PATH_ID := "__highway_gateway_connector__"
const HIGHWAY_EASTBOUND_PATH_ID := "__highway_eastbound__"
const HIGHWAY_WESTBOUND_PATH_ID := "__highway_westbound__"
const HIGHWAY_CONNECTOR_STUB_PATH_ID := "__highway_connector_stub__"
const HIGHWAY_RAMP_PREFIX := "__highway_ramp__"
const RAMP_START_STUB_PREFIX := "__ramp_stub_start__"
const RAMP_END_STUB_PREFIX := "__ramp_stub_end__"
const HIGHWAY_EASTBOUND_X := -49.0
const HIGHWAY_WESTBOUND_X := -61.0
const HIGHWAY_HALF_LENGTH := 350.0
const HIGHWAY_CARRIAGEWAY_WIDTH := 11.2
const GATEWAY_CONNECTOR_START_X := -43.38
const GATEWAY_CONNECTOR_END_X := -16.5
const GATEWAY_ANCHOR := Vector3(-45.0, 0.175, -1.0)
const GATEWAY_SURFACE_Y := 0.175
const HIGHWAY_SURFACE_Y := 0.164
const LEGACY_GATEWAY_CELL := Vector2i(-23, -1)
const LEGACY_CARDINAL_DIRECTIONS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

func _ready() -> void:
	if not initialize_gateway():
		push_error("[RoadSystemV3] Failed to initialize the permanent highway topology.")

func initialize_gateway() -> bool:
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null:
		return false
	if not _ensure_topology_path(
		candidate,
		HIGHWAY_EASTBOUND_PATH_ID,
		PackedVector3Array([
			Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH),
			Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH)
		]),
		PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, HIGHWAY_CARRIAGEWAY_WIDTH])
	):
		return false
	if not _ensure_topology_path(
		candidate,
		HIGHWAY_WESTBOUND_PATH_ID,
		PackedVector3Array([
			Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH),
			Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH)
		]),
		PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, HIGHWAY_CARRIAGEWAY_WIDTH])
	):
		return false
	if not _ensure_topology_path(candidate, GATEWAY_PATH_ID, _get_gateway_points(), _get_gateway_widths()):
		return false
	if not _ensure_topology_path(
		candidate,
		HIGHWAY_CONNECTOR_STUB_PATH_ID,
		PackedVector3Array([
			Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, 0.0),
			Vector3(GATEWAY_CONNECTOR_START_X, GATEWAY_SURFACE_Y, 0.0)
		]),
		PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, 8.0])
	):
		return false
	return _commit_candidate(candidate)

func _ensure_topology_path(candidate: RoadGraphV3, path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if not candidate.get_path(path_id).is_empty():
		return true
	return candidate.add_path(path_id, points, widths)

func _get_gateway_points() -> PackedVector3Array:
	return PackedVector3Array([
		GATEWAY_ANCHOR,
		Vector3(GATEWAY_CONNECTOR_START_X, GATEWAY_SURFACE_Y, 0.0),
		Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0)
	])

func _get_gateway_widths() -> PackedFloat32Array:
	return PackedFloat32Array([1.16, 8.0, 8.0])

func should_render_path(path_id: String) -> bool:
	return path_id.begins_with(HIGHWAY_RAMP_PREFIX) or not _is_protected_path_id(path_id)

func should_render_junction(source_graph: RoadGraphV3, node_id: int) -> bool:
	for path_id in source_graph.get_node_paths(node_id):
		if should_render_path(path_id):
			return true
	return false

func validate_build_path(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> Dictionary:
	if path_id.strip_edges().is_empty() or _is_protected_path_id(path_id):
		return {"valid": false, "error": "Invalid or reserved road path identifier."}
	if graph.get_path(path_id).size() > 0:
		return {"valid": false, "error": "A road path with this identifier already exists."}
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null:
		return {"valid": false, "error": "The current Road V3 graph could not be cloned."}
	if not candidate.add_path(path_id, points, widths):
		return {"valid": false, "error": "The road geometry is invalid or could not join the network."}
	if not candidate.are_paths_connected(path_id, GATEWAY_PATH_ID):
		return {"valid": false, "error": "The road must connect to the permanent highway gateway."}
	return {"valid": true, "error": "", "path_id": path_id}

func place_build_path(path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	var validation := validate_build_path(path_id, points, widths)
	if not bool(validation.get("valid", false)):
		return false
	return add_path(path_id, points, widths)

func register_highway_ramp(ramp_name: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if ramp_name.strip_edges().is_empty() or points.size() < 2 or points.size() != widths.size():
		return false
	var suffix := ramp_name.to_lower().replace(" ", "_")
	var ramp_path_id := HIGHWAY_RAMP_PREFIX + suffix
	if graph.get_path(GATEWAY_PATH_ID).is_empty() or not graph.get_path(ramp_path_id).is_empty():
		return false
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null:
		return false
	var start_stub_id := RAMP_START_STUB_PREFIX + suffix
	var end_stub_id := RAMP_END_STUB_PREFIX + suffix
	var start_stub := PackedVector3Array([
		Vector3(HIGHWAY_EASTBOUND_X, points[0].y, points[0].z),
		points[0]
	])
	var start_stub_widths := PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, widths[0]])
	var end_stub := PackedVector3Array([
		points[points.size() - 1],
		Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0)
	])
	var end_stub_widths := PackedFloat32Array([widths[widths.size() - 1], 8.0])
	if not candidate.add_path(start_stub_id, start_stub, start_stub_widths):
		return false
	if not candidate.add_path(ramp_path_id, points, widths):
		return false
	if not candidate.add_path(end_stub_id, end_stub, end_stub_widths):
		return false
	if not candidate.are_paths_connected(ramp_path_id, GATEWAY_PATH_ID):
		return false
	return _commit_candidate(candidate)

func migrate_legacy_roads(legacy_roads: Array) -> Dictionary:
	if not initialize_gateway():
		return {"valid": false, "error": "The permanent highway topology could not be initialized."}
	var cell_levels: Dictionary = {}
	for record in legacy_roads:
		if not record is Array or record.size() < 2:
			return {"valid": false, "error": "A legacy road record is malformed."}
		var cell := Vector2i(int(record[0]), int(record[1]))
		var level := clampi(int(record[2]) if record.size() >= 3 else 1, 1, 4)
		cell_levels[cell] = maxi(level, int(cell_levels.get(cell, 1)))
	cell_levels[LEGACY_GATEWAY_CELL] = 1

	var cells: Array[Vector2i] = []
	for cell in cell_levels.keys():
		cells.append(cell)
	cells.sort_custom(func(first: Vector2i, second: Vector2i) -> bool:
			return first.x < second.x or (first.x == second.x and first.y < second.y)
	)
	var adjacency: Dictionary = {}
	var total_edges := 0
	for cell in cells:
		var neighbors: Array[Vector2i] = []
		for direction in LEGACY_CARDINAL_DIRECTIONS:
			var neighbor: Vector2i = cell + direction
			if cell_levels.has(neighbor):
				neighbors.append(neighbor)
		adjacency[cell] = neighbors
		total_edges += neighbors.size()
	total_edges = int(total_edges / 2.0)

	for cell in cells:
		var cell_neighbors: Array = adjacency[cell]
		if cell_neighbors.is_empty() and cell != LEGACY_GATEWAY_CELL:
			return {"valid": false, "error": "The legacy road data contains an isolated road tile at %s." % str(cell)}
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null:
		return {"valid": false, "error": "The current Road V3 graph could not be cloned."}
	for existing_path_id in candidate.get_path_ids():
		if not _is_protected_path_id(existing_path_id):
			if not candidate.remove_path(existing_path_id):
				return {"valid": false, "error": "Could not clear the previous city-road graph."}

	var visited_edges: Dictionary = {}
	var chains: Array = []
	for start_cell in cells:
		var start_neighbors: Array = adjacency[start_cell]
		if start_neighbors.size() == 2 and start_cell != LEGACY_GATEWAY_CELL:
			continue
		for neighbor in start_neighbors:
			var first_edge := _legacy_edge_key(start_cell, neighbor)
			if visited_edges.has(first_edge):
				continue
			var chain: Array[Vector2i] = [start_cell]
			var previous_cell := start_cell
			var current_cell: Vector2i = neighbor
			visited_edges[first_edge] = true
			chain.append(current_cell)
			while current_cell != LEGACY_GATEWAY_CELL:
				var current_neighbors: Array = adjacency[current_cell]
				if current_neighbors.size() != 2:
					break
				var next_cell: Vector2i = current_neighbors[0]
				if next_cell == previous_cell:
					next_cell = current_neighbors[1]
				var next_edge := _legacy_edge_key(current_cell, next_cell)
				if visited_edges.has(next_edge):
					break
				visited_edges[next_edge] = true
				previous_cell = current_cell
				current_cell = next_cell
				chain.append(current_cell)
			if chain.size() >= 3 and chain[chain.size() - 1] == start_cell:
				chain.pop_back()
				var gateway_loop_mid := maxi(1, int(chain.size() / 2))
				var gateway_loop_first: Array[Vector2i] = []
				var gateway_loop_second: Array[Vector2i] = [chain[0]]
				for index in range(gateway_loop_mid + 1):
					gateway_loop_first.append(chain[index])
				for index in range(chain.size() - 1, gateway_loop_mid - 1, -1):
					gateway_loop_second.append(chain[index])
				if gateway_loop_first.size() >= 2 and gateway_loop_second.size() >= 2:
					chains.append(gateway_loop_first)
					chains.append(gateway_loop_second)
			elif chain.size() >= 2:
				chains.append(chain)

	# Any remaining unvisited edges belong to closed degree-two loops. Split
	# each loop into two endpoint-to-endpoint paths sharing opposite graph nodes.
	for start_cell in cells:
		for neighbor in adjacency[start_cell]:
			var first_edge := _legacy_edge_key(start_cell, neighbor)
			if visited_edges.has(first_edge):
				continue
			var ring: Array[Vector2i] = [start_cell]
			var previous_cell := start_cell
			var current_cell: Vector2i = neighbor
			visited_edges[first_edge] = true
			while current_cell != start_cell:
				ring.append(current_cell)
				var next_cell := Vector2i(2147483647, 2147483647)
				var current_neighbors: Array = adjacency[current_cell]
				for possible_next_variant in current_neighbors:
					var possible_next: Vector2i = possible_next_variant
					if possible_next != previous_cell:
						next_cell = possible_next
						break
				if next_cell.x == 2147483647:
					break
				var next_edge := _legacy_edge_key(current_cell, next_cell)
				if visited_edges.has(next_edge) and next_cell != start_cell:
					break
				visited_edges[next_edge] = true
				previous_cell = current_cell
				current_cell = next_cell
			if current_cell == start_cell and ring.size() >= 3:
				var opposite_index := maxi(1, int(ring.size() / 2))
				var first_loop: Array[Vector2i] = []
				var second_loop: Array[Vector2i] = [ring[0]]
				for index in range(opposite_index + 1):
					first_loop.append(ring[index])
				for index in range(ring.size() - 1, opposite_index - 1, -1):
					second_loop.append(ring[index])
				if first_loop.size() >= 2 and second_loop.size() >= 2:
					chains.append(first_loop)
					chains.append(second_loop)

	if visited_edges.size() != total_edges:
		return {"valid": false, "error": "The legacy road cells contain an unresolved or malformed loop."}
	var path_index := 0
	for chain_variant in chains:
		var chain: Array = chain_variant
		if chain.size() < 2:
			continue
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		for cell_variant in chain:
			var cell: Vector2i = cell_variant
			points.append(_legacy_cell_to_world(cell))
			widths.append(_legacy_width_for_level(int(cell_levels.get(cell, 1))))
		var path_id := "legacy_road_%04d" % path_index
		if not candidate.add_path(path_id, points, widths):
			return {"valid": false, "error": "Could not migrate legacy road chain %s." % str(chain)}
		path_index += 1
	for path_id in candidate.get_path_ids():
		if path_id.begins_with("legacy_road_") and not candidate.are_paths_connected(path_id, GATEWAY_PATH_ID):
			return {"valid": false, "error": "A legacy road component is disconnected from the highway gateway."}
	if not candidate.validate().is_empty():
		return {"valid": false, "error": "The migrated Road V3 graph failed topology validation."}
	if not _commit_candidate(candidate):
		return {"valid": false, "error": "The migrated Road V3 graph could not be rendered or committed."}
	return {"valid": true, "paths_created": path_index, "cells_migrated": cell_levels.size()}

func _legacy_cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3(float(cell.x) * 2.0 + 1.0, GATEWAY_SURFACE_Y, float(cell.y) * 2.0 + 1.0)

func _legacy_width_for_level(level: int) -> float:
	match clampi(level, 1, 4):
		1: return 1.16
		2: return 1.32
		3: return 1.48
		_: return 1.64

func _legacy_edge_key(first: Vector2i, second: Vector2i) -> String:
	var a := first
	var b := second
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		a = second
		b = first
	return "%d,%d|%d,%d" % [a.x, a.y, b.x, b.y]

func remove_build_path(path_id: String) -> bool:
	if _is_protected_path_id(path_id):
		return false
	return remove_path(path_id)

func clear_city_paths() -> bool:
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null or candidate.get_path(GATEWAY_PATH_ID).is_empty():
		return false
	for path_id in candidate.get_path_ids():
		if not _is_protected_path_id(path_id) and not candidate.remove_path(path_id):
			return false
	return _commit_candidate(candidate)

func _is_protected_path_id(path_id: String) -> bool:
	return (
		path_id == GATEWAY_PATH_ID
		or path_id.begins_with(GATEWAY_PATH_ID + "#split-")
		or path_id == HIGHWAY_EASTBOUND_PATH_ID
		or path_id.begins_with(HIGHWAY_EASTBOUND_PATH_ID + "#split-")
		or path_id == HIGHWAY_WESTBOUND_PATH_ID
		or path_id.begins_with(HIGHWAY_WESTBOUND_PATH_ID + "#split-")
		or path_id == HIGHWAY_CONNECTOR_STUB_PATH_ID
		or path_id.begins_with(HIGHWAY_CONNECTOR_STUB_PATH_ID + "#split-")
		or path_id.begins_with(RAMP_START_STUB_PREFIX)
		or path_id.begins_with(RAMP_END_STUB_PREFIX)
		or path_id.begins_with(HIGHWAY_RAMP_PREFIX)
	)

func is_path_gateway_connected(path_id: String) -> bool:
	return graph.are_paths_connected(path_id, GATEWAY_PATH_ID)

func has_gateway_road_access(world_position: Vector3, extra_clearance: float = 0.0) -> bool:
	if not is_finite(extra_clearance) or extra_clearance < 0.0:
		return false
	var sample := get_nearest_road_sample(world_position, GATEWAY_PATH_ID)
	if sample.is_empty():
		return false
	if float(sample["distance"]) > float(sample["width"]) * 0.5 + extra_clearance:
		return false
	return is_path_gateway_connected(str(sample["path_id"]))
