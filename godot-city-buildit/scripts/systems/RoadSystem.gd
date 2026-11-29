extends Node3D

const RoadSurfaceMaterialScript = preload("res://scripts/systems/RoadSurfaceMaterial.gd")
const RoadNetworkManagerScript = preload("res://scripts/roads/systems/RoadNetworkManager.gd")
const RoadNetworkDataScript = preload("res://scripts/roads/data/RoadNetworkData.gd")
const RoadPathDataScript = preload("res://scripts/roads/data/RoadPathData.gd")
const RoadJunctionDataScript = preload("res://scripts/roads/data/RoadJunctionData.gd")

signal road_placed(grid_pos: Vector2i)
signal road_removed(grid_pos: Vector2i)
signal road_upgraded(grid_pos: Vector2i, new_level: int)
signal road_mode_changed(active: bool)

const GRID_SIZE: float = 2.0
const GRID_HALF: float = GRID_SIZE * 0.5
const ROAD_COST: int = 50
# Each tier widens the carriageway while keeping curb + sidewalk inside
# the two-metre road cell. Lane-divider offsets are boundaries, not lane centres.
const ROAD_HALF_WIDTH_BY_LEVEL: Array[float] = [0.58, 0.66, 0.74, 0.82]
const SIDEWALK_WIDTH_BY_LEVEL: Array[float] = [0.34, 0.26, 0.18, 0.10]
const CURB_WIDTH: float = 0.08
const ROAD_UPGRADE_COSTS_PER_TILE: Array[int] = [300, 1200, 1500]
const ROAD_UPGRADE_REQUIRED_LEVELS: Array[int] = [9, 15, 20]
const ROAD_SURFACE_Y: float = 0.04
const ROAD_SURFACE_HEIGHT: float = 0.08
const ROAD_TEXTURE_WORLD_SCALE: float = 8.0
const ROAD_RENDER_CHUNK_SIZE: int = 8
const CROSSWALK_STRIPE_COUNT: int = 5
const CROSSWALK_DEPTH: float = 0.36
const CROSSWALK_STRIPE_DEPTH: float = 0.055
const ROAD_EDGE_LINE_WIDTH: float = 0.025
const SIDEWALK_JOINT_WIDTH: float = 0.018
const GATEWAY_ROAD_CELL := Vector2i(-23, -1)

const DIR_UP := Vector2i(0, -1)
const DIR_DOWN := Vector2i(0, 1)
const DIR_LEFT := Vector2i(-1, 0)
const DIR_RIGHT := Vector2i(1, 0)
const CARDINAL_DIRECTIONS: Array[Vector2i] = [DIR_UP, DIR_RIGHT, DIR_DOWN, DIR_LEFT]

const TILE_END: String = "end"
const TILE_STRAIGHT: String = "straight"
const TILE_CORNER: String = "corner"
const TILE_T: String = "t_junction"
const TILE_CROSS: String = "cross"

var roads: Dictionary = {}
var _road_network_v2: Node
var road_levels: Dictionary = {}
var road_refresh_counts: Dictionary = {}
# Logical per-tile meshes are retained for cheap topology rebuilds, while only
# one combined renderer node per spatial chunk is submitted to the scene.
var _road_render_chunks: Dictionary = {}
var is_road_mode: bool = false
var is_road_upgrade_mode: bool = false
var _service_recalc_queued: bool = false
var _road_connectivity_dirty := true
var _gateway_connected_roads: Dictionary = {}
var _building_frontage_roads: Dictionary = {}

static var _shared_asphalt_material: StandardMaterial3D
static var _shared_sidewalk_material: StandardMaterial3D
static var _shared_curb_material: StandardMaterial3D
static var _shared_yellow_material: StandardMaterial3D
static var _shared_white_material: StandardMaterial3D
static var _shared_sidewalk_joint_material: StandardMaterial3D

func _ready() -> void:
	# Road System V2 owns the live connectivity graph. The legacy cell dictionary
	# remains a compatibility/spatial index for tile occupancy, rendering and v5 saves.
	_road_network_v2 = RoadNetworkManagerScript.new()
	_road_network_v2.name = "RoadNetworkV2"
	add_child(_road_network_v2)
	# Building frontage is renderer-only; keep headless gameplay tests free
	# from procedural mesh refreshes and their rendering-server dependencies.
	if DisplayServer.get_name() != "headless":
		if not BuildManager.building_placed.is_connected(_on_building_placed):
			BuildManager.building_placed.connect(_on_building_placed)
		if not BuildManager.building_removed.is_connected(_on_building_removed):
			BuildManager.building_removed.connect(_on_building_removed)
	print("[RoadSystem] Ready")

func set_road_mode(active: bool) -> void:
	is_road_mode = active
	is_road_upgrade_mode = false
	road_mode_changed.emit(is_road_mode or is_road_upgrade_mode)
	if active:
		BuildManager.cancel_placement()

func set_road_upgrade_mode(active: bool) -> void:
	is_road_upgrade_mode = active
	if active:
		is_road_mode = false
	road_mode_changed.emit(is_road_mode or is_road_upgrade_mode)
	if active:
		BuildManager.cancel_placement()

func get_road_level(grid_pos: Vector2i) -> int:
	return clampi(int(road_levels.get(grid_pos, 1)), 1, 4)

func get_road_level_name(level: int) -> String:
	match clampi(level, 1, 4):
		1: return "2-lane road"
		2: return "4-lane road"
		3: return "6-lane road"
		_: return "Avenue"

func get_road_upgrade_cost(grid_pos: Vector2i) -> int:
	if not roads.has(grid_pos):
		return 0
	var level := get_road_level(grid_pos)
	return ROAD_UPGRADE_COSTS_PER_TILE[level - 1] if level <= ROAD_UPGRADE_COSTS_PER_TILE.size() else 0

func get_road_upgrade_error(grid_pos: Vector2i) -> String:
	if not roads.has(grid_pos):
		return "Tap an existing road tile to upgrade it."
	if grid_pos == GATEWAY_ROAD_CELL:
		return "The permanent highway Gateway cannot be upgraded."
	if not is_road_connected_to_gateway(grid_pos):
		return "Road must be connected to the highway Gateway before upgrading."
	var level := get_road_level(grid_pos)
	if level >= 4:
		return "This road is already an Avenue."
	var required_level := ROAD_UPGRADE_REQUIRED_LEVELS[level - 1]
	if GameManager.level < required_level:
		return "Unlocks at City Level %d." % required_level
	var cost := get_road_upgrade_cost(grid_pos)
	if not EconomyManager.can_afford(cost):
		return "Not enough Simoleons. Upgrade costs %d per tile." % cost
	return ""

func upgrade_road(grid_pos: Vector2i) -> bool:
	if get_road_upgrade_error(grid_pos) != "":
		return false
	var cost := get_road_upgrade_cost(grid_pos)
	if not EconomyManager.spend_simoleons(cost):
		return false
	var new_level := get_road_level(grid_pos) + 1
	road_levels[grid_pos] = new_level
	invalidate_road_connectivity_cache()
	_refresh_road_neighborhood(grid_pos)
	road_upgraded.emit(grid_pos, new_level)
	_queue_service_recalculation()
	return true

func restore_road_level(grid_pos: Vector2i, level: int) -> void:
	if not roads.has(grid_pos):
		return
	var restored_level := 1 if grid_pos == GATEWAY_ROAD_CELL else clampi(level, 1, 4)
	if restored_level <= 1:
		road_levels.erase(grid_pos)
	else:
		road_levels[grid_pos] = restored_level
	invalidate_road_connectivity_cache()
	_refresh_road_neighborhood(grid_pos)

