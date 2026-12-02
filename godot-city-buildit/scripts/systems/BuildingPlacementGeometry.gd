extends RefCounted
## Shared physical dimensions and placement queries for Mshin's 2 m city grid.
## Road rendering, building placement and road-access validation must use this profile.

const GRID_SIZE: float = 2.0
const ASPHALT_WIDTH: float = 7.4
const CURB_WIDTH: float = 0.08
const CURB_OVERLAP: float = 0.02
const SIDEWALK_WIDTH: float = 1.28
const ASPHALT_HALF_WIDTH: float = ASPHALT_WIDTH * 0.5

static func pedestrian_edge_offset() -> float:
	return ASPHALT_HALF_WIDTH + CURB_OVERLAP

static func outer_pedestrian_edge() -> float:
	return pedestrian_edge_offset() + SIDEWALK_WIDTH

static func max_access_cells() -> int:
	return int(ceil(outer_pedestrian_edge() / GRID_SIZE)) + 1

static func footprint_world_rect(anchor: Vector2i, size: Vector2i) -> Rect2:
	return Rect2(
		Vector2(float(anchor.x) * GRID_SIZE, float(anchor.y) * GRID_SIZE),
		Vector2(float(size.x) * GRID_SIZE, float(size.y) * GRID_SIZE)
	)

static func grid_cell_world_rect(cell: Vector2i) -> Rect2:
	return footprint_world_rect(cell, Vector2i.ONE)

static func access_probe_count(size: Vector2i) -> int:
	return 2 * (size.x + size.y)

## Returns the first cell just outside one footprint edge and its outward direction.
## Ordering is deterministic: north, south, west, east.
static func access_probe(anchor: Vector2i, size: Vector2i, probe_index: int) -> Dictionary:
	if probe_index < 0 or probe_index >= access_probe_count(size):
		return {}
	if probe_index < size.x:
		return {"cell": anchor + Vector2i(probe_index, -1), "direction": Vector2i(0, -1)}
	var index := probe_index - size.x
	if index < size.x:
		return {"cell": anchor + Vector2i(index, size.y), "direction": Vector2i(0, 1)}
	index -= size.x
	if index < size.y:
		return {"cell": anchor + Vector2i(-1, index), "direction": Vector2i(-1, 0)}
	index -= size.y
	return {"cell": anchor + Vector2i(size.x, index), "direction": Vector2i(1, 0)}

## One authoritative reservation check for every cell occupied by a building.
## Legacy restore may ignore pedestrian paving reservations, but never logical roads.
static func is_footprint_clear_of_roads(road_system: Node, anchor: Vector2i, size: Vector2i, include_pedestrian_surface: bool = true) -> bool:
	if road_system == null:
		return true
	for x in range(size.x):
		for y in range(size.y):
			var cell := anchor + Vector2i(x, y)
			if road_system.has_method("has_road") and road_system.has_road(cell):
				return false
			if include_pedestrian_surface and road_system.has_method("is_cell_covered_by_road_surface") and road_system.is_cell_covered_by_road_surface(cell):
				return false
	return true
