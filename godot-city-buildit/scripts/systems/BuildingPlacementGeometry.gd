extends RefCounted
## Shared physical dimensions and placement queries for Mshin's 2 m city grid.
## Road rendering, building placement and road-access validation must use this profile.

const RoadProfiles = preload("res://scripts/systems/RoadProfileCatalog.gd")

const GRID_SIZE: float = 2.0
const WORLD_POSITION_PRECISION: float = 0.001 # 1 mm; placement remains continuous in world space.
const GRID_SNAP_EPSILON: float = 0.001
const PLACEMENT_CONTACT_EPSILON: float = 0.0001
# Keep the live city envelope stable until road occupancy, building clearance and
# Gateway geometry are migrated together. New classes are defined in RoadProfiles.
const ASPHALT_WIDTH: float = RoadProfiles.LEGACY_TOTAL_WIDTH
const CURB_WIDTH: float = RoadProfiles.LEGACY_CURB_WIDTH
const CURB_OVERLAP: float = 0.02
const SIDEWALK_WIDTH: float = RoadProfiles.LEGACY_SIDEWALK_WIDTH
const VEHICLE_CARRIAGEWAY_WIDTH: float = RoadProfiles.LEGACY_CARRIAGEWAY_WIDTH
const VEHICLE_HALF_WIDTH: float = VEHICLE_CARRIAGEWAY_WIDTH * 0.5
const ASPHALT_HALF_WIDTH: float = ASPHALT_WIDTH * 0.5

static func quantize_world_origin(origin: Vector2) -> Vector2:
	return Vector2(snappedf(origin.x, WORLD_POSITION_PRECISION), snappedf(origin.y, WORLD_POSITION_PRECISION))

static func asphalt_width_for_road_level(_road_level: int) -> float:
	# Road upgrade level is not a road classification; it never changes physical width.
	return ASPHALT_WIDTH

static func pedestrian_edge_offset() -> float:
	return VEHICLE_HALF_WIDTH + CURB_WIDTH

static func outer_pedestrian_edge() -> float:
	return pedestrian_edge_offset() + SIDEWALK_WIDTH

static func max_access_cells() -> int:
	return int(ceil(outer_pedestrian_edge() / GRID_SIZE)) + 1

static func footprint_world_rect(anchor: Vector2i, size: Vector2i) -> Rect2:
	return footprint_world_rect_at(
		Vector2(float(anchor.x) * GRID_SIZE, float(anchor.y) * GRID_SIZE),
		size
	)

## Continuous world-space footprint rectangle. Unlike the legacy grid overload,
## this preserves sub-grid offsets so a building can sit flush against a sidewalk edge.
static func footprint_world_rect_at(anchor_world: Vector2, size: Vector2i) -> Rect2:
	return Rect2(
		anchor_world,
		Vector2(float(size.x) * GRID_SIZE, float(size.y) * GRID_SIZE)
	)

## Convert a world-space footprint centre into its exact top-left world-space anchor.
static func world_to_footprint_origin(world_position: Vector3, size: Vector2i) -> Vector2:
	return Vector2(
		world_position.x - float(size.x) * GRID_SIZE * 0.5,
		world_position.z - float(size.y) * GRID_SIZE * 0.5
	)

## World-space centre of a footprint; y is supplied by the caller for ground/ghost/move height.
static func footprint_center_world(anchor: Vector2i, size: Vector2i, world_y: float = 0.0) -> Vector3:
	return Vector3(
		(float(anchor.x) + float(size.x) * 0.5) * GRID_SIZE,
		world_y,
		(float(anchor.y) + float(size.y) * 0.5) * GRID_SIZE
	)

## Input and previews track the footprint centre, while saves/occupancy store its top-left anchor.
static func world_to_footprint_anchor(world_position: Vector3, size: Vector2i) -> Vector2i:
	var anchor_world := world_to_footprint_origin(world_position, size)
	return Vector2i(floori((anchor_world.x + GRID_SNAP_EPSILON) / GRID_SIZE), floori((anchor_world.y + GRID_SNAP_EPSILON) / GRID_SIZE))

static func grid_cell_world_rect(cell: Vector2i) -> Rect2:
	return footprint_world_rect(cell, Vector2i.ONE)

## Returns true only when the rectangles share positive area. Border contact is allowed.
static func rects_overlap_area(a: Rect2, b: Rect2) -> bool:
	return a.position.x < b.end.x and a.end.x > b.position.x and a.position.y < b.end.y and a.end.y > b.position.y

## Strict positive-area overlap with a small numerical tolerance. Exact edge contact
## and sub-0.1 mm floating-point noise do not count as a road/building collision.
static func rects_overlap_physical_area(a: Rect2, b: Rect2) -> bool:
	var epsilon := PLACEMENT_CONTACT_EPSILON
	return (
		a.position.x < b.end.x - epsilon
		and a.end.x > b.position.x + epsilon
		and a.position.y < b.end.y - epsilon
		and a.end.y > b.position.y + epsilon
	)

## Access probes derived from the exact world-space footprint edges.
## Each probe is a grid cell immediately outside an edge that overlaps the
## building frontage. This preserves fractional placement instead of rounding
## the footprint back to a coarse grid anchor before checking pedestrian access.
static func access_probes_at_world(origin: Vector2, size: Vector2i) -> Array[Dictionary]:
	var probes: Array[Dictionary] = []
	var epsilon := PLACEMENT_CONTACT_EPSILON
	var end_x := origin.x + float(size.x) * GRID_SIZE
	var end_y := origin.y + float(size.y) * GRID_SIZE
	var first_x := floori((origin.x + epsilon) / GRID_SIZE)
	var last_x := floori((end_x - epsilon) / GRID_SIZE)
	var first_y := floori((origin.y + epsilon) / GRID_SIZE)
	var last_y := floori((end_y - epsilon) / GRID_SIZE)
	var north_y := floori((origin.y + epsilon) / GRID_SIZE) - 1
	var south_y := floori((end_y - epsilon) / GRID_SIZE) + 1
	var west_x := floori((origin.x + epsilon) / GRID_SIZE) - 1
	var east_x := floori((end_x - epsilon) / GRID_SIZE) + 1
	for x in range(first_x, last_x + 1):
		probes.append({"cell": Vector2i(x, north_y), "heading": Vector2i.UP, "distance": 0, "junction_exit": false})
	for x in range(first_x, last_x + 1):
		probes.append({"cell": Vector2i(x, south_y), "heading": Vector2i.DOWN, "distance": 0, "junction_exit": false})
	for y in range(first_y, last_y + 1):
		probes.append({"cell": Vector2i(west_x, y), "heading": Vector2i.LEFT, "distance": 0, "junction_exit": false})
	for y in range(first_y, last_y + 1):
		probes.append({"cell": Vector2i(east_x, y), "heading": Vector2i.RIGHT, "distance": 0, "junction_exit": false})
	return probes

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
	if include_pedestrian_surface:
		if road_system.has_method("does_footprint_overlap_road_surface"):
			return not road_system.does_footprint_overlap_road_surface(anchor, size)
		for x in range(size.x):
			for y in range(size.y):
				var cell := anchor + Vector2i(x, y)
				if road_system.has_method("is_cell_covered_by_road_surface") and road_system.is_cell_covered_by_road_surface(cell):
					return false
	return true