func seed_starter_access() -> void:
	road_levels.clear()
	# Seed the complete two-row starter connector first, then build each tile
	# against the finished neighbor graph so no tile keeps a stale end-cap mesh.
	for x in range(-23, 2):
		for z in [-1, 0]:
			roads[Vector2i(x, z)] = null
	for cell in roads.keys():
		_refresh_road_mesh(cell)
	_refresh_all_road_render_chunks()
	invalidate_road_connectivity_cache()
	_queue_service_recalculation()

func invalidate_road_connectivity_cache() -> void:
	_road_connectivity_dirty = true


func flush_road_network_v2_sync() -> void:
	if not _road_connectivity_dirty or not is_instance_valid(_road_network_v2):
		return
	var network := RoadNetworkDataScript.new()
	var edge_ids_by_cell: Dictionary = {}
	var neighbours_by_cell: Dictionary = {}
	for cell_variant in roads.keys():
		var cell: Vector2i = cell_variant
		for direction in [DIR_RIGHT, DIR_DOWN]:
			var neighbour: Vector2i = cell + direction
			if not roads.has(neighbour):
				continue
			var path := RoadPathDataScript.new()
			path.stable_id = "city_edge_%d_%d_%d_%d" % [cell.x, cell.y, neighbour.x, neighbour.y]
			path.profile_id = "city_road"
			var start_center: Vector3 = BuildManager.grid_to_world(cell) + Vector3(0.0, ROAD_SURFACE_Y + ROAD_SURFACE_HEIGHT, 0.0)
			var end_center: Vector3 = BuildManager.grid_to_world(neighbour) + Vector3(0.0, ROAD_SURFACE_Y + ROAD_SURFACE_HEIGHT, 0.0)
			path.centerline = PackedVector3Array([start_center, end_center])
			path.widths = PackedFloat32Array([_get_v2_road_width(cell), _get_v2_road_width(neighbour)])
			var source_cells: Array[Vector2i] = [cell, neighbour]
			path.source_legacy_cells = source_cells
			network.paths.append(path)
			if not edge_ids_by_cell.has(cell):
				edge_ids_by_cell[cell] = []
				neighbours_by_cell[cell] = []
			if not edge_ids_by_cell.has(neighbour):
				edge_ids_by_cell[neighbour] = []
				neighbours_by_cell[neighbour] = []
			edge_ids_by_cell[cell].append(path.stable_id)
			edge_ids_by_cell[neighbour].append(path.stable_id)
			neighbours_by_cell[cell].append(direction)
			neighbours_by_cell[neighbour].append(-direction)
	for cell_variant in roads.keys():
		var cell: Vector2i = cell_variant
		var cell_neighbours: Array = neighbours_by_cell.get(cell, [])
		if cell_neighbours.size() < 2:
			continue
		var is_corner: bool = false
		if cell_neighbours.size() == 2:
			var first_direction: Vector2i = cell_neighbours[0]
			var second_direction: Vector2i = cell_neighbours[1]
			is_corner = first_direction + second_direction != Vector2i.ZERO
		if cell_neighbours.size() < 3 and not is_corner:
			continue
		var junction := RoadJunctionDataScript.new()
		junction.stable_id = "city_junction_%d_%d" % [cell.x, cell.y]
		junction.center = BuildManager.grid_to_world(cell) + Vector3(0.0, ROAD_SURFACE_Y + ROAD_SURFACE_HEIGHT, 0.0)
		junction.junction_kind = "t_junction" if cell_neighbours.size() == 3 else ("four_way" if cell_neighbours.size() >= 4 else "corner")
		var connected_path_ids: Array[String] = []
		for path_id in edge_ids_by_cell.get(cell, []):
			connected_path_ids.append(str(path_id))
		junction.connected_path_ids = connected_path_ids
		network.junctions.append(junction)
	if not _road_network_v2.replace_network(network):
		push_error("[RoadSystem] Road System V2 rejected the rebuilt city graph.")
		return
	_road_connectivity_dirty = false
	_gateway_connected_roads.clear()


func _get_v2_road_width(cell: Vector2i) -> float:
	var level := get_road_level(cell)
	return ROAD_HALF_WIDTH_BY_LEVEL[level - 1] * 2.0


func get_gateway_connected_roads() -> Dictionary:
	if _road_connectivity_dirty:
		flush_road_network_v2_sync()
	if not is_instance_valid(_road_network_v2) or _road_connectivity_dirty:
		return {}
	if _gateway_connected_roads.is_empty() and roads.has(GATEWAY_ROAD_CELL):
		_gateway_connected_roads = _road_network_v2.get_connected_legacy_cells(GATEWAY_ROAD_CELL)
	return _gateway_connected_roads


func get_legacy_gateway_connected_roads() -> Dictionary:
	var connected: Dictionary = {}
	if not roads.has(GATEWAY_ROAD_CELL):
		return connected
	var pending: Array[Vector2i] = [GATEWAY_ROAD_CELL]
	var cursor := 0
	while cursor < pending.size():
		var current := pending[cursor]
		cursor += 1
		if connected.has(current) or not roads.has(current):
			continue
		connected[current] = true
		for direction in CARDINAL_DIRECTIONS:
			var neighbour: Vector2i = current + direction
			if roads.has(neighbour) and not connected.has(neighbour):
				pending.append(neighbour)
	return connected


func is_legacy_road_connected_to_gateway(grid_pos: Vector2i) -> bool:
	return get_legacy_gateway_connected_roads().has(grid_pos)


func is_road_connected_to_gateway(grid_pos: Vector2i) -> bool:
	return get_gateway_connected_roads().has(grid_pos)

func clear_roads() -> void:
	is_road_mode = false
	is_road_upgrade_mode = false
	for road_mesh in roads.values():
		if is_instance_valid(road_mesh):
			road_mesh.queue_free()
	for chunk in _road_render_chunks.values():
		if is_instance_valid(chunk):
			chunk.queue_free()
	_road_render_chunks.clear()
	roads.clear()
	road_levels.clear()
	road_refresh_counts.clear()
	invalidate_road_connectivity_cache()

func has_road(grid_pos: Vector2i) -> bool:
	return roads.has(grid_pos)

func get_road_connections(grid_pos: Vector2i) -> Array[Vector2i]:
	if not _road_connectivity_dirty and is_instance_valid(_road_network_v2):
		return _road_network_v2.get_legacy_cell_connections(grid_pos)
	var connections: Array[Vector2i] = []
	for direction in CARDINAL_DIRECTIONS:
		if roads.has(grid_pos + direction):
			connections.append(direction)
	return connections

func get_road_tile_kind(grid_pos: Vector2i) -> String:
	var connections := get_road_connections(grid_pos)
	match connections.size():
		0, 1:
			return TILE_END
		2:
			if connections[0] + connections[1] == Vector2i.ZERO:
				return TILE_STRAIGHT
			return TILE_CORNER
		3:
			return TILE_T
		_:
			return TILE_CROSS

func _get_tile_arms(grid_pos: Vector2i) -> Array[Vector2i]:
	var connections := get_road_connections(grid_pos)
	if connections.is_empty():
		return [DIR_UP, DIR_DOWN]
	if connections.size() == 1:
		var direction: Vector2i = connections[0]
		return [direction, -direction]
	return connections

func _has_adjacent_road(grid_pos: Vector2i) -> bool:
	if roads.is_empty():
		return true
	var connected_roads := get_gateway_connected_roads()
	for direction in CARDINAL_DIRECTIONS:
		if connected_roads.has(grid_pos + direction):
			return true
	return false

