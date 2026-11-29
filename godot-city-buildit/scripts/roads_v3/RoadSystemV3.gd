class_name RoadSystemV3
extends "res://scripts/roads_v3/RoadNetworkRuntimeV3.gd"
## Authoritative V3 domain and renderer for city roads, highway carriageways,
## Gateway connector, shoulders, edge markings and junctions.
## WorldPresentation contributes only non-asphalt motorway infrastructure.

const GATEWAY_PATH_ID := "__highway_gateway_connector__"
const HIGHWAY_EASTBOUND_PATH_ID := "__highway_eastbound__"
const HIGHWAY_WESTBOUND_PATH_ID := "__highway_westbound__"
const HIGHWAY_CONNECTOR_STUB_PATH_ID := "__highway_connector_stub__"
const STARTER_ACCESS_PATH_ID := "__starter_city_access__"
const HIGHWAY_RAMP_PREFIX := "__highway_ramp__"
const EASTBOUND_ENTRY_RAMP_ID := HIGHWAY_RAMP_PREFIX + "eastbound_entry"
const EASTBOUND_EXIT_RAMP_ID := HIGHWAY_RAMP_PREFIX + "eastbound_exit"
const WESTBOUND_ENTRY_RAMP_ID := HIGHWAY_RAMP_PREFIX + "westbound_entry"
const WESTBOUND_EXIT_RAMP_ID := HIGHWAY_RAMP_PREFIX + "westbound_exit"
const HIGHWAY_RAMP_WIDTH := 4.4
const RAMP_START_STUB_PREFIX := "__ramp_stub_start__"
const RAMP_END_STUB_PREFIX := "__ramp_stub_end__"
const HIGHWAY_EASTBOUND_X := -49.0
const HIGHWAY_WESTBOUND_X := -61.0
const HIGHWAY_HALF_LENGTH := 350.0
const HIGHWAY_CARRIAGEWAY_WIDTH := 11.2
const GATEWAY_CONNECTOR_START_X := -43.38
const GATEWAY_CONNECTOR_END_X := -16.5
const GATEWAY_SURFACE_Y := 0.175
const HIGHWAY_SURFACE_Y := 0.164
const LEGACY_GATEWAY_CELL := Vector2i(-23, -1)
const ROAD_COST_PER_CELL := 50
const ROAD_UPGRADE_COSTS_PER_LEVEL := [300, 1200, 1500]
const ROAD_UPGRADE_REQUIRED_LEVELS := [9, 15, 20]
const CITY_ROAD_WIDTHS := [1.16, 1.32, 1.48, 1.64]
const ROAD_SURFACE_Y := 0.175
const ROAD_ACCESS_CLEARANCE := 0.35
const LEGACY_CARDINAL_DIRECTIONS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

signal road_placed(grid_pos: Vector2i)
signal road_removed(grid_pos: Vector2i)
signal road_upgraded(grid_pos: Vector2i, new_level: int)

var is_road_upgrade_mode: bool = false
var _next_city_path_serial: int = 1

func get_path_edge_marking_sides(path_id: String) -> Array:
	# Divided-highway inner edges are solid yellow beside the median; only the
	# outer shoulder edge is rendered white by Road V3.
	if path_id == HIGHWAY_EASTBOUND_PATH_ID:
		return [-1.0]
	if path_id == HIGHWAY_WESTBOUND_PATH_ID:
		return [1.0]
	return [1.0, -1.0]

func should_render_lane_guides(path_id: String) -> bool:
	# The two motorway carriageways already receive their own lane dashes from
	# WorldPresentation. City roads and the two-way gateway receive center dashes
	# and directional arrows from the Road V3 renderer.
	return path_id != HIGHWAY_EASTBOUND_PATH_ID and path_id != HIGHWAY_WESTBOUND_PATH_ID

func should_render_center_dashes(path_id: String) -> bool:
	# A one-lane directional ramp has no center separator; keep its edge lines
	# and directional arrows without painting a false lane divider.
	return should_render_lane_guides(path_id) and not path_id.begins_with(HIGHWAY_RAMP_PREFIX)

func should_render_direction_arrows(path_id: String) -> bool:
	return should_render_lane_guides(path_id)

func should_render_street_lighting(path_id: String) -> bool:
	# The permanent motorway has its own tall, widely spaced lighting system.
	return path_id != HIGHWAY_EASTBOUND_PATH_ID and path_id != HIGHWAY_WESTBOUND_PATH_ID

func _ready() -> void:
	# Headless gameplay tests need the authoritative graph and generated-mesh
	# counts, but the dummy renderer cannot host MeshInstance3D surfaces.
	if DisplayServer.get_name() == "headless":
		set_render_scene_nodes_enabled(false)
	if not initialize_gateway():
		push_error("[RoadSystemV3] Failed to initialize the permanent highway topology.")

func initialize_gateway() -> bool:
	if _has_current_gateway_topology():
		return true
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null:
		return false
	return _normalize_gateway_candidate(candidate)