func get_road_placement_error(grid_pos: Vector2i) -> String:
	if roads.has(grid_pos):
		return "A road already exists on this tile."
	if not BuildManager.is_inside_world(grid_pos):
		return "This tile is outside the buildable city area."
	if not LandExpansionManager.is_cell_unlocked(grid_pos):
		return "This plot is locked. Expand city land before building roads."
	if not LandExpansionManager.is_cell_road_buildable(grid_pos):
		return "This tile is reserved for the permanent highway asphalt corridor."
	if not _has_adjacent_road(grid_pos):
		return "Road must connect to the active highway network."
	if not BuildManager.is_cell_free(grid_pos, Vector2i.ONE, true):
		return "This tile is occupied by a building."
	if not EconomyManager.can_afford(ROAD_COST):
		return "Not enough Simoleons. Each road tile costs 50."
	return ""

func validate_road_path(path_cells: Array[Vector2i]) -> Dictionary:
	var connected: Dictionary = get_gateway_connected_roads().duplicate()
	var planned: Dictionary = {}
	var new_cells: Array[Vector2i] = []
	for cell in path_cells:
		if planned.has(cell):
			continue
		planned[cell] = true
		if roads.has(cell):
			if connected.has(cell):
				continue
			var joins_existing := false
			for direction in CARDINAL_DIRECTIONS:
				if connected.has(cell + direction):
					joins_existing = true
					break
			if not joins_existing:
				return {"valid": false, "error": "The route crosses a road section that is not connected to the highway Gateway.", "cells": new_cells, "cost": new_cells.size() * ROAD_COST}
			connected[cell] = true
			continue
		if not BuildManager.is_inside_world(cell):
			return {"valid": false, "error": "This tile is outside the buildable city area.", "cells": new_cells, "cost": new_cells.size() * ROAD_COST}
		if not LandExpansionManager.is_cell_unlocked(cell):
			return {"valid": false, "error": "This plot is locked. Expand city land before building roads.", "cells": new_cells, "cost": new_cells.size() * ROAD_COST}
		if not LandExpansionManager.is_cell_road_buildable(cell):
			return {"valid": false, "error": "This tile is reserved for the permanent highway asphalt corridor.", "cells": new_cells, "cost": new_cells.size() * ROAD_COST}
		if not BuildManager.is_cell_free(cell, Vector2i.ONE, true):
			return {"valid": false, "error": "This tile is occupied by a building.", "cells": new_cells, "cost": new_cells.size() * ROAD_COST}
		var joins_network := false
		for direction in CARDINAL_DIRECTIONS:
			if connected.has(cell + direction):
				joins_network = true
				break
		if not joins_network:
			return {"valid": false, "error": "Road must connect to the active highway network.", "cells": new_cells, "cost": new_cells.size() * ROAD_COST}
		connected[cell] = true
		new_cells.append(cell)
	var total_cost := new_cells.size() * ROAD_COST
	if not EconomyManager.can_afford(total_cost):
		return {"valid": false, "error": "Not enough Simoleons. This route costs %d." % total_cost, "cells": new_cells, "cost": total_cost}
	return {"valid": true, "error": "", "cells": new_cells, "cost": total_cost}


func place_road_path(path_cells: Array[Vector2i]) -> bool:
	var validation := validate_road_path(path_cells)
	if not bool(validation.get("valid", false)):
		return false
	var new_cells: Array = validation.get("cells", [])
	var total_cost := int(validation.get("cost", 0))
	if new_cells.is_empty():
		return true
	if not EconomyManager.spend_simoleons(total_cost):
		return false
	# Validation and payment complete before any tile is committed. Build the
	# full logical graph first, then refresh meshes so every tile sees final
	# junction topology rather than transient intermediate states.
	for cell_variant in new_cells:
		var cell: Vector2i = cell_variant
		roads[cell] = null
	invalidate_road_connectivity_cache()
	for cell_variant in new_cells:
		var cell: Vector2i = cell_variant
		_refresh_road_neighborhood(cell)
		road_placed.emit(cell)
	_queue_service_recalculation()
	return true


func place_road(grid_pos: Vector2i) -> bool:
	# Preserve the legacy single-tile contract for save tools and systems that
	# intentionally place one tile. Interactive drag construction uses the
	# atomic place_road_path() transaction instead.
	if get_road_placement_error(grid_pos) != "":
		return false
	if not EconomyManager.spend_simoleons(ROAD_COST):
		return false
	roads[grid_pos] = null
	invalidate_road_connectivity_cache()
	_refresh_road_neighborhood(grid_pos)
	road_placed.emit(grid_pos)
	_queue_service_recalculation()
	return true

func restore_road(grid_pos: Vector2i) -> bool:
	# Save restoration bypasses new-placement restrictions (e.g. reserved asphalt),
	# but still requires the saved tile to belong to the restored city land.
	if not BuildManager.is_inside_world(grid_pos) or not LandExpansionManager.is_cell_unlocked(grid_pos):
		return false
	if roads.has(grid_pos):
		return true
	roads[grid_pos] = null
	invalidate_road_connectivity_cache()
	_refresh_road_neighborhood(grid_pos)
	road_placed.emit(grid_pos)
	_queue_service_recalculation()
	return true

func place_road_at_world(world_pos: Vector3) -> bool:
	return place_road(BuildManager.world_to_grid(world_pos))

func _get_gateway_connected_roads_if_removed(grid_pos: Vector2i) -> Dictionary:
	var visited: Dictionary = {}
	if grid_pos == GATEWAY_ROAD_CELL or not roads.has(GATEWAY_ROAD_CELL):
		return visited
	# Simulate Gateway reachability after demolition without mutating live state.
	var pending: Array[Vector2i] = [GATEWAY_ROAD_CELL]
	var cursor := 0
	while cursor < pending.size():
		var current := pending[cursor]
		cursor += 1
		if current == grid_pos or visited.has(current) or not roads.has(current):
			continue
		visited[current] = true
		for direction in CARDINAL_DIRECTIONS:
			var neighbour: Vector2i = current + direction
			if neighbour != grid_pos and roads.has(neighbour) and not visited.has(neighbour):
				pending.append(neighbour)
	return visited

func get_disconnected_road_count_if_removed(grid_pos: Vector2i) -> int:
	if grid_pos == GATEWAY_ROAD_CELL or not roads.has(grid_pos):
		return 0
	# Count only tiles newly disconnected by this removal; pre-existing isolated
	# legacy segments must not inflate the warning shown to the player.
	var previously_disconnected := roads.size() - get_gateway_connected_roads().size()
	var connected_after := _get_gateway_connected_roads_if_removed(grid_pos)
	var disconnected_after_removal := roads.size() - 1 - connected_after.size()
	return maxi(0, disconnected_after_removal - previously_disconnected)

func _building_has_access_to_network(anchor: Vector2i, size: Vector2i, connected_roads: Dictionary) -> bool:
	for x in range(size.x):
		if connected_roads.has(anchor + Vector2i(x, -1)) or connected_roads.has(anchor + Vector2i(x, size.y)):
			return true
	for y in range(size.y):
		if connected_roads.has(anchor + Vector2i(-1, y)) or connected_roads.has(anchor + Vector2i(size.x, y)):
			return true
	return false

func get_disconnected_building_count_if_removed(grid_pos: Vector2i) -> int:
	if grid_pos == GATEWAY_ROAD_CELL or not roads.has(grid_pos):
		return 0
	var connected_before := get_gateway_connected_roads()
	var connected_after := _get_gateway_connected_roads_if_removed(grid_pos)
	var affected_buildings := 0
	for building in BuildManager.buildings.values():
		if not is_instance_valid(building):
			continue
		var definition_value: Variant = building.get("definition")
		if not definition_value is Dictionary:
			continue
		var definition: Dictionary = definition_value
		if definition.is_empty():
			continue
		var anchor: Vector2i = building.get("grid_pos")
		var size: Vector2i = definition.get("size", Vector2i(2, 2))
		if _building_has_access_to_network(anchor, size, connected_before) and not _building_has_access_to_network(anchor, size, connected_after):
			affected_buildings += 1
	return affected_buildings