func _has_current_gateway_topology() -> bool:
	var required_path_ids := [
		HIGHWAY_EASTBOUND_PATH_ID,
		HIGHWAY_WESTBOUND_PATH_ID,
		GATEWAY_PATH_ID,
		STARTER_ACCESS_PATH_ID,
		EASTBOUND_ENTRY_RAMP_ID,
		EASTBOUND_EXIT_RAMP_ID,
		WESTBOUND_ENTRY_RAMP_ID,
		WESTBOUND_EXIT_RAMP_ID
	]
	for required_path_id in required_path_ids:
		if graph.get_path(required_path_id).is_empty():
			return false
	if not graph.get_path(HIGHWAY_CONNECTOR_STUB_PATH_ID).is_empty():
		return false
	for ramp_id in [EASTBOUND_ENTRY_RAMP_ID, EASTBOUND_EXIT_RAMP_ID, WESTBOUND_ENTRY_RAMP_ID, WESTBOUND_EXIT_RAMP_ID]:
		if graph.get_path(ramp_id).is_empty() or not graph.are_paths_connected(ramp_id, GATEWAY_PATH_ID):
			return false
	if not graph.are_paths_connected(EASTBOUND_ENTRY_RAMP_ID, HIGHWAY_EASTBOUND_PATH_ID):
		return false
	if not graph.are_paths_connected(EASTBOUND_EXIT_RAMP_ID, HIGHWAY_EASTBOUND_PATH_ID):
		return false
	if not graph.are_paths_connected(WESTBOUND_ENTRY_RAMP_ID, HIGHWAY_WESTBOUND_PATH_ID):
		return false
	if not graph.are_paths_connected(WESTBOUND_EXIT_RAMP_ID, HIGHWAY_WESTBOUND_PATH_ID):
		return false
	var gateway: Dictionary = graph.get_path(GATEWAY_PATH_ID)
	var gateway_points: PackedVector3Array = gateway.get("points", PackedVector3Array())
	var gateway_widths: PackedFloat32Array = gateway.get("widths", PackedFloat32Array())
	if gateway_points.size() < 2 or gateway_widths.size() != gateway_points.size():
		return false
	if not is_equal_approx(gateway_points[0].x, GATEWAY_CONNECTOR_START_X) or not is_equal_approx(gateway_points[0].z, 0.0):
		return false
	for point in gateway_points:
		if not is_equal_approx(point.z, 0.0):
			return false
	for width in gateway_widths:
		if not is_equal_approx(width, 8.0):
			return false
	var starter_access: Dictionary = graph.get_path(STARTER_ACCESS_PATH_ID)
	var starter_points: PackedVector3Array = starter_access.get("points", PackedVector3Array())
	if starter_points.size() < 2 or starter_points[0].distance_to(Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0)) > 0.001:
		return false
	return true

func restore_network(snapshot: Dictionary) -> bool:
	# Saved networks from earlier builds can contain separate entry/exit ramps.
	# Normalize them before committing so legacy ramps never flash into view.
	var candidate := RoadGraphV3.from_dict(snapshot)
	if candidate == null:
		return false
	return _normalize_gateway_candidate(candidate)

func _normalize_gateway_candidate(candidate: RoadGraphV3) -> bool:
	# Rebuild the protected connector paths so older saves cannot retain the
	# former split ramps or the previous narrow/offset gateway geometry.
	for old_path_id in candidate.get_path_ids():
		if old_path_id.begins_with(HIGHWAY_EASTBOUND_PATH_ID) or old_path_id.begins_with(HIGHWAY_WESTBOUND_PATH_ID) or old_path_id.begins_with(HIGHWAY_CONNECTOR_STUB_PATH_ID) or old_path_id.begins_with(GATEWAY_PATH_ID) or old_path_id.begins_with(STARTER_ACCESS_PATH_ID) or old_path_id.begins_with(HIGHWAY_RAMP_PREFIX) or old_path_id.begins_with(RAMP_START_STUB_PREFIX) or old_path_id.begins_with(RAMP_END_STUB_PREFIX):
			if not candidate.remove_path(old_path_id):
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
		STARTER_ACCESS_PATH_ID,
		PackedVector3Array([
			Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0),
			Vector3(3.0, GATEWAY_SURFACE_Y, 1.0)
		]),
		PackedFloat32Array([8.0, 1.16])
	):
		return false
	if not _append_directional_ramps(candidate):
		return false
	return _commit_candidate(candidate)

func _ensure_topology_path(candidate: RoadGraphV3, path_id: String, points: PackedVector3Array, widths: PackedFloat32Array) -> bool:
	if not candidate.get_path(path_id).is_empty():
		return true
	return candidate.add_path(path_id, points, widths)

func _get_gateway_points() -> PackedVector3Array:
	# One straight two-way road: exactly one lane in each direction.
	return PackedVector3Array([
		Vector3(GATEWAY_CONNECTOR_START_X, GATEWAY_SURFACE_Y, 0.0),
		Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0)
	])

func _get_gateway_widths() -> PackedFloat32Array:
	return PackedFloat32Array([8.0, 8.0])

func should_render_path(path_id: String) -> bool:
	# Directional motorway ramps are first-class Road V3 surfaces.
	if path_id.begins_with(RAMP_START_STUB_PREFIX) or path_id.begins_with(RAMP_END_STUB_PREFIX) or path_id.begins_with(HIGHWAY_CONNECTOR_STUB_PATH_ID):
		return false
	# All permanent highway, Gateway connector and city-road asphalt is
	# rendered from this graph. Only topology-only nodes remain hidden.
	return (
		path_id.begins_with(HIGHWAY_EASTBOUND_PATH_ID)
		or path_id.begins_with(HIGHWAY_WESTBOUND_PATH_ID)
		or path_id.begins_with(HIGHWAY_CONNECTOR_STUB_PATH_ID)
		or path_id.begins_with(GATEWAY_PATH_ID)
		or path_id.begins_with(STARTER_ACCESS_PATH_ID)
		or path_id.begins_with(HIGHWAY_RAMP_PREFIX)
		or not _is_protected_path_id(path_id)
	)

func get_path_shoulder_width(path_id: String) -> float:
	if path_id.begins_with(HIGHWAY_EASTBOUND_PATH_ID) or path_id.begins_with(HIGHWAY_WESTBOUND_PATH_ID):
		return 1.8
	if path_id.begins_with(GATEWAY_PATH_ID):
		return 0.55
	if path_id.begins_with(HIGHWAY_RAMP_PREFIX):
		return 0.65
	return super.get_path_shoulder_width(path_id)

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

func migrate_legacy_roads(legacy_roads: Array) -> Dictionary:
	# Save restoration already normalizes the gateway. Initialize only when the
	# runtime has no gateway at all; re-normalizing here would mutate a graph
	# before an invalid legacy migration can be rejected atomically.
	if graph.get_path(GATEWAY_PATH_ID).is_empty() and not initialize_gateway():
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
	# The old Gateway tile was centred at (-45, -1). Snap that legacy anchor
	# onto the new straight connector start so migrated city roads stay joined.
	if cell == LEGACY_GATEWAY_CELL:
		return Vector3(GATEWAY_CONNECTOR_START_X, GATEWAY_SURFACE_Y, 0.0)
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

func _get_autoload_node(autoload_name: String) -> Node:
	return get_node_or_null("/root/" + autoload_name) if is_inside_tree() else null

func set_road_mode(active: bool) -> void:
	is_road_upgrade_mode = false
	if active:
		var build_manager := _get_autoload_node("BuildManager")
		if build_manager != null:
			build_manager.call("cancel_placement")
	super.set_road_mode(active)

func set_road_upgrade_mode(active: bool) -> void:
	is_road_mode = false
	is_road_upgrade_mode = active
	if active:
		cancel_stroke()
		var build_manager := _get_autoload_node("BuildManager")
		if build_manager != null:
			build_manager.call("cancel_placement")
	road_mode_changed.emit(is_road_mode or is_road_upgrade_mode)

func begin_stroke(start: Vector3, width: float = 1.16) -> bool:
	var nearest := get_nearest_road_sample(start, GATEWAY_PATH_ID)
	if nearest.is_empty() or float(nearest["distance"]) > float(nearest["width"]) * 0.5 + ROAD_ACCESS_CLEARANCE:
		return false
	return super.begin_stroke(nearest["point"], width)

func append_stroke_point(point: Vector3, width: float = 1.16) -> bool:
	var nearest := get_nearest_road_sample(point, GATEWAY_PATH_ID)
	var snapped_point := point
	if not nearest.is_empty() and float(nearest["distance"]) <= float(nearest["width"]) * 0.5 + ROAD_ACCESS_CLEARANCE:
		snapped_point = nearest["point"]
	return super.append_stroke_point(snapped_point, width)

func validate_active_stroke() -> Dictionary:
	var points := get_stroke_preview_points()
	var widths := get_stroke_preview_widths()
	if points.size() < 2:
		return {"valid": false, "error": "Drag from an existing road to another connected point.", "cells": [], "cost": 0}
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if candidate == null:
		return {"valid": false, "error": "The Road V3 graph could not be staged.", "cells": [], "cost": 0}
	var path_id := "__active_stroke_validation__"
	var serial := 0
	while not candidate.get_path(path_id).is_empty():
		serial += 1
		path_id = "__active_stroke_validation_%d__" % serial
	if not candidate.add_path(path_id, points, widths):
		return {"valid": false, "error": "The stroke geometry cannot join the road network.", "cells": [], "cost": 0}
	if not candidate.are_paths_connected(path_id, GATEWAY_PATH_ID):
		return {"valid": false, "error": "The route must connect to the permanent highway network at both ends.", "cells": [], "cost": 0}
	var build_manager := _get_autoload_node("BuildManager")
	var land_manager := _get_autoload_node("LandExpansionManager")
	var economy_manager := _get_autoload_node("EconomyManager")
	if build_manager == null or land_manager == null or economy_manager == null:
		return {"valid": false, "error": "City services are not ready for road construction.", "cells": [], "cost": 0}
	var cells: Dictionary = {}
	var cost := 0
	for segment_index in range(points.size() - 1):
		var segment_start: Vector3 = points[segment_index]
		var segment_end: Vector3 = points[segment_index + 1]
		var sample_count := maxi(1, ceili(segment_start.distance_to(segment_end) / 0.5))
		for sample_index in range(sample_count + 1):
			var sample_position := segment_start.lerp(segment_end, float(sample_index) / float(sample_count))
			var cell: Vector2i = build_manager.call("world_to_grid", sample_position)
			if cells.has(cell):
				continue
			cells[cell] = true
			if bool(land_manager.call("is_cell_in_highway_asphalt_reserve", cell)):
				return {"valid": false, "error": "The route crosses the permanent highway asphalt corridor.", "cells": cells.keys(), "cost": cost}
			if has_road(cell):
				continue
			if not bool(build_manager.call("is_inside_world", cell)) or not bool(land_manager.call("is_cell_unlocked", cell)):
				return {"valid": false, "error": "The route crosses land outside the unlocked build area.", "cells": cells.keys(), "cost": cost}
			if not bool(land_manager.call("is_cell_road_buildable", cell)) or not bool(build_manager.call("is_cell_free", cell, Vector2i.ONE, true)):
				return {"valid": false, "error": "The route crosses a reserved or occupied plot.", "cells": cells.keys(), "cost": cost}
			cost += ROAD_COST_PER_CELL
	if not bool(economy_manager.call("can_afford", cost)):
		return {"valid": false, "error": "Not enough Simoleons. This route costs %d." % cost, "cells": cells.keys(), "cost": cost}
	return {"valid": true, "error": "", "cells": cells.keys(), "cost": cost}

func commit_active_stroke() -> bool:
	var validation := validate_active_stroke()
	if not bool(validation.get("valid", false)):
		return false
	var cost := int(validation.get("cost", 0))
	var cells: Array = validation.get("cells", [])
	var economy_manager := _get_autoload_node("EconomyManager")
	if economy_manager == null:
		return false
	if cost > 0 and not bool(economy_manager.call("spend_simoleons", cost)):
		return false
	var path_id := "city_road_%06d" % _next_city_path_serial
	while not graph.get_path(path_id).is_empty():
		_next_city_path_serial += 1
		path_id = "city_road_%06d" % _next_city_path_serial
	_next_city_path_serial += 1
	if not super.commit_stroke(path_id):
		if cost > 0:
			economy_manager.call("add_simoleons", cost)
		return false
	for cell_variant in cells:
		var cell: Vector2i = cell_variant
		road_placed.emit(cell)
	return true