func remove_road(grid_pos: Vector2i) -> bool:
	if grid_pos == GATEWAY_ROAD_CELL or not roads.has(grid_pos):
		return false
	var level := get_road_level(grid_pos)
	if level > 1:
		var last_upgrade_cost := ROAD_UPGRADE_COSTS_PER_TILE[level - 2]
		EconomyManager.add_simoleons(int(floor(float(last_upgrade_cost) * 0.5)))
	var road_mesh = roads[grid_pos]
	roads.erase(grid_pos)
	road_levels.erase(grid_pos)
	invalidate_road_connectivity_cache()
	if is_instance_valid(road_mesh):
		road_mesh.queue_free()
	_refresh_road_neighborhood(grid_pos)
	road_removed.emit(grid_pos)
	_queue_service_recalculation()
	return true


func _on_building_placed(building_data: Dictionary) -> void:
	var anchor: Vector2i = building_data.get("grid_pos", Vector2i.ZERO)
	var definition: Dictionary = building_data.get("definition", {})
	var size: Vector2i = definition.get("size", Vector2i.ONE)
	var frontage_cells: Dictionary = {}
	for x in range(size.x):
		for cell in [anchor + Vector2i(x, -1), anchor + Vector2i(x, size.y)]:
			if roads.has(cell):
				frontage_cells[cell] = true
	for y in range(size.y):
		for cell in [anchor + Vector2i(-1, y), anchor + Vector2i(size.x, y)]:
			if roads.has(cell):
				frontage_cells[cell] = true
	var building_id := str(building_data.get("id", ""))
	if building_id.is_empty():
		return
	var affected: Array[Vector2i] = []
	for cell_variant in frontage_cells.keys():
		var cell: Vector2i = cell_variant
		affected.append(cell)
	_building_frontage_roads[building_id] = affected
	_refresh_building_frontage_roads(affected)


func _on_building_removed(building_id: String) -> void:
	var affected: Array = _building_frontage_roads.get(building_id, [])
	_building_frontage_roads.erase(building_id)
	var affected_cells: Array[Vector2i] = []
	for cell_variant in affected:
		var cell: Vector2i = cell_variant
		affected_cells.append(cell)
	_refresh_building_frontage_roads(affected_cells)



func _refresh_building_frontage_roads(frontage_roads: Array[Vector2i]) -> void:
	# Headless tests exercise placement/access rules, not renderer resources.
	if DisplayServer.get_name() == "headless":
		return
	# Rebuild all affected road tiles first, then refresh each render chunk once.
	# This avoids repeatedly rebuilding the same chunk for large building fronts.
	var affected_cells: Dictionary = {}
	for road_cell in frontage_roads:
		if not roads.has(road_cell):
			continue
		affected_cells[road_cell] = true
		for direction in CARDINAL_DIRECTIONS:
			var neighbour := road_cell + direction
			if roads.has(neighbour):
				affected_cells[neighbour] = true
	var cells_to_refresh: Array[Vector2i] = []
	for cell_variant in affected_cells.keys():
		var cell: Vector2i = cell_variant
		cells_to_refresh.append(cell)
		_refresh_road_mesh(cell)
	if not cells_to_refresh.is_empty():
		_refresh_road_render_chunks_for_cells(cells_to_refresh)


func _queue_service_recalculation() -> void:
	if _service_recalc_queued:
		return
	_service_recalc_queued = true
	call_deferred("_flush_service_recalculation")

func _flush_service_recalculation() -> void:
	_service_recalc_queued = false
	if has_node("/root/TrafficManager"):
		TrafficManager.recalculate_from_roads()
	if has_node("/root/ServiceManager"):
		ServiceManager.recalculate_from_buildings()

func _refresh_road_neighborhood(grid_pos: Vector2i) -> void:
	# Connectivity changes can alter the removed/placed tile and each of its
	# four neighbors (for example straight -> T, or corner -> end).
	var affected_cells: Array[Vector2i] = [grid_pos]
	_refresh_road_mesh(grid_pos)
	for direction in CARDINAL_DIRECTIONS:
		var neighbour: Vector2i = grid_pos + direction
		if roads.has(neighbour):
			affected_cells.append(neighbour)
			_refresh_road_mesh(neighbour)
	_refresh_road_render_chunks_for_cells(affected_cells)

func _refresh_road_mesh(grid_pos: Vector2i) -> void:
	if not roads.has(grid_pos):
		return
	var old_mesh = roads.get(grid_pos)
	var new_mesh := _create_road_mesh(grid_pos)
	var revision := int(road_refresh_counts.get(grid_pos, 0)) + 1
	road_refresh_counts[grid_pos] = revision
	new_mesh.set_meta("road_tile_kind", get_road_tile_kind(grid_pos))
	new_mesh.set_meta("road_level", get_road_level(grid_pos))
	new_mesh.set_meta("road_revision", revision)
	# Keep tile geometry detached. The visible renderer is rebuilt as a single
	# ArrayMesh per 8x8 spatial chunk, reducing per-tile draw submission.
	roads[grid_pos] = new_mesh
	if is_instance_valid(old_mesh):
		old_mesh.queue_free()

func _road_chunk_key(grid_pos: Vector2i) -> Vector2i:
	return Vector2i(
		floori(float(grid_pos.x) / float(ROAD_RENDER_CHUNK_SIZE)),
		floori(float(grid_pos.y) / float(ROAD_RENDER_CHUNK_SIZE))
	)

func _refresh_all_road_render_chunks() -> void:
	var chunks: Dictionary = {}
	for cell in roads.keys():
		chunks[_road_chunk_key(cell)] = true
	for chunk_key in _road_render_chunks.keys():
		chunks[chunk_key] = true
	for chunk_key in chunks.keys():
		_rebuild_road_render_chunk(chunk_key)

func _refresh_road_render_chunks_for_cells(cells: Array[Vector2i]) -> void:
	var chunks: Dictionary = {}
	for cell in cells:
		chunks[_road_chunk_key(cell)] = true
	for chunk_key in chunks.keys():
		_rebuild_road_render_chunk(chunk_key)