func _cell_world_position(cell: Vector2i) -> Vector3:
	return Vector3(float(cell.x) * 2.0 + 1.0, ROAD_SURFACE_Y, float(cell.y) * 2.0 + 1.0)

func _path_id_at_cell(cell: Vector2i) -> String:
	var sample := get_nearest_road_sample(_cell_world_position(cell))
	if sample.is_empty() or float(sample["distance"]) > maxf(float(sample["width"]) * 0.5, ROAD_ACCESS_CLEARANCE):
		return ""
	var path_id := str(sample["path_id"])
	if _is_protected_path_id(path_id):
		return ""
	return path_id

func has_road(cell: Vector2i) -> bool:
	var sample := get_nearest_road_sample(_cell_world_position(cell))
	return not sample.is_empty() and float(sample["distance"]) <= maxf(float(sample["width"]) * 0.5, ROAD_ACCESS_CLEARANCE)

func has_road_near_position(world_position: Vector3, clearance: float = ROAD_ACCESS_CLEARANCE) -> bool:
	if not is_finite(clearance) or clearance < 0.0:
		return false
	var sample := get_nearest_road_sample(world_position)
	return not sample.is_empty() and float(sample["distance"]) <= float(sample["width"]) * 0.5 + clearance

func is_road_connected_to_gateway(cell: Vector2i) -> bool:
	var sample := get_nearest_road_sample(_cell_world_position(cell), GATEWAY_PATH_ID)
	return not sample.is_empty() and float(sample["distance"]) <= maxf(float(sample["width"]) * 0.5, ROAD_ACCESS_CLEARANCE) and is_path_gateway_connected(str(sample["path_id"]))

func validate_road_path(path_cells: Array) -> Dictionary:
	if path_cells.size() < 2:
		return {"valid": false, "error": "A road route needs at least two connected points.", "cells": [], "cost": 0}
	var build_manager := _get_autoload_node("BuildManager")
	var land_manager := _get_autoload_node("LandExpansionManager")
	var economy_manager := _get_autoload_node("EconomyManager")
	if build_manager == null or land_manager == null or economy_manager == null:
		return {"valid": false, "error": "City services are not ready for road construction.", "cells": [], "cost": 0}
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	var unique_cells: Array[Vector2i] = []
	for cell in path_cells:
		if not unique_cells.is_empty() and unique_cells[unique_cells.size() - 1] == cell:
			continue
		if bool(land_manager.call("is_cell_in_highway_asphalt_reserve", cell)):
			return {"valid": false, "error": "This tile is reserved for the permanent highway asphalt corridor.", "cells": unique_cells, "cost": unique_cells.size() * ROAD_COST_PER_CELL}
		if not bool(build_manager.call("is_inside_world", cell)) or not bool(land_manager.call("is_cell_unlocked", cell)):
			return {"valid": false, "error": "This road route crosses land that is outside the unlocked build area.", "cells": unique_cells, "cost": unique_cells.size() * ROAD_COST_PER_CELL}
		if not has_road(cell):
			if not bool(land_manager.call("is_cell_road_buildable", cell)):
				return {"valid": false, "error": "This tile is reserved for the permanent highway corridor.", "cells": unique_cells, "cost": unique_cells.size() * ROAD_COST_PER_CELL}
			if not bool(build_manager.call("is_cell_free", cell, Vector2i.ONE, true)):
				return {"valid": false, "error": "This tile is occupied by a building.", "cells": unique_cells, "cost": unique_cells.size() * ROAD_COST_PER_CELL}
		unique_cells.append(cell)
		points.append(_cell_world_position(cell))
		widths.append(CITY_ROAD_WIDTHS[0])
	if unique_cells.size() < 2:
		return {"valid": false, "error": "The route does not contain a new road segment.", "cells": unique_cells, "cost": 0}
	var path_id := "__validation_candidate__"
	var serial := 0
	while not graph.get_path(path_id).is_empty():
		serial += 1
		path_id = "__validation_candidate_%d__" % serial
	var validation := validate_build_path(path_id, points, widths)
	var new_cell_count := 0
	for cell in unique_cells:
		if not has_road(cell):
			new_cell_count += 1
	var cost := new_cell_count * ROAD_COST_PER_CELL
	if not bool(validation.get("valid", false)):
		return {"valid": false, "error": str(validation.get("error", "The route does not connect to the highway network.")), "cells": unique_cells, "cost": cost}
	if not bool(economy_manager.call("can_afford", cost)):
		return {"valid": false, "error": "Not enough Simoleons. This route costs %d." % cost, "cells": unique_cells, "cost": cost}
	return {"valid": true, "error": "", "cells": unique_cells, "cost": cost}

func place_road_path(path_cells: Array[Vector2i]) -> bool:
	var validation := validate_road_path(path_cells)
	if not bool(validation.get("valid", false)):
		return false
	var cells: Array = validation["cells"]
	var new_cells: Array[Vector2i] = []
	var points := PackedVector3Array()
	var widths := PackedFloat32Array()
	for cell_variant in cells:
		var cell: Vector2i = cell_variant
		points.append(_cell_world_position(cell))
		widths.append(CITY_ROAD_WIDTHS[0])
		if not has_road(cell):
			new_cells.append(cell)
	if new_cells.is_empty():
		return true
	var cost := int(validation["cost"])
	var economy_manager := _get_autoload_node("EconomyManager")
	if economy_manager == null or not bool(economy_manager.call("spend_simoleons", cost)):
		return false
	var path_id := "city_road_%06d" % _next_city_path_serial
	while not graph.get_path(path_id).is_empty():
		_next_city_path_serial += 1
		path_id = "city_road_%06d" % _next_city_path_serial
	_next_city_path_serial += 1
	if not place_build_path(path_id, points, widths):
		economy_manager.call("add_simoleons", cost)
		return false
	for cell in new_cells:
		road_placed.emit(cell)
	return true

func get_road_cell_equivalent_count() -> int:
	var total_length := 0.0
	for path_id in graph.get_path_ids():
		if _is_protected_path_id(path_id):
			continue
		var path := graph.get_path(path_id)
		var points: PackedVector3Array = path.get("points", PackedVector3Array())
		for index in range(points.size() - 1):
			total_length += points[index].distance_to(points[index + 1])
	return roundi(total_length / 2.0)

func get_road_level(cell: Vector2i) -> int:
	var path_id := _path_id_at_cell(cell)
	if path_id.is_empty():
		return 1
	var path := graph.get_path(path_id)
	var widths: PackedFloat32Array = path.get("widths", PackedFloat32Array())
	if widths.is_empty():
		return 1
	var width := widths[0]
	for value in widths:
		width = maxf(width, value)
	for index in range(CITY_ROAD_WIDTHS.size()):
		if width <= float(CITY_ROAD_WIDTHS[index]) + 0.01:
			return index + 1
	return 4

func get_road_level_name(level: int) -> String:
	match clampi(level, 1, 4):
		1: return "2-lane road"
		2: return "4-lane road"
		3: return "6-lane road"
		_: return "Avenue"

func get_road_upgrade_cost(cell: Vector2i) -> int:
	var level := get_road_level(cell)
	return int(ROAD_UPGRADE_COSTS_PER_LEVEL[level - 1]) if level < 4 else 0

func get_road_upgrade_error(cell: Vector2i) -> String:
	var path_id := _path_id_at_cell(cell)
	if path_id.is_empty():
		return "Tap an existing city road to upgrade it. Highway and ramp surfaces are permanent."
	if not is_path_gateway_connected(path_id):
		return "Road must connect to the highway Gateway before upgrading."
	var level := get_road_level(cell)
	if level >= 4:
		return "This road is already an Avenue."
	var required_level := int(ROAD_UPGRADE_REQUIRED_LEVELS[level - 1])
	var game_manager := _get_autoload_node("GameManager")
	var economy_manager := _get_autoload_node("EconomyManager")
	if game_manager == null or economy_manager == null:
		return "City services are not ready for road upgrades."
	if int(game_manager.get("level")) < required_level:
		return "Unlocks at City Level %d." % required_level
	var cost := get_road_upgrade_cost(cell)
	if not bool(economy_manager.call("can_afford", cost)):
		return "Not enough Simoleons. Upgrade costs %d." % cost
	return ""

func upgrade_road(cell: Vector2i) -> bool:
	var error := get_road_upgrade_error(cell)
	if not error.is_empty():
		return false
	var path_id := _path_id_at_cell(cell)
	var path := graph.get_path(path_id)
	var old_widths: PackedFloat32Array = path["widths"]
	var new_level := get_road_level(cell) + 1
	var new_widths := PackedFloat32Array()
	for _index in range(old_widths.size()):
		new_widths.append(float(CITY_ROAD_WIDTHS[new_level - 1]))
	var cost := get_road_upgrade_cost(cell)
	var economy_manager := _get_autoload_node("EconomyManager")
	if economy_manager == null or not bool(economy_manager.call("spend_simoleons", cost)):
		return false
	if not update_path_widths(path_id, new_widths):
		economy_manager.call("add_simoleons", cost)
		return false
	road_upgraded.emit(cell, new_level)
	return true

func get_road_placement_error(cell: Vector2i) -> String:
	var validation := validate_road_path([cell, cell + Vector2i.RIGHT])
	return "" if bool(validation.get("valid", false)) else str(validation.get("error", "Cannot build road here."))

func _polyline_length(points: PackedVector3Array) -> float:
	var total := 0.0
	for index in range(points.size() - 1):
		total += points[index].distance_to(points[index + 1])
	return total

func _point_at_polyline_distance(points: PackedVector3Array, widths: PackedFloat32Array, distance: float) -> Dictionary:
	var remaining := clampf(distance, 0.0, _polyline_length(points))
	for index in range(points.size() - 1):
		var segment_length := points[index].distance_to(points[index + 1])
		if remaining <= segment_length or index == points.size() - 2:
			var weight := clampf(remaining / maxf(segment_length, 0.0001), 0.0, 1.0)
			return {
				"point": points[index].lerp(points[index + 1], weight),
				"width": lerpf(widths[index], widths[index + 1], weight)
			}
		remaining -= segment_length
	return {"point": points[points.size() - 1], "width": widths[widths.size() - 1]}

func _slice_polyline(points: PackedVector3Array, widths: PackedFloat32Array, start_distance: float, end_distance: float) -> Dictionary:
	var total := _polyline_length(points)
	var start := clampf(start_distance, 0.0, total)
	var finish := clampf(end_distance, start, total)
	if finish - start < 0.05:
		return {"points": PackedVector3Array(), "widths": PackedFloat32Array()}
	var result_points := PackedVector3Array()
	var result_widths := PackedFloat32Array()
	var start_sample := _point_at_polyline_distance(points, widths, start)
	result_points.append(start_sample["point"])
	result_widths.append(float(start_sample["width"]))
	var traversed := 0.0
	for index in range(1, points.size() - 1):
		traversed += points[index - 1].distance_to(points[index])
		if traversed > start + 0.001 and traversed < finish - 0.001:
			result_points.append(points[index])
			result_widths.append(widths[index])
	var end_sample := _point_at_polyline_distance(points, widths, finish)
	if result_points[result_points.size() - 1].distance_to(end_sample["point"]) > 0.001:
		result_points.append(end_sample["point"])
		result_widths.append(float(end_sample["width"]))
	else:
		result_widths[result_widths.size() - 1] = float(end_sample["width"])
	return {"points": result_points, "widths": result_widths}