func _rebuild_road_render_chunk(chunk_key: Vector2i) -> void:
	var old_chunk = _road_render_chunks.get(chunk_key)
	var chunk_cells: Array[Vector2i] = []
	# Visit only this chunk's fixed 8x8 footprint. Rebuilding one block must
	# never scan the entire city's road dictionary as the city grows.
	for x in range(chunk_key.x * ROAD_RENDER_CHUNK_SIZE, (chunk_key.x + 1) * ROAD_RENDER_CHUNK_SIZE):
		for z in range(chunk_key.y * ROAD_RENDER_CHUNK_SIZE, (chunk_key.y + 1) * ROAD_RENDER_CHUNK_SIZE):
			var cell := Vector2i(x, z)
			if roads.has(cell):
				chunk_cells.append(cell)
	if chunk_cells.is_empty():
		if is_instance_valid(old_chunk):
			old_chunk.queue_free()
		_road_render_chunks.erase(chunk_key)
		return

	if DisplayServer.get_name() == "headless":
		return

	# Keep one explicit batch per material class. The sidewalk expansion-joint
	# surface was added to tile meshes but was not included in this chunk
	# compositor; route every class explicitly and preserve it in the final mesh.
	var tools: Array[SurfaceTool] = []
	for _surface_index in range(6):
		var surface_tool := SurfaceTool.new()
		surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools.append(surface_tool)
	var chunk_origin := Vector3(
		float(chunk_key.x * ROAD_RENDER_CHUNK_SIZE) * GRID_SIZE,
		0.025,
		float(chunk_key.y * ROAD_RENDER_CHUNK_SIZE) * GRID_SIZE
	)
	for cell in chunk_cells:
		var tile_node = roads.get(cell) as MeshInstance3D
		if not is_instance_valid(tile_node) or tile_node.mesh == null:
			continue
		var tile_origin := Vector3(
			float(cell.x) * GRID_SIZE + GRID_HALF,
			0.0,
			float(cell.y) * GRID_SIZE + GRID_HALF
		)
		var local_transform := Transform3D(Basis.IDENTITY, tile_origin - chunk_origin)
		for surface_index in range(tile_node.mesh.get_surface_count()):
			var material: Material = tile_node.mesh.surface_get_material(surface_index)
			var tool_index := _road_material_surface_index(material)
			if tool_index >= 0:
				tools[tool_index].append_from(tile_node.mesh, surface_index, local_transform)

	var combined_mesh := ArrayMesh.new()
	var materials: Array[Material] = [
		_get_asphalt_material(),
		_get_yellow_marking_material(),
		_get_white_marking_material(),
		_get_curb_material(),
		_get_sidewalk_material(),
		_get_sidewalk_joint_material()
	]
	for index in range(tools.size()):
		if tools[index].get_vertex_count() == 0:
			continue
		var surface_index := combined_mesh.get_surface_count()
		combined_mesh = _commit_road_surface(combined_mesh, tools[index])
		if combined_mesh.get_surface_count() > surface_index:
			combined_mesh.surface_set_material(surface_index, materials[index])

	if combined_mesh.get_surface_count() == 0:
		if is_instance_valid(old_chunk):
			old_chunk.queue_free()
		_road_render_chunks.erase(chunk_key)
		return

	var chunk_instance := MeshInstance3D.new()
	chunk_instance.name = "RoadChunk_%d_%d" % [chunk_key.x, chunk_key.y]
	chunk_instance.mesh = combined_mesh
	chunk_instance.position = chunk_origin
	chunk_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk_instance.set_meta("road_tile_count", chunk_cells.size())
	chunk_instance.set_meta("chunk_size", ROAD_RENDER_CHUNK_SIZE)
	add_child(chunk_instance)
	_road_render_chunks[chunk_key] = chunk_instance
	if is_instance_valid(old_chunk):
		old_chunk.queue_free()

func _commit_road_surface(array_mesh: ArrayMesh, surface_tool: SurfaceTool) -> ArrayMesh:
	surface_tool.commit(array_mesh)
	return array_mesh

func _road_material_surface_index(material: Material) -> int:
	# Mesh surface materials can be returned as resource wrappers by the
	# RenderingServer. Route by a stable resource_name rather than relying on
	# object identity/equality, which can fail after mesh/resource duplication.
	if material == null:
		return -1
	match material.resource_name:
		"MshinRoadAsphalt": return 0
		"MshinRoadYellowMarking": return 1
		"MshinRoadWhiteMarking": return 2
		"MshinRoadCurb": return 3
		"MshinRoadSidewalk": return 4
		"MshinRoadSidewalkJoint": return 5
	return -1

func _create_road_mesh(grid_pos: Vector2i) -> Node3D:
	# Headless gameplay tests still exercise the neighbor graph and placement
	# rules without creating renderer resources.
	if DisplayServer.get_name() == "headless":
		return Node3D.new()

	var arms := _get_tile_arms(grid_pos)
	var tile_kind := get_road_tile_kind(grid_pos)
	var road_level := get_road_level(grid_pos)
	var road_half_width := ROAD_HALF_WIDTH_BY_LEVEL[road_level - 1]
	var sidewalk_width := SIDEWALK_WIDTH_BY_LEVEL[road_level - 1]
	var asphalt_tool := SurfaceTool.new()
	var marking_tool := SurfaceTool.new()
	var white_marking_tool := SurfaceTool.new()
	var curb_tool := SurfaceTool.new()
	var sidewalk_tool := SurfaceTool.new()
	var sidewalk_joint_tool := SurfaceTool.new()
	asphalt_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	marking_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	white_marking_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	curb_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	sidewalk_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	sidewalk_joint_tool.begin(Mesh.PRIMITIVE_TRIANGLES)

	var asphalt_boxes := 0
	var marking_boxes := 0
	var white_marking_boxes := 0
	var curb_boxes := 0
	var sidewalk_boxes := 0
	var sidewalk_joint_boxes := 0

	# Build the road surface as connected half-cell arms. A connected
	# perpendicular neighbor expands that side to the tile edge; otherwise
	# the road edge, raised curb and sidewalk occupy the remaining strip.
	for direction in arms:
		var left_direction := Vector2i(-direction.y, direction.x)
		var right_direction := -left_direction
		var left_connected: bool = arms.has(left_direction)
		var right_connected: bool = arms.has(right_direction)
		var left_extent: float = GRID_HALF if left_connected else road_half_width
		var right_extent: float = GRID_HALF if right_connected else road_half_width
		var width: float = left_extent + right_extent
		var side_offset: float = (right_extent - left_extent) * 0.5
		var arm_center_along := _direction_to_world(direction) * 0.5
		var arm_center := arm_center_along + _direction_to_world(right_direction) * side_offset
		var along_x: bool = direction.x != 0
		var road_size := Vector3(1.01, ROAD_SURFACE_HEIGHT, width) if along_x else Vector3(width, ROAD_SURFACE_HEIGHT, 1.01)
		_append_top_quad(asphalt_tool, grid_pos, arm_center + Vector3(0.0, ROAD_SURFACE_Y, 0.0), road_size)
		asphalt_boxes += 1

		for side_direction in [left_direction, right_direction]:
			if arms.has(side_direction):
				continue
			var side_extent: float = left_extent if side_direction == left_direction else right_extent
			var curb_center := arm_center_along + _direction_to_world(side_direction) * (side_extent + CURB_WIDTH * 0.5)
			curb_center.y = 0.09
			var sidewalk_center := arm_center_along + _direction_to_world(side_direction) * (side_extent + CURB_WIDTH + sidewalk_width * 0.5)
			sidewalk_center.y = 0.03
			var building_frontage := _is_building_frontage_center(grid_pos, side_direction)
			if building_frontage:
				# Lower the curb only where a registered building footprint meets
				# this road tile, then pave a flush pedestrian/driveway apron.
				var curb_segment_size := Vector3(0.23, 0.14, CURB_WIDTH) if along_x else Vector3(CURB_WIDTH, 0.14, 0.23)
				for segment_side in [-1.0, 1.0]:
					var segment_center := curb_center + _direction_to_world(direction) * (0.39 * float(segment_side))
					_append_box(curb_tool, grid_pos, segment_center, curb_segment_size)
					curb_boxes += 1
				var apron_center := arm_center_along + _direction_to_world(side_direction) * (side_extent + (CURB_WIDTH + sidewalk_width) * 0.5)
				apron_center.y = 0.061
				var apron_size := Vector3(0.56, 0.002, CURB_WIDTH + sidewalk_width) if along_x else Vector3(CURB_WIDTH + sidewalk_width, 0.002, 0.56)
				_append_top_quad(sidewalk_tool, grid_pos, apron_center, apron_size)
				sidewalk_boxes += 1
			else:
				var curb_size := Vector3(1.02, 0.14, CURB_WIDTH) if along_x else Vector3(CURB_WIDTH, 0.14, 1.02)
				_append_box(curb_tool, grid_pos, curb_center, curb_size)
				curb_boxes += 1

			var sidewalk_size := Vector3(1.02, 0.06, sidewalk_width) if along_x else Vector3(sidewalk_width, 0.06, 1.02)
			_append_top_quad(sidewalk_tool, grid_pos, sidewalk_center, sidewalk_size)
			sidewalk_boxes += 1
			_add_sidewalk_expansion_joint(sidewalk_joint_tool, grid_pos, sidewalk_center, along_x, sidewalk_width)
			sidewalk_joint_boxes += 1

	# A dead-end stub receives a transverse curb cap at the unconnected end.
	var connections := get_road_connections(grid_pos)
	if connections.size() <= 1:
		var travel_direction: Vector2i = connections[0] if connections.size() == 1 else DIR_UP
		var cap_direction := -travel_direction
		var cap_center := _direction_to_world(cap_direction) * 0.965
		cap_center.y = 0.09
		var cap_size := Vector3(road_half_width * 2.0, 0.14, CURB_WIDTH) if cap_direction.x != 0 else Vector3(CURB_WIDTH, 0.14, road_half_width * 2.0)
		_append_box(curb_tool, grid_pos, cap_center, cap_size)
		curb_boxes += 1

	_add_road_markings(marking_tool, white_marking_tool, sidewalk_tool, grid_pos, tile_kind, arms, road_level)
	marking_boxes = _count_marking_boxes(tile_kind, arms, grid_pos)
	if tile_kind in [TILE_CROSS, TILE_T]:
		# Every approach gets a full-width zebra crossing and one stop bar.
		white_marking_boxes = arms.size() * (CROSSWALK_STRIPE_COUNT + 1)
	else:
		white_marking_boxes = arms.size() * (_lane_divider_offsets(road_level).size() * 2 + 2)
	if tile_kind == TILE_CROSS:
		sidewalk_boxes += 4

	var road_mesh := ArrayMesh.new()
	_add_surface(road_mesh, asphalt_tool, _get_asphalt_material(), asphalt_boxes)
	_add_surface(road_mesh, marking_tool, _get_yellow_marking_material(), marking_boxes)
	_add_surface(road_mesh, white_marking_tool, _get_white_marking_material(), white_marking_boxes)
	_add_surface(road_mesh, curb_tool, _get_curb_material(), curb_boxes)
	_add_surface(road_mesh, sidewalk_tool, _get_sidewalk_material(), sidewalk_boxes)
	_add_surface(road_mesh, sidewalk_joint_tool, _get_sidewalk_joint_material(), sidewalk_joint_boxes)

	var instance := MeshInstance3D.new()
	instance.name = "Road_%d_%d_L%d_%s" % [grid_pos.x, grid_pos.y, road_level, tile_kind]
	instance.mesh = road_mesh
	# Roads are near-horizontal receiver surfaces; building/prop shadows still fall onto them.
	# Disabling per-tile shadow casting avoids submitting every road tile to the shadow pass.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance

func _direction_to_world(direction: Vector2i) -> Vector3:
	return Vector3(float(direction.x), 0.0, float(direction.y))

func _append_top_quad(surface_tool: SurfaceTool, grid_pos: Vector2i, center: Vector3, size: Vector3) -> void:
	# Asphalt, sidewalk slabs and painted markings are viewed from above.
	# Emit only the visible top face instead of six box faces; curbs retain
	# closed box geometry because their vertical sides are part of the silhouette.
	var half := size * 0.5
	var corners: Array[Vector3] = [
		Vector3(-half.x, half.y, -half.z),
		Vector3(-half.x, half.y, half.z),
		Vector3(half.x, half.y, half.z),
		Vector3(half.x, half.y, -half.z)
	]
	for index in [0, 1, 2, 0, 2, 3]:
		var point: Vector3 = center + corners[index]
		surface_tool.set_normal(Vector3.UP)
		surface_tool.set_uv(Vector2(
			(float(grid_pos.x) * GRID_SIZE + GRID_HALF + point.x) / ROAD_TEXTURE_WORLD_SCALE,
			(float(grid_pos.y) * GRID_SIZE + GRID_HALF + point.z) / ROAD_TEXTURE_WORLD_SCALE
		))
		surface_tool.add_vertex(point)

func _append_box(surface_tool: SurfaceTool, grid_pos: Vector2i, center: Vector3, size: Vector3) -> void:
	var half := size * 0.5
	var faces: Array = [
		[Vector3.UP, [Vector3(-half.x, half.y, -half.z), Vector3(-half.x, half.y, half.z), Vector3(half.x, half.y, half.z), Vector3(half.x, half.y, -half.z)]],
		[Vector3.DOWN, [Vector3(-half.x, -half.y, half.z), Vector3(-half.x, -half.y, -half.z), Vector3(half.x, -half.y, -half.z), Vector3(half.x, -half.y, half.z)]],
		[Vector3.FORWARD, [Vector3(half.x, -half.y, -half.z), Vector3(-half.x, -half.y, -half.z), Vector3(-half.x, half.y, -half.z), Vector3(half.x, half.y, -half.z)]],
		[Vector3.BACK, [Vector3(-half.x, -half.y, half.z), Vector3(half.x, -half.y, half.z), Vector3(half.x, half.y, half.z), Vector3(-half.x, half.y, half.z)]],
		[Vector3.RIGHT, [Vector3(half.x, -half.y, half.z), Vector3(half.x, -half.y, -half.z), Vector3(half.x, half.y, -half.z), Vector3(half.x, half.y, half.z)]],
		[Vector3.LEFT, [Vector3(-half.x, -half.y, -half.z), Vector3(-half.x, -half.y, half.z), Vector3(-half.x, half.y, half.z), Vector3(-half.x, half.y, -half.z)]]
	]
	var triangle_indices := [0, 1, 2, 0, 2, 3]
	for face in faces:
		var face_normal: Vector3 = face[0]
		var corners: Array = face[1]
		for index in triangle_indices:
			var point: Vector3 = center + corners[index]
			surface_tool.set_normal(face_normal)
			surface_tool.set_uv(Vector2(
				(float(grid_pos.x) * GRID_SIZE + GRID_HALF + point.x) / ROAD_TEXTURE_WORLD_SCALE,
				(float(grid_pos.y) * GRID_SIZE + GRID_HALF + point.z) / ROAD_TEXTURE_WORLD_SCALE
			))
			surface_tool.add_vertex(point)

func _add_road_markings(surface_tool: SurfaceTool, white_surface_tool: SurfaceTool, sidewalk_surface_tool: SurfaceTool, grid_pos: Vector2i, tile_kind: String, arms: Array[Vector2i], road_level: int) -> void:
	# Continuous edge guides keep tier-one residential roads readable.
	if tile_kind not in [TILE_CROSS, TILE_T]:
		for direction in arms:
			_add_road_edge_lines(white_surface_tool, grid_pos, direction, road_level)
	if tile_kind in [TILE_CROSS, TILE_T]:
		# Zebra crossings and stop bars are painted on every open approach,
		# including the terminating approach of a T-junction.
		for direction in arms:
			_add_crosswalk(white_surface_tool, grid_pos, direction, road_level)
			_add_stop_line(white_surface_tool, grid_pos, direction, road_level)
			_add_junction_turn_arrows(white_surface_tool, grid_pos, direction, road_level)
		if tile_kind in [TILE_CROSS, TILE_T]:
			# Small raised corner pads keep pedestrian space visually connected
			# through a four-way intersection instead of ending sidewalks abruptly.
			for x_side in [-1.0, 1.0]:
				for z_side in [-1.0, 1.0]:
					var corner_center := Vector3(x_side * 0.82, 0.095, z_side * 0.82)
					_append_top_quad(sidewalk_surface_tool, grid_pos, corner_center, Vector3(0.34, 0.06, 0.34))
			return

	if tile_kind != TILE_CROSS:
		for direction in arms:
			_add_lane_divider_dashes(white_surface_tool, grid_pos, direction, road_level)

	if tile_kind == TILE_CORNER:
		for direction in arms:
			_add_arm_center_dashes(surface_tool, grid_pos, direction)
		return

	var main_axis := Vector2i.ZERO
	if arms.has(DIR_LEFT) and arms.has(DIR_RIGHT):
		main_axis = DIR_RIGHT
	elif arms.has(DIR_UP) and arms.has(DIR_DOWN):
		main_axis = DIR_DOWN
	elif tile_kind == TILE_END and not arms.is_empty():
		main_axis = arms[0]
	if main_axis == Vector2i.ZERO:
		return

	if tile_kind == TILE_T:
		# Preserve the through-road centerline but leave a balanced open gap at the junction.
		for side in [-1.0, 1.0]:
			var center: Vector3 = _direction_to_world(main_axis) * (0.72 * float(side))
			center.y = 0.088
			var dash_size := Vector3(0.42, 0.006, 0.045) if main_axis.x != 0 else Vector3(0.045, 0.006, 0.42)
			_append_top_quad(surface_tool, grid_pos, center, dash_size)
	else:
		_add_axis_dashes(surface_tool, grid_pos, main_axis, false)