func _apply_road_cut(candidate: RoadGraphV3, path_id: String, world_position: Vector3) -> bool:
	if candidate == null or _is_protected_path_id(path_id):
		return false
	var path := candidate.get_path(path_id)
	if path.is_empty():
		return false
	var points: PackedVector3Array = path["points"]
	var widths: PackedFloat32Array = path["widths"]
	var nearest := get_nearest_road_sample(world_position)
	if nearest.is_empty() or str(nearest["path_id"]) != path_id:
		return false
	var segment_index := int(nearest["segment_index"])
	var segment_weight := float(nearest["segment_weight"])
	var distance_along := 0.0
	for index in range(segment_index):
		distance_along += points[index].distance_to(points[index + 1])
	distance_along += points[segment_index].distance_to(points[segment_index + 1]) * segment_weight
	var total := _polyline_length(points)
	var cut_start := maxf(0.0, distance_along - 1.0)
	var cut_end := minf(total, distance_along + 1.0)
	if not candidate.remove_path(path_id):
		return false
	var slices := [
		{"side": "left", "start": 0.0, "end": cut_start},
		{"side": "right", "start": cut_end, "end": total}
	]
	for slice_data in slices:
		var slice := _slice_polyline(points, widths, float(slice_data["start"]), float(slice_data["end"]))
		var slice_points: PackedVector3Array = slice["points"]
		var slice_widths: PackedFloat32Array = slice["widths"]
		if slice_points.size() < 2:
			continue
		var new_id := "%s_cut_%s_%06d" % [path_id, str(slice_data["side"]), _next_city_path_serial]
		while not candidate.get_path(new_id).is_empty():
			_next_city_path_serial += 1
			new_id = "%s_cut_%s_%06d" % [path_id, str(slice_data["side"]), _next_city_path_serial]
		_next_city_path_serial += 1
		if not candidate.add_path(new_id, slice_points, slice_widths):
			return false
	return candidate.validate().is_empty()

func remove_road(cell: Vector2i) -> bool:
	var path_id := _path_id_at_cell(cell)
	if path_id.is_empty() or _is_protected_path_id(path_id):
		return false
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if not _apply_road_cut(candidate, path_id, _cell_world_position(cell)):
		return false
	if not _commit_candidate(candidate):
		return false
	road_removed.emit(cell)
	return true

func get_disconnected_road_count_if_removed(cell: Vector2i) -> int:
	var path_id := _path_id_at_cell(cell)
	if path_id.is_empty() or _is_protected_path_id(path_id):
		return 0
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if not _apply_road_cut(candidate, path_id, _cell_world_position(cell)):
		return 0
	var disconnected_length := 0.0
	for other_id in candidate.get_path_ids():
		if _is_protected_path_id(other_id):
			continue
		if not candidate.are_paths_connected(other_id, GATEWAY_PATH_ID):
			var disconnected_path := candidate.get_path(other_id)
			var disconnected_points: PackedVector3Array = disconnected_path.get("points", PackedVector3Array())
			disconnected_length += _polyline_length(disconnected_points)
	return roundi(disconnected_length / 2.0)

func get_disconnected_building_count_if_removed(cell: Vector2i) -> int:
	var path_id := _path_id_at_cell(cell)
	if path_id.is_empty() or _is_protected_path_id(path_id):
		return 0
	var candidate := RoadGraphV3.from_dict(graph.to_dict())
	if not _apply_road_cut(candidate, path_id, _cell_world_position(cell)):
		return 0
	var candidate_system := RoadSystemV3.new()
	candidate_system.set_render_scene_nodes_enabled(false)
	candidate_system.graph = candidate
	var build_manager := _get_autoload_node("BuildManager")
	if build_manager == null:
		candidate_system.free()
		return 0
	var count := 0
	var buildings: Dictionary = build_manager.get("buildings")
	var building_types: Dictionary = build_manager.get("building_types")
	for building in buildings.values():
		if not is_instance_valid(building):
			continue
		var definition: Dictionary = building_types.get(building.building_type, {})
		var size: Vector2i = definition.get("size", Vector2i.ONE)
		var has_access := false
		for x in range(size.x):
			for frontage in [building.grid_pos + Vector2i(x, -1), building.grid_pos + Vector2i(x, size.y)]:
				if candidate_system.has_gateway_road_access(_cell_world_position(frontage), ROAD_ACCESS_CLEARANCE):
					has_access = true
		for y in range(size.y):
			for frontage in [building.grid_pos + Vector2i(-1, y), building.grid_pos + Vector2i(size.x, y)]:
				if candidate_system.has_gateway_road_access(_cell_world_position(frontage), ROAD_ACCESS_CLEARANCE):
					has_access = true
		if not has_access:
			count += 1
	candidate_system.free()
	return count

func remove_build_path(path_id: String) -> bool:
	if _is_protected_path_id(path_id):
		return false
	return remove_path(path_id)

func _build_canonical_protected_graph() -> RoadGraphV3:
	var candidate := RoadGraphV3.new()
	if not candidate.add_path(
		HIGHWAY_EASTBOUND_PATH_ID,
		PackedVector3Array([
			Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH),
			Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH)
		]),
		PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, HIGHWAY_CARRIAGEWAY_WIDTH])
	):
		return null
	if not candidate.add_path(
		HIGHWAY_WESTBOUND_PATH_ID,
		PackedVector3Array([
			Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH),
			Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH)
		]),
		PackedFloat32Array([HIGHWAY_CARRIAGEWAY_WIDTH, HIGHWAY_CARRIAGEWAY_WIDTH])
	):
		return null
	if not candidate.add_path(GATEWAY_PATH_ID, _get_gateway_points(), _get_gateway_widths()):
		return null
	if not candidate.add_path(
		STARTER_ACCESS_PATH_ID,
		PackedVector3Array([
			Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0),
			Vector3(3.0, GATEWAY_SURFACE_Y, 1.0)
		]),
		PackedFloat32Array([8.0, 1.16])
	):
		return null
	if not _append_directional_ramps(candidate):
		return null
	if not candidate.validate().is_empty():
		return null
	return candidate