func _add_axis_dashes(surface_tool: SurfaceTool, grid_pos: Vector2i, axis: Vector2i, leave_center_gap: bool) -> void:
	var grid_coordinate: int = grid_pos.x if axis.x != 0 else grid_pos.y
	var cell_start: float = float(grid_coordinate) * GRID_SIZE
	for offset in range(int(GRID_SIZE)):
		var dash_center_along: float = float(offset) + 0.31
		var local_along: float = cell_start + dash_center_along - (cell_start + GRID_HALF)
		if leave_center_gap and absf(local_along) < 0.42:
			continue
		var center := _direction_to_world(axis) * local_along
		center.y = 0.088
		var dash_size := Vector3(0.50, 0.006, 0.045) if axis.x != 0 else Vector3(0.045, 0.006, 0.50)
		_append_top_quad(surface_tool, grid_pos, center, dash_size)

func _add_arm_center_dashes(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i) -> void:
	for distance in [0.43, 0.77]:
		var center := _direction_to_world(direction) * float(distance)
		center.y = 0.088
		var dash_size := Vector3(0.28, 0.006, 0.045) if direction.x != 0 else Vector3(0.045, 0.006, 0.28)
		_append_top_quad(surface_tool, grid_pos, center, dash_size)

func _lane_divider_offsets(level: int) -> Array[float]:
	# Return equal-width lane boundaries for one traffic direction. The centre
	# double-yellow line remains at zero; these are the dashed lane separators.
	match clampi(level, 1, 4):
		2:
			return [0.33]
		3:
			return [0.247, 0.493]
		4:
			return [0.205, 0.410, 0.615]
	return []

func get_road_lane_widths(level: int) -> Array[float]:
	var tier := clampi(level, 1, 4)
	var boundaries: Array[float] = [0.0]
	boundaries.append_array(_lane_divider_offsets(tier))
	boundaries.append(ROAD_HALF_WIDTH_BY_LEVEL[tier - 1])
	var widths: Array[float] = []
	for index in range(boundaries.size() - 1):
		widths.append(boundaries[index + 1] - boundaries[index])
	return widths

func get_road_lane_count(level: int) -> int:
	return get_road_lane_widths(level).size() * 2

func get_junction_turn_types(level: int) -> Array[String]:
	var lane_count := get_road_lane_widths(level).size()
	var turn_types: Array[String] = []
	for lane_index in range(lane_count):
		if lane_count == 1:
			turn_types.append("straight_left_right")
		elif lane_count >= 2 and lane_index == 0:
			turn_types.append("left")
		elif lane_count == 2 and lane_index == 1:
			turn_types.append("straight_right")
		elif lane_count >= 3 and lane_index == lane_count - 1:
			turn_types.append("right")
		else:
			turn_types.append("straight")
	return turn_types



func _is_building_frontage_center(road_cell: Vector2i, side_direction: Vector2i) -> bool:
	var building = BuildManager.building_cells.get(road_cell + side_direction)
	if not is_instance_valid(building):
		return false
	var building_anchor: Vector2i = building.grid_pos
	var building_size: Vector2i = building.definition.get("size", Vector2i.ONE)
	# One centered curb cut per building frontage avoids a row of driveway
	# gaps when a larger footprint touches multiple road tiles.
	if side_direction.y != 0:
		var frontage_center_x := building_anchor.x + floori(float(building_size.x - 1) * 0.5)
		return road_cell.x == frontage_center_x
	var frontage_center_y := building_anchor.y + floori(float(building_size.y - 1) * 0.5)
	return road_cell.y == frontage_center_y



func _add_road_edge_lines(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i, road_level: int) -> void:
	var lateral := Vector2i(-direction.y, direction.x)
	var edge_offset := ROAD_HALF_WIDTH_BY_LEVEL[clampi(road_level, 1, 4) - 1] - 0.055
	for side in [-1.0, 1.0]:
		# Each road tile contributes one full half-cell segment. Adjacent
		# segments meet at tile boundaries, producing continuous edge lines.
		var center := _direction_to_world(direction) * 0.5 + _direction_to_world(lateral) * (edge_offset * float(side))
		center.y = 0.091
		var size := Vector3(1.02, 0.006, ROAD_EDGE_LINE_WIDTH) if direction.x != 0 else Vector3(ROAD_EDGE_LINE_WIDTH, 0.006, 1.02)
		_append_top_quad(surface_tool, grid_pos, center, size)


func _add_sidewalk_expansion_joint(surface_tool: SurfaceTool, grid_pos: Vector2i, arm_center: Vector3, along_x: bool, sidewalk_width: float) -> void:
	# Transverse concrete joints divide each metre-long sidewalk slab.
	var center := arm_center
	center.y = 0.061
	var joint_size := Vector3(SIDEWALK_JOINT_WIDTH, 0.002, sidewalk_width) if along_x else Vector3(sidewalk_width, 0.002, SIDEWALK_JOINT_WIDTH)
	_append_top_quad(surface_tool, grid_pos, center, joint_size)


func _add_lane_divider_dashes(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i, road_level: int) -> void:
	var lateral := Vector2i(-direction.y, direction.x)
	var offsets: Array[float] = _lane_divider_offsets(road_level)
	for offset: float in offsets:
		for side in [-1.0, 1.0]:
			var side_sign: float = float(side)
			var center: Vector3 = _direction_to_world(direction) * 0.62 + _direction_to_world(lateral) * (offset * side_sign)
			center.y = 0.091
			var dash_size: Vector3 = Vector3(0.28, 0.006, 0.035) if direction.x != 0 else Vector3(0.035, 0.006, 0.28)
			_append_top_quad(surface_tool, grid_pos, center, dash_size)

func get_crosswalk_span(level: int) -> float:
	return ROAD_HALF_WIDTH_BY_LEVEL[clampi(level, 1, 4) - 1] * 2.0 - 0.08

func get_stop_line_span(level: int) -> float:
	return ROAD_HALF_WIDTH_BY_LEVEL[clampi(level, 1, 4) - 1] * 2.0 - 0.16

func _add_crosswalk(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i, road_level: int) -> void:
	var span := get_crosswalk_span(road_level)
	var stripe_spacing := CROSSWALK_DEPTH / float(CROSSWALK_STRIPE_COUNT - 1)
	for stripe_index in range(CROSSWALK_STRIPE_COUNT):
		# Each zebra bar runs across the full carriageway; the bars are spaced
		# along the direction of travel to form a proper crossing band.
		var longitudinal_offset := (float(stripe_index) - float(CROSSWALK_STRIPE_COUNT - 1) * 0.5) * stripe_spacing
		var center := _direction_to_world(direction) * (0.58 + longitudinal_offset)
		center.y = 0.089
		var stripe_size := Vector3(CROSSWALK_STRIPE_DEPTH, 0.006, span) if direction.x != 0 else Vector3(span, 0.006, CROSSWALK_STRIPE_DEPTH)
		_append_top_quad(surface_tool, grid_pos, center, stripe_size)

func _add_stop_line(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i, road_level: int) -> void:
	# Stop bars sit on the vehicle side of the zebra crossing and span almost
	# the full carriageway, leaving a small clear margin at each curb.
	var center := _direction_to_world(direction) * 0.30
	center.y = 0.09
	var span := get_stop_line_span(road_level)
	var stop_bar_size := Vector3(0.065, 0.006, span) if direction.x != 0 else Vector3(span, 0.006, 0.065)
	_append_top_quad(surface_tool, grid_pos, center, stop_bar_size)

func _add_junction_turn_arrows(surface_tool: SurfaceTool, grid_pos: Vector2i, direction: Vector2i, road_level: int) -> void:
	# Right-hand traffic approaches the junction on the positive lateral side
	# of each outward-facing road arm. Lane centres come from the same boundary
	# data used to paint separators, so arrows remain centred after upgrades.
	var lane_widths := get_road_lane_widths(road_level)
	var turn_types := get_junction_turn_types(road_level)
	var lateral := _direction_to_world(Vector2i(-direction.y, direction.x))
	var forward := -_direction_to_world(direction)
	var lateral_offset := 0.0
	for lane_index in range(lane_widths.size()):
		var lane_width: float = lane_widths[lane_index]
		var lane_center_offset := lateral_offset + lane_width * 0.5
		var lane_center := _direction_to_world(direction) * 0.93 + lateral * lane_center_offset
		lane_center.y = 0.098
		_append_lane_direction_arrow(surface_tool, grid_pos, lane_center, forward, lateral, turn_types[lane_index])
		lateral_offset += lane_width

func _append_lane_direction_arrow(surface_tool: SurfaceTool, grid_pos: Vector2i, center: Vector3, forward: Vector3, lateral: Vector3, turn_kind: String) -> void:
	# Every lane keeps a straight stem; shared two-lane streets also show
	# both permitted turns, while wider roads assign turns to dedicated lanes.
	_append_oriented_marking_quad(surface_tool, grid_pos, center - forward * 0.02, forward, lateral, 0.09, 0.035)
	var straight_tip := center + forward * 0.09
	var straight_base := center + forward * 0.035
	_append_top_triangle(surface_tool, grid_pos, straight_tip, straight_base + lateral * 0.075, straight_base - lateral * 0.075)
	var turn_signs: Array[float] = []
	if turn_kind == "straight_left_right":
		turn_signs = [-1.0, 1.0]
	elif turn_kind == "left":
		turn_signs = [-1.0]
	elif turn_kind in ["right", "straight_right"]:
		turn_signs = [1.0]
	for turn_sign in turn_signs:
		var branch_direction := lateral * turn_sign
		var branch_origin := center + forward * 0.045
		_append_oriented_marking_quad(surface_tool, grid_pos, branch_origin + branch_direction * 0.03, branch_direction, forward, 0.08, 0.035)
		var turn_tip := branch_origin + branch_direction * 0.09
		var turn_base := turn_tip - branch_direction * 0.05
		_append_top_triangle(surface_tool, grid_pos, turn_tip, turn_base + forward * 0.065, turn_base - forward * 0.065)

func _append_oriented_marking_quad(surface_tool: SurfaceTool, grid_pos: Vector2i, center: Vector3, axis: Vector3, cross_axis: Vector3, length: float, width: float) -> void:
	var along := axis.normalized() * (length * 0.5)
	var across := cross_axis.normalized() * (width * 0.5)
	var p0 := center - along - across
	var p1 := center - along + across
	var p2 := center + along + across
	var p3 := center + along - across
	_append_top_triangle(surface_tool, grid_pos, p0, p1, p2)
	_append_top_triangle(surface_tool, grid_pos, p0, p2, p3)

func _append_top_triangle(surface_tool: SurfaceTool, grid_pos: Vector2i, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).y < 0.0:
		var swap_point := b
		b = c
		c = swap_point
	for point in [a, b, c]:
		surface_tool.set_normal(Vector3.UP)
		surface_tool.set_uv(Vector2(
			(float(grid_pos.x) * GRID_SIZE + GRID_HALF + point.x) / ROAD_TEXTURE_WORLD_SCALE,
			(float(grid_pos.y) * GRID_SIZE + GRID_HALF + point.z) / ROAD_TEXTURE_WORLD_SCALE
		))
		surface_tool.add_vertex(point)

func _count_marking_boxes(tile_kind: String, arms: Array[Vector2i], grid_pos: Vector2i) -> int:
	if tile_kind == TILE_CROSS:
		return 0
	if tile_kind == TILE_CORNER:
		return arms.size() * 2
	if tile_kind == TILE_T:
		return 2
	return 2

func _add_surface(array_mesh: ArrayMesh, surface_tool: SurfaceTool, material: Material, expected_boxes: int) -> void:
	if expected_boxes <= 0:
		return
	var arrays := surface_tool.commit_to_arrays()
	if arrays[Mesh.ARRAY_VERTEX].is_empty():
		return
	var surface_index := array_mesh.get_surface_count()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	array_mesh.surface_set_material(surface_index, material)

func _get_asphalt_material() -> StandardMaterial3D:
	if _shared_asphalt_material != null:
		return _shared_asphalt_material
	_shared_asphalt_material = RoadSurfaceMaterialScript.create_asphalt_material()
	_shared_asphalt_material.resource_name = "MshinRoadAsphalt"
	_shared_asphalt_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_shared_asphalt_material.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	_shared_asphalt_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _shared_asphalt_material


func _get_sidewalk_joint_material() -> StandardMaterial3D:
	if _shared_sidewalk_joint_material != null:
		return _shared_sidewalk_joint_material
	_shared_sidewalk_joint_material = StandardMaterial3D.new()
	_shared_sidewalk_joint_material.resource_name = "MshinRoadSidewalkJoint"
	_shared_sidewalk_joint_material.albedo_color = Color(0.47, 0.49, 0.46, 1.0)
	_shared_sidewalk_joint_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_shared_sidewalk_joint_material.roughness = 1.0
	return _shared_sidewalk_joint_material


func _get_sidewalk_material() -> StandardMaterial3D:
	if _shared_sidewalk_material != null:
		return _shared_sidewalk_material
	_shared_sidewalk_material = StandardMaterial3D.new()
	_shared_sidewalk_material.resource_name = "MshinRoadSidewalk"
	_shared_sidewalk_material.albedo_color = Color(0.62, 0.63, 0.59, 1.0)
	_shared_sidewalk_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_shared_sidewalk_material.roughness = 0.96
	return _shared_sidewalk_material

func _get_curb_material() -> StandardMaterial3D:
	if _shared_curb_material != null:
		return _shared_curb_material
	_shared_curb_material = StandardMaterial3D.new()
	_shared_curb_material.resource_name = "MshinRoadCurb"
	_shared_curb_material.albedo_color = Color(0.72, 0.73, 0.69, 1.0)
	_shared_curb_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_shared_curb_material.roughness = 0.94
	return _shared_curb_material

func _get_yellow_marking_material() -> StandardMaterial3D:
	if _shared_yellow_material != null:
		return _shared_yellow_material
	_shared_yellow_material = StandardMaterial3D.new()
	_shared_yellow_material.resource_name = "MshinRoadYellowMarking"
	_shared_yellow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_yellow_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_shared_yellow_material.albedo_color = Color(0.96, 0.77, 0.24, 1.0)
	return _shared_yellow_material

func _get_white_marking_material() -> StandardMaterial3D:
	if _shared_white_material != null:
		return _shared_white_material
	_shared_white_material = StandardMaterial3D.new()
	_shared_white_material.resource_name = "MshinRoadWhiteMarking"
	_shared_white_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shared_white_material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_shared_white_material.albedo_color = Color(0.92, 0.92, 0.86, 1.0)
	return _shared_white_material

func get_road_count() -> int:
	return roads.size()

func get_road_render_chunk_count() -> int:
	return _road_render_chunks.size()