func _get_directional_ramp_definitions() -> Array[Dictionary]:
	var city_y := GATEWAY_SURFACE_Y
	var highway_y := HIGHWAY_SURFACE_Y
	return [
		{
			"id": EASTBOUND_ENTRY_RAMP_ID,
			"points": _build_ramp_curve(Vector3(-37.0, city_y, 0.0), Vector3(HIGHWAY_EASTBOUND_X, highway_y, -100.0), Vector3(-38.0, city_y, -10.0), Vector3(-47.0, highway_y, -66.0)),
			"widths": _make_ramp_widths(17)
		},
		{
			"id": EASTBOUND_EXIT_RAMP_ID,
			"points": _build_ramp_curve(Vector3(HIGHWAY_EASTBOUND_X, highway_y, 100.0), Vector3(-30.5, city_y, 0.0), Vector3(-47.0, highway_y, 66.0), Vector3(-34.0, city_y, 10.0)),
			"widths": _make_ramp_widths(17)
		},
		{
			"id": WESTBOUND_ENTRY_RAMP_ID,
			# The westbound entry sweeps outside the motorway before crossing
			# the eastbound carriageway on a long, shallow flyover.
			"points": _build_ramp_curve(Vector3(-24.0, city_y, 0.0), Vector3(HIGHWAY_WESTBOUND_X, highway_y, 350.0), Vector3(-24.0, city_y, 160.0), Vector3(-180.0, highway_y, 300.0), 5.8, 0.30),
			"widths": _make_ramp_widths(17)
		},
		{
			"id": WESTBOUND_EXIT_RAMP_ID,
			# The westbound exit diverges through its own outer-shoulder
			# opening, loops outside the motorway and rises over eastbound traffic.
			"points": _build_ramp_curve(Vector3(HIGHWAY_WESTBOUND_X, highway_y, -350.0), Vector3(-17.5, city_y, 0.0), Vector3(-180.0, highway_y, -280.0), Vector3(-40.0, highway_y, -120.0), 5.8, 0.72),
			"widths": _make_ramp_widths(17)
		}
	]


func _build_ramp_curve(start: Vector3, finish: Vector3, control_a: Vector3, control_b: Vector3, overpass_height: float = 0.0, overpass_peak_t: float = 0.5) -> PackedVector3Array:
	var points := PackedVector3Array()
	const SAMPLE_COUNT := 17
	for sample_index in range(SAMPLE_COUNT):
		var t := float(sample_index) / float(SAMPLE_COUNT - 1)
		var inverse_t := 1.0 - t
		var x := inverse_t * inverse_t * inverse_t * start.x + 3.0 * inverse_t * inverse_t * t * control_a.x + 3.0 * inverse_t * t * t * control_b.x + t * t * t * finish.x
		var z := inverse_t * inverse_t * inverse_t * start.z + 3.0 * inverse_t * inverse_t * t * control_a.z + 3.0 * inverse_t * t * t * control_b.z + t * t * t * finish.z
		var base_y := lerpf(start.y, finish.y, t)
		# Cubic smoothstep gives zero vertical grade at the ramp endpoints
		# and at the crest, avoiding the sharp pitch of a sine half-wave.
		var peak_t := clampf(overpass_peak_t, 0.05, 0.95)
		var profile_t := t / peak_t if t <= peak_t else (1.0 - t) / (1.0 - peak_t)
		profile_t = clampf(profile_t, 0.0, 1.0)
		var deck_profile := profile_t * profile_t * (3.0 - 2.0 * profile_t)
		var y := base_y + deck_profile * maxf(0.0, overpass_height)
		points.append(Vector3(x, y, z))
	return points


func _make_ramp_widths(sample_count: int) -> PackedFloat32Array:
	var widths := PackedFloat32Array()
	widths.resize(sample_count)
	widths.fill(HIGHWAY_RAMP_WIDTH)
	return widths

func _append_directional_ramps(candidate: RoadGraphV3) -> bool:
	if candidate == null:
		return false
	for definition in _get_directional_ramp_definitions():
		if not candidate.add_path(str(definition["id"]), definition["points"], definition["widths"]):
			push_error("[RoadSystemV3] Failed to stage directional ramp: " + str(definition["id"]))
			return false
	return true

func clear_city_paths() -> bool:
	# Rebuild the protected motorway and single city-gateway topology from
	# canonical source geometry. Merely deleting city paths leaves stale #cross/#split fragments
	# behind when a city road had intersected the permanent city connector.
	var candidate := _build_canonical_protected_graph()
	return _commit_candidate(candidate) if candidate != null else false

func _is_protected_path_id(path_id: String) -> bool:
	# RoadGraphV3 can split a protected path into both #split-* and #cross-*
	# fragments when a ramp joins an interior point. Treat every descendant
	# as protected; otherwise a motorway fragment becomes building frontage.
	return (
		path_id == GATEWAY_PATH_ID
		or path_id.begins_with(GATEWAY_PATH_ID + "#")
		or path_id == HIGHWAY_EASTBOUND_PATH_ID
		or path_id.begins_with(HIGHWAY_EASTBOUND_PATH_ID + "#")
		or path_id == HIGHWAY_WESTBOUND_PATH_ID
		or path_id.begins_with(HIGHWAY_WESTBOUND_PATH_ID + "#")
		or path_id == STARTER_ACCESS_PATH_ID
		or path_id.begins_with(STARTER_ACCESS_PATH_ID + "#")
		or path_id == HIGHWAY_CONNECTOR_STUB_PATH_ID
		or path_id.begins_with(HIGHWAY_CONNECTOR_STUB_PATH_ID + "#")
		or path_id.begins_with(RAMP_START_STUB_PREFIX)
		or path_id.begins_with(RAMP_END_STUB_PREFIX)
		or path_id.begins_with(HIGHWAY_RAMP_PREFIX)
	)

func get_directional_traffic_routes() -> Dictionary:
	var city_access := Vector3(3.0, GATEWAY_SURFACE_Y, 1.0)
	var gateway_city_end := Vector3(GATEWAY_CONNECTOR_END_X, GATEWAY_SURFACE_Y, 0.0)
	var east_main := PackedVector3Array([
		Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH),
		Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH)
	])
	var west_main := PackedVector3Array([
		Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH),
		Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH)
	])
	var east_entry := _get_route_path(EASTBOUND_ENTRY_RAMP_ID)
	var east_exit := _get_route_path(EASTBOUND_EXIT_RAMP_ID)
	var west_entry := _get_route_path(WESTBOUND_ENTRY_RAMP_ID)
	var west_exit := _get_route_path(WESTBOUND_EXIT_RAMP_ID)
	if east_entry.size() < 2 or east_exit.size() < 2 or west_entry.size() < 2 or west_exit.size() < 2:
		return {}
	var routes := {
		"eastbound_through": {"points": east_main, "direction": 1, "kind": "through", "source": "motorway", "lane_count": 3},
		"westbound_through": {"points": west_main, "direction": -1, "kind": "through", "source": "motorway", "lane_count": 3}
	}
	var east_entry_route := PackedVector3Array([city_access, gateway_city_end, east_entry[0]])
	for i in range(1, east_entry.size()):
		east_entry_route.append(east_entry[i])
	east_entry_route.append(Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH))
	routes["eastbound_city_entry"] = {"points": east_entry_route, "direction": 1, "kind": "entry", "source": "city", "lane_count": 1}
	var east_exit_route := PackedVector3Array([
		Vector3(HIGHWAY_EASTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH),
		east_exit[0]
	])
	for i in range(1, east_exit.size()):
		east_exit_route.append(east_exit[i])
	east_exit_route.append(gateway_city_end)
	east_exit_route.append(city_access)
	routes["eastbound_city_exit"] = {"points": east_exit_route, "direction": 1, "kind": "exit", "source": "motorway", "lane_count": 1}
	var west_entry_route := PackedVector3Array([city_access, gateway_city_end, west_entry[0]])
	for i in range(1, west_entry.size()):
		west_entry_route.append(west_entry[i])
	west_entry_route.append(Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, HIGHWAY_HALF_LENGTH))
	routes["westbound_city_entry"] = {"points": west_entry_route, "direction": -1, "kind": "entry", "source": "city", "lane_count": 1}
	var west_exit_route := PackedVector3Array([
		Vector3(HIGHWAY_WESTBOUND_X, HIGHWAY_SURFACE_Y, -HIGHWAY_HALF_LENGTH),
		west_exit[0]
	])
	for i in range(1, west_exit.size()):
		west_exit_route.append(west_exit[i])
	west_exit_route.append(gateway_city_end)
	west_exit_route.append(city_access)
	routes["westbound_city_exit"] = {"points": west_exit_route, "direction": -1, "kind": "exit", "source": "motorway", "lane_count": 1}
	# Keep every route transition physically continuous. A route must enter
	# and leave its ramp at the matching end of the corresponding carriageway.
	for route_id in routes:
		var route: Dictionary = routes[route_id]
		var route_points: PackedVector3Array = route["points"]
		for point_index in range(1, route_points.size()):
			if route_points[point_index - 1].distance_to(route_points[point_index]) > 80.0:
				push_error("[RoadSystemV3] Directional traffic route contains a disconnected transition: " + str(route_id))
				return {}
	return routes

func _get_route_path(path_id: String) -> PackedVector3Array:
	var path := graph.get_path(path_id)
	return path.get("points", PackedVector3Array())

func is_path_gateway_connected(path_id: String) -> bool:
	return graph.are_paths_connected(path_id, GATEWAY_PATH_ID)

func has_gateway_road_access(world_position: Vector3, extra_clearance: float = 0.0) -> bool:
	if not is_finite(world_position.x) or not is_finite(world_position.y) or not is_finite(world_position.z):
		return false
	if not is_finite(extra_clearance) or extra_clearance < 0.0:
		return false
	var best_distance := INF
	var best_width := 0.0
	for path_id in graph.get_path_ids():
		# The motorway and its ramps are connected to the gateway for vehicle
		# routing, but they are not local street frontage for building access.
		if _is_protected_path_id(str(path_id)) and not str(path_id).begins_with(GATEWAY_PATH_ID) and not str(path_id).begins_with(STARTER_ACCESS_PATH_ID):
			continue
		if not graph.are_paths_connected(str(path_id), GATEWAY_PATH_ID):
			continue
		var path: Dictionary = graph.get_path(str(path_id))
		var points: PackedVector3Array = path.get("points", PackedVector3Array())
		var widths: PackedFloat32Array = path.get("widths", PackedFloat32Array())
		for point_index in range(points.size() - 1):
			var start: Vector3 = points[point_index]
			var finish: Vector3 = points[point_index + 1]
			var segment := Vector2(finish.x - start.x, finish.z - start.z)
			var segment_length_squared := segment.length_squared()
			if segment_length_squared <= 0.00000001:
				continue
			var offset := Vector2(world_position.x - start.x, world_position.z - start.z)
			var weight := clampf(offset.dot(segment) / segment_length_squared, 0.0, 1.0)
			var closest := start.lerp(finish, weight)
			var distance := Vector2(world_position.x - closest.x, world_position.z - closest.z).length()
			if distance < best_distance:
				best_distance = distance
				best_width = lerpf(widths[point_index], widths[point_index + 1], weight)
	if best_distance == INF:
		return false
	return best_distance <= best_width * 0.5 + extra_clearance
