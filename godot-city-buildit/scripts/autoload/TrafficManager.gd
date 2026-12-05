extends Node

const GatewayConnectorScript = preload("res://scripts/world/roads/GatewayConnector.gd")
const PlacementGeometry = preload("res://scripts/systems/BuildingPlacementGeometry.gd")
const RoadProfiles = preload("res://scripts/systems/RoadProfileCatalog.gd")

signal traffic_changed(demand: int, capacity: int, congestion_ratio: float)
signal fleet_changed(public_count: int, emergency_count: int)

# World scale is 1 unit = 1 metre. A calibrated base of 2.083333 m/s yields
# conservative 30 km/h city (4x) and 120 km/h motorway (16x) speed ceilings.
const RESIDENTS_PER_TRAFFIC_UNIT: int = 50
const RESIDENTS_PER_ADDITIONAL_TRAFFIC_VEHICLE: int = 5000
const TRAFFIC_UNITS_PER_LANE: int = 1
const VEHICLE_BASE_SPEED: float = 2.0833333333
const CITY_SPEED_MULTIPLIER: float = 4.0
const CITY_SPEED_LIMIT_KMH: float = 30.0
const HIGHWAY_SPEED_MULTIPLIER: float = 16.0
const HIGHWAY_SPEED_LIMIT_KMH: float = 120.0
const HIGHWAY_SPAWN_INTERVAL: float = 1.5
const MOTORWAY_FLOW_SPAWN_INTERVAL: float = 0.45
const MAX_MOTORWAY_FLOW_VEHICLES: int = 42
const HIGHWAY_VEHICLE_CLASSES: Array[String] = ["sedan", "suv", "pickup", "open_truck", "semi_truck", "bus", "sedan", "suv", "semi_truck", "coach"]
const RESIDENTIAL_SPAWN_INTERVAL: float = 3.5
const HIGHWAY_WORLD_X: float = -85.0
const HIGHWAY_GRID_X: int = -42
# Cell centres cover the complete 700 m rendered motorway: z=-349 m through z=349 m.
const HIGHWAY_MIN_GRID_Z: int = -175
const HIGHWAY_MAX_GRID_Z: int = 174
# Seven physical lanes per carriageway, measured from the highway centre line.
const HIGHWAY_LANE_OFFSETS: Array[float] = [24.45, 20.75, 17.05, 13.35, 9.65, 5.95, 2.25]
const EMERGENCY_SPAWN_INTERVAL: float = 12.0
# City traffic decisions are less latency-sensitive than rendering and vehicle motion.
# Keep vehicle motion per-frame, but schedule manager-wide scans at bounded rates.
const JUNCTION_CONTROLLER_INTERVAL: float = 0.1
const VEHICLE_PRUNE_INTERVAL: float = 0.5
const EMERGENCY_DISPATCH_SCAN_INTERVAL: float = 0.5
const FLEET_SIGNAL_INTERVAL: float = 0.25
const MAX_PUBLIC_VEHICLES: int = 18
const MAX_EMERGENCY_VEHICLES: int = 8
const MIN_FOLLOWING_GAP: float = 2.25
const SAFE_FOLLOWING_GAP: float = 5.5
const MAX_TRAFFIC_STOP_SECONDS: float = 4.0
const CONGESTION_CRAWL_SPEED: float = 1.0
const JUNCTION_YELLOW_SECONDS: float = 1.0
const JUNCTION_ALL_RED_SECONDS: float = 0.5
const JUNCTION_MIN_GREEN_SECONDS: float = 2.0
const JUNCTION_MAX_GREEN_SECONDS: float = 7.0
const JUNCTION_RIGHT_OF_WAY_MAX_WAIT_SECONDS: float = 8.0
const LANE_CENTER_OFFSET: float = RoadProfiles.LEGACY_TRAFFIC_LANE_OFFSET
const CITY_OVERTAKE_LANE_OFFSET: float = RoadProfiles.LEGACY_OVERTAKE_LANE_OFFSET
const OVERTAKE_START_GAP: float = 3.25
const OVERTAKE_MAX_START_GAP: float = 10.0
const OVERTAKE_CLEAR_GAP: float = 3.5
const OVERTAKE_ONCOMING_CLEARANCE: float = 18.0
const JUNCTION_EXIT_CLEARANCE_CELLS: int = 2
const JUNCTION_MOVEMENT_CURVE_SAMPLES: int = 8
const CARDINAL_DIRECTIONS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, 0),
]

var traffic_demand: int = 0
var road_capacity: int = 0
var congestion_ratio: float = 0.0
var vehicle_simulation_enabled: bool = true

var _highway_spawn_elapsed: float = 0.0
var _motorway_flow_spawn_elapsed: float = 0.0
var _motorway_flow_cursor: int = 0
var _residential_spawn_elapsed: float = 0.0
var _residential_home_cursor: int = 0
var _highway_lane_cursor: int = 0
var _highway_direction_cursor: int = 0
var _emergency_elapsed: float = 0.0
var _active_vehicles: Array[TrafficVehicle] = []
var _junction_reservations: Dictionary = {}
var _junction_signal_states: Dictionary = {}
var _blocked_road_cells: Dictionary = {}
var _road_block_sources: Dictionary = {}
var _active_vehicle: TrafficVehicle
var _station_dispatch_elapsed: Dictionary = {}
var _route_destination_cursor: int = 0
var _junction_update_elapsed: float = 0.0
var _vehicle_prune_elapsed: float = 0.0
var _emergency_dispatch_scan_elapsed: float = 0.0
var _fleet_signal_elapsed: float = 0.0
var _last_emitted_public_count: int = -1
var _last_emitted_emergency_count: int = -1

func _ready() -> void:
	print("[TrafficManager] Right-hand traffic, multi-vehicle flow and emergency fleets online")

func _process(delta: float) -> void:
	# Vehicle transforms still update every frame in TrafficVehicle. These
	# manager-wide scans only maintain bookkeeping and signal phases, so they
	# do not need to compete with camera rendering at 60 Hz.
	_vehicle_prune_elapsed += delta
	if _vehicle_prune_elapsed >= VEHICLE_PRUNE_INTERVAL:
		_vehicle_prune_elapsed = fmod(_vehicle_prune_elapsed, VEHICLE_PRUNE_INTERVAL)
		_prune_vehicle_list()
	if vehicle_simulation_enabled:
		_junction_update_elapsed += delta
		if _junction_update_elapsed >= JUNCTION_CONTROLLER_INTERVAL:
			var junction_delta := _junction_update_elapsed
			_junction_update_elapsed = fmod(_junction_update_elapsed, JUNCTION_CONTROLLER_INTERVAL)
			_update_junction_controllers(junction_delta)
	if not vehicle_simulation_enabled:
		return
	# All ordinary public traffic now uses the highway -> city -> adjacent
	# return carriageway loop. One scheduler and one global cap prevent a
	# second city-only fleet from exceeding the empty-city traffic budget.
	_motorway_flow_spawn_elapsed += delta
	if _motorway_flow_spawn_elapsed >= MOTORWAY_FLOW_SPAWN_INTERVAL:
		_motorway_flow_spawn_elapsed = fmod(_motorway_flow_spawn_elapsed, MOTORWAY_FLOW_SPAWN_INTERVAL)
		if _active_motorway_flow_count() < MAX_MOTORWAY_FLOW_VEHICLES:
			spawn_motorway_flow_vehicle_now()
	_highway_spawn_elapsed += delta
	if _highway_spawn_elapsed >= HIGHWAY_SPAWN_INTERVAL:
		_highway_spawn_elapsed = fmod(_highway_spawn_elapsed, HIGHWAY_SPAWN_INTERVAL)
		if _active_highway_vehicle_count() < _get_highway_vehicle_limit() and _active_public_vehicle_count() < _get_public_vehicle_limit():
			spawn_highway_vehicle_now()
	_residential_spawn_elapsed += delta
	if _residential_spawn_elapsed >= RESIDENTIAL_SPAWN_INTERVAL:
		_residential_spawn_elapsed = fmod(_residential_spawn_elapsed, RESIDENTIAL_SPAWN_INTERVAL)
		if _active_city_vehicle_count() < _get_residential_vehicle_limit() and _active_public_vehicle_count() < _get_public_vehicle_limit():
			spawn_residential_vehicle_now()
	_emergency_dispatch_scan_elapsed += delta
	if _emergency_dispatch_scan_elapsed >= EMERGENCY_DISPATCH_SCAN_INTERVAL:
		var dispatch_delta := _emergency_dispatch_scan_elapsed
		_emergency_dispatch_scan_elapsed = fmod(_emergency_dispatch_scan_elapsed, EMERGENCY_DISPATCH_SCAN_INTERVAL)
		_update_emergency_dispatch(dispatch_delta)
	_fleet_signal_elapsed += delta
	if _fleet_signal_elapsed >= FLEET_SIGNAL_INTERVAL:
		_fleet_signal_elapsed = fmod(_fleet_signal_elapsed, FLEET_SIGNAL_INTERVAL)
		_emit_fleet_changed_if_needed()

func _emit_fleet_changed_if_needed() -> void:
	var public_count := _active_public_vehicle_count()
	var emergency_count := _active_emergency_vehicle_count()
	if public_count == _last_emitted_public_count and emergency_count == _last_emitted_emergency_count:
		return
	_last_emitted_public_count = public_count
	_last_emitted_emergency_count = emergency_count
	fleet_changed.emit(public_count, emergency_count)

func _prune_vehicle_list() -> void:
	var valid: Array[TrafficVehicle] = []
	for vehicle in _active_vehicles:
		if is_instance_valid(vehicle) and not vehicle.is_queued_for_deletion():
			valid.append(vehicle)
	_active_vehicles = valid
	var active_ids: Dictionary = {}
	for vehicle in _active_vehicles:
		active_ids[vehicle.get_instance_id()] = true
	for junction_cell in _junction_reservations.keys():
		var movements: Dictionary = _junction_reservations[junction_cell]
		for vehicle_id in movements.keys():
			if not active_ids.has(int(vehicle_id)):
				movements.erase(vehicle_id)
		if movements.is_empty():
			_junction_reservations.erase(junction_cell)
	_active_vehicle = null
	for vehicle in _active_vehicles:
		if vehicle.vehicle_kind == "civilian":
			_active_vehicle = vehicle
			break

func _active_public_vehicle_count() -> int:
	return _active_city_vehicle_count() + _active_highway_vehicle_count()

func _active_city_vehicle_count() -> int:
	var count := 0
	for vehicle in _active_vehicles:
		if is_instance_valid(vehicle) and vehicle.vehicle_kind == "civilian":
			count += 1
	return count

func _active_highway_vehicle_count() -> int:
	var count := 0
	for vehicle in _active_vehicles:
		if is_instance_valid(vehicle) and vehicle.vehicle_kind == "highway" and not vehicle.motorway_only:
			count += 1
	return count

func _active_motorway_flow_count() -> int:
	var count := 0
	for vehicle in _active_vehicles:
		if is_instance_valid(vehicle) and vehicle.motorway_only:
			count += 1
	return count

func _get_active_lane_index(vehicle: TrafficVehicle) -> int:
	if not is_instance_valid(vehicle) or vehicle.vehicle_kind != "highway" or vehicle.route.is_empty():
		return 0
	var segment_index := clampi(vehicle._segment_index, 0, vehicle.route.size() - 1)
	if segment_index + 1 >= vehicle.route.size():
		return 0
	var from_cell: Vector2i = vehicle.route[segment_index]
	var to_cell: Vector2i = vehicle.route[segment_index + 1]
	# The four motorway lane indices cease to exist at the merge. Once a
	# vehicle is on the city connector/roads, every public car uses city lane 0.
	if from_cell.x == HIGHWAY_GRID_X and to_cell.x == HIGHWAY_GRID_X and from_cell.y != to_cell.y:
		return clampi(vehicle.lane_index, 0, HIGHWAY_LANE_OFFSETS.size() - 1)
	return 0

func _active_emergency_vehicle_count() -> int:
	var count := 0
	for vehicle in _active_vehicles:
		if is_instance_valid(vehicle) and vehicle.vehicle_kind in ["police", "fire"]:
			count += 1
	return count

func _get_highway_vehicle_limit() -> int:
	return maxi(1, floori(float(_get_public_vehicle_limit()) * 0.5))

func _get_residential_vehicle_limit() -> int:
	return maxi(1, _get_public_vehicle_limit() - _get_highway_vehicle_limit())

func _get_public_vehicle_limit() -> int:
	# A city with no residents starts with four circulating public vehicles.
	# Capacity grows gradually with real population, not with the number of
	# road tiles, so an empty road grid cannot attract an oversized fleet.
	var population := maxi(0, GameManager.population)
	var population_bonus := int(float(population) / float(RESIDENTS_PER_ADDITIONAL_TRAFFIC_VEHICLE))
	return clampi(4 + population_bonus, 4, MAX_PUBLIC_VEHICLES)

func get_speed_multiplier_for_cell(_cell: Vector2i, vehicle_kind: String = "civilian") -> float:
	return HIGHWAY_SPEED_MULTIPLIER if vehicle_kind == "highway" else CITY_SPEED_MULTIPLIER

func get_speed_for_segment(from_cell: Vector2i, to_cell: Vector2i, vehicle_kind: String = "civilian") -> float:
	if vehicle_kind == "highway":
		var gateway_connector_segment := (
			from_cell.y == -1 and to_cell.y == -1
			and from_cell.x >= HIGHWAY_GRID_X and from_cell.x <= -23
			and to_cell.x >= HIGHWAY_GRID_X and to_cell.x <= -23
		)
		if gateway_connector_segment:
			# Reduce speed only on the single, straight, at-grade city access road.
			return VEHICLE_BASE_SPEED * 6.0
		if from_cell.x == HIGHWAY_GRID_X or to_cell.x == HIGHWAY_GRID_X:
			return VEHICLE_BASE_SPEED * HIGHWAY_SPEED_MULTIPLIER
	return VEHICLE_BASE_SPEED * CITY_SPEED_MULTIPLIER

func is_frontmost_vehicle_in_lane(vehicle: TrafficVehicle) -> bool:
	if not is_instance_valid(vehicle):
		return false
	for other in _active_vehicles:
		if not is_instance_valid(other) or other == vehicle:
			continue
		if other.route_key != vehicle.route_key or other.lane_direction != vehicle.lane_direction or _get_active_lane_index(other) != _get_active_lane_index(vehicle):
			continue
		if _is_city_traffic_segment(vehicle) and _is_city_traffic_segment(other) and other.city_overtake_active != vehicle.city_overtake_active:
			continue
		if other.route_distance - vehicle.route_distance > 0.0:
			return false
	return true

func is_junction_cell(grid_cell: Vector2i) -> bool:
	var road_system = _get_road_system()
	if not road_system or not road_system.has_road(grid_cell):
		return false
	return road_system.get_road_connections(grid_cell).size() >= 3

func _junction_queue_counts(junction_cell: Vector2i) -> Dictionary:
	var counts: Dictionary = {}
	for vehicle in _active_vehicles:
		if not is_instance_valid(vehicle) or vehicle.route.is_empty():
			continue
		var segment_index := clampi(vehicle._segment_index, 0, vehicle.route.size() - 1)
		if segment_index + 1 >= vehicle.route.size() or vehicle.route[segment_index + 1] != junction_cell:
			continue
		var approach: Vector2i = junction_cell - vehicle.route[segment_index]
		counts[approach] = int(counts.get(approach, 0)) + 1
	return counts

func _update_junction_controllers(delta: float) -> void:
	var junctions: Dictionary = {}
	for vehicle in _active_vehicles:
		if not is_instance_valid(vehicle) or vehicle.route.is_empty():
			continue
		var segment_index := clampi(vehicle._segment_index, 0, vehicle.route.size() - 1)
		if segment_index + 1 >= vehicle.route.size():
			continue
		var target: Vector2i = vehicle.route[segment_index + 1]
		if is_junction_cell(target):
			junctions[target] = true
	for junction_cell in junctions.keys():
		var counts := _junction_queue_counts(junction_cell)
		var state: Dictionary = _junction_signal_states.get(junction_cell, {})
		if state.is_empty():
			var initial_approach := _select_junction_approach(counts, {})
			var initial_stage := "green" if initial_approach != Vector2i.ZERO else "all_red"
			state = {"approach": initial_approach, "stage": initial_stage, "elapsed": 0.0, "green_duration": clampf(JUNCTION_MIN_GREEN_SECONDS + float(counts.get(initial_approach, 0)), JUNCTION_MIN_GREEN_SECONDS, JUNCTION_MAX_GREEN_SECONDS), "waiting": {}}
		var waiting: Dictionary = state.get("waiting", {})
		for approach in counts.keys():
			waiting[approach] = float(waiting.get(approach, 0.0)) + delta
		for approach in waiting.keys():
			if not counts.has(approach):
				waiting[approach] = 0.0
		state["waiting"] = waiting
		state["elapsed"] = float(state.get("elapsed", 0.0)) + delta
		var stage := str(state.get("stage", "green"))
		if stage == "green":
			var active_approach: Vector2i = state.get("approach", Vector2i.ZERO)
			var competing_queue := false
			for approach in counts.keys():
				if approach != active_approach and int(counts[approach]) > 0:
					competing_queue = true
					break
			if (int(counts.get(active_approach, 0)) == 0 and competing_queue) or float(state["elapsed"]) >= float(state["green_duration"]):
				state["stage"] = "yellow"
				state["elapsed"] = 0.0
		elif stage == "yellow" and float(state["elapsed"]) >= JUNCTION_YELLOW_SECONDS:
			state["stage"] = "all_red"
			state["elapsed"] = 0.0
		elif stage == "all_red" and float(state["elapsed"]) >= JUNCTION_ALL_RED_SECONDS:
			var next_approach := _select_junction_approach(counts, waiting)
			state["approach"] = next_approach
			state["stage"] = "green" if next_approach != Vector2i.ZERO else "all_red"
			state["elapsed"] = 0.0
			state["green_duration"] = clampf(JUNCTION_MIN_GREEN_SECONDS + float(counts.get(next_approach, 0)), JUNCTION_MIN_GREEN_SECONDS, JUNCTION_MAX_GREEN_SECONDS)
			if next_approach != Vector2i.ZERO:
				waiting[next_approach] = 0.0
			state["waiting"] = waiting
		_junction_signal_states[junction_cell] = state
	for junction_cell in _junction_signal_states.keys():
		# Keep the active phase while a vehicle still owns a movement reservation.
		# Otherwise a fresh queue could initialize a second green before the
		# vehicle already inside the junction has cleared the conflict area.
		if not junctions.has(junction_cell) and not _junction_reservations.has(junction_cell):
			_junction_signal_states.erase(junction_cell)

func _movement_segment(from_cell: Vector2i, junction_cell: Vector2i, to_cell: Vector2i) -> Array[Vector2]:
	# Approximate the swept centre-line of a vehicle using a sampled quadratic
	# Bezier curve. A single straight chord misses the wider swept path of turns.
	var incoming := junction_cell - from_cell
	var outgoing := to_cell - junction_cell
	var incoming_right := Vector2(-float(incoming.y), float(incoming.x)).normalized()
	var outgoing_right := Vector2(-float(outgoing.y), float(outgoing.x)).normalized()
	var start := -Vector2(float(incoming.x), float(incoming.y)) * 1.8 + incoming_right * LANE_CENTER_OFFSET
	var finish := Vector2(float(outgoing.x), float(outgoing.y)) * 1.8 + outgoing_right * LANE_CENTER_OFFSET
	var control := Vector2.ZERO
	var points: Array[Vector2] = []
	for sample_index in range(JUNCTION_MOVEMENT_CURVE_SAMPLES + 1):
		var t := float(sample_index) / float(JUNCTION_MOVEMENT_CURVE_SAMPLES)
		var inverse_t := 1.0 - t
		points.append(inverse_t * inverse_t * start + 2.0 * inverse_t * t * control + t * t * finish)
	return points

func _cross_2d(a: Vector2, b: Vector2) -> float:
	return a.x * b.y - a.y * b.x

func _segments_intersect(a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> bool:
	var ab := b - a
	var cd := d - c
	var denominator := _cross_2d(ab, cd)
	if absf(denominator) <= 0.0001:
		return false
	var offset := c - a
	var t := _cross_2d(offset, cd) / denominator
	var u := _cross_2d(offset, ab) / denominator
	return t >= 0.0 and t <= 1.0 and u >= 0.0 and u <= 1.0

func _junction_movements_conflict(from_a: Vector2i, to_a: Vector2i, from_b: Vector2i, to_b: Vector2i, junction_cell: Vector2i) -> bool:
	if from_a == from_b or to_a == to_b:
		return true
	var path_a := _movement_segment(from_a, junction_cell, to_a)
	var path_b := _movement_segment(from_b, junction_cell, to_b)
	for index_a in range(path_a.size() - 1):
		for index_b in range(path_b.size() - 1):
			if _segments_intersect(path_a[index_a], path_a[index_a + 1], path_b[index_b], path_b[index_b + 1]):
				return true
	return false

func _is_junction_exit_clear(vehicle: TrafficVehicle, junction_cell: Vector2i, exit_cell: Vector2i) -> bool:
	var road_system = _get_road_system()
	if not road_system or vehicle.route.is_empty():
		return false
	var segment_index := clampi(vehicle._segment_index, 0, vehicle.route.size() - 1)
	if segment_index + 2 >= vehicle.route.size() or vehicle.route[segment_index + 2] != exit_cell:
		return false
	var connected_roads: Dictionary = road_system.get_gateway_connected_roads()
	var clearance_cells: Array[Vector2i] = []
	for offset in range(JUNCTION_EXIT_CLEARANCE_CELLS):
		var route_index := segment_index + 2 + offset
		if route_index >= vehicle.route.size():
			break
		var cell: Vector2i = vehicle.route[route_index]
		if _blocked_road_cells.has(cell) or not connected_roads.has(cell):
			return false
		clearance_cells.append(cell)
	if clearance_cells.is_empty():
		return false
	for other in _active_vehicles:
		if not is_instance_valid(other) or other == vehicle or other.route.is_empty():
			continue
		var other_index := clampi(other._segment_index, 0, other.route.size() - 1)
		var occupied_cell: Vector2i = other.route[other_index]
		for clearance_cell in clearance_cells:
			if occupied_cell == clearance_cell:
				return false
			if other_index + 1 < other.route.size() and other.route[other_index + 1] == clearance_cell:
				return false
	return true

func _approach_has_right_of_way(approach: Vector2i, counts: Dictionary) -> bool:
	# Right-hand traffic: an approach yields when a queued vehicle is entering
	# from its right. The maximum-wait override below prevents starvation.
	var right_approach := Vector2i(approach.y, -approach.x)
	return counts.has(right_approach) and int(counts[right_approach]) > 0

func _select_junction_approach(counts: Dictionary, waiting: Dictionary) -> Vector2i:
	var selected := Vector2i.ZERO
	var best_wait := -1.0
	var best_queue := -1
	var found_non_yielding := false
	for approach in counts.keys():
		var wait_time := float(waiting.get(approach, 0.0))
		var may_proceed := not _approach_has_right_of_way(approach, counts) or wait_time >= JUNCTION_RIGHT_OF_WAY_MAX_WAIT_SECONDS
		if not may_proceed:
			continue
		found_non_yielding = true
		var queue_size := int(counts[approach])
		if wait_time > best_wait or (is_equal_approx(wait_time, best_wait) and queue_size > best_queue):
			selected = approach
			best_wait = wait_time
			best_queue = queue_size
	# If every queued approach must yield, keep the junction all-red until
	# at least one approach reaches the bounded-wait override.
	return selected if found_non_yielding else Vector2i.ZERO

func request_junction_entry(vehicle: TrafficVehicle, junction_cell: Vector2i, from_cell: Vector2i = Vector2i.ZERO) -> bool:
	if not is_instance_valid(vehicle):
		return false
	if not is_junction_cell(junction_cell):
		return true
	if vehicle.route.is_empty():
		return false
	var segment_index := clampi(vehicle._segment_index, 0, vehicle.route.size() - 1)
	if segment_index + 2 >= vehicle.route.size():
		return false
	if vehicle.route[segment_index] != from_cell or vehicle.route[segment_index + 1] != junction_cell:
		return false
	var approach := junction_cell - from_cell
	var outgoing_cell: Vector2i = vehicle.route[segment_index + 2]
	var vehicle_id := vehicle.get_instance_id()
	var movements: Dictionary = _junction_reservations.get(junction_cell, {})
	# Once admitted, a vehicle must be allowed to clear the junction even if
	# the signal changes to yellow/all-red while it is traversing the conflict area.
	if movements.has(vehicle_id):
		var existing: Dictionary = movements[vehicle_id]
		return existing.get("from") == from_cell and existing.get("to") == outgoing_cell
	var state: Dictionary = _junction_signal_states.get(junction_cell, {})
	# The controller is the only authority that can grant a new green phase.
	# Missing state is not permission to enter.
	if state.is_empty():
		return false
	if str(state.get("stage", "green")) != "green" or state.get("approach", Vector2i.ZERO) != approach:
		return false
	if not _is_junction_exit_clear(vehicle, junction_cell, outgoing_cell):
		return false
	for reserved_id in movements.keys():
		if int(reserved_id) == vehicle_id:
			continue
		var reservation: Dictionary = movements[reserved_id]
		var reserved_from: Vector2i = reservation["from"]
		var reserved_to: Vector2i = reservation["to"]
		if _junction_movements_conflict(from_cell, outgoing_cell, reserved_from, reserved_to, junction_cell):
			return false
	movements[vehicle_id] = {"from": from_cell, "to": outgoing_cell}
	_junction_reservations[junction_cell] = movements
	return true

func release_junction_entry(vehicle: TrafficVehicle, junction_cell: Vector2i) -> void:
	if not is_instance_valid(vehicle):
		return
	var movements: Dictionary = _junction_reservations.get(junction_cell, {})
	movements.erase(vehicle.get_instance_id())
	if movements.is_empty():
		_junction_reservations.erase(junction_cell)
	else:
		_junction_reservations[junction_cell] = movements

func release_all_junction_entries(vehicle: TrafficVehicle) -> void:
	if not is_instance_valid(vehicle):
		return
	var vehicle_id := vehicle.get_instance_id()
	for junction_cell in _junction_reservations.keys():
		var movements: Dictionary = _junction_reservations[junction_cell]
		movements.erase(vehicle_id)
		if movements.is_empty():
			_junction_reservations.erase(junction_cell)
		else:
			_junction_reservations[junction_cell] = movements

func _is_city_traffic_segment(vehicle: TrafficVehicle) -> bool:
	if not is_instance_valid(vehicle):
		return false
	if vehicle.vehicle_kind == "civilian":
		return true
	if vehicle.route.is_empty():
		return false
	if vehicle.vehicle_kind != "highway":
		return false
	var index := clampi(vehicle._segment_index, 0, vehicle.route.size() - 1)
	if index + 1 >= vehicle.route.size():
		return false
	var from_cell: Vector2i = vehicle.route[index]
	var to_cell: Vector2i = vehicle.route[index + 1]
	var on_motorway := from_cell.x == HIGHWAY_GRID_X or to_cell.x == HIGHWAY_GRID_X
	var on_gateway_connector := from_cell.y == -1 and to_cell.y == -1 and from_cell.x >= HIGHWAY_GRID_X and from_cell.x <= -23 and to_cell.x >= HIGHWAY_GRID_X and to_cell.x <= -23
	return not on_motorway and not on_gateway_connector

func _vehicle_world_position(vehicle: TrafficVehicle) -> Vector3:
	# Production vehicles are parented under the world, while isolated traffic
	# probes in headless gameplay tests may be detached. Reading global_position
	# on a detached Node3D emits get_global_transform errors; local position is
	# the correct world-space fallback for these root-level fixtures.
	return vehicle.global_position if vehicle.is_inside_tree() else vehicle.position

func _city_longitudinal_gap(vehicle: TrafficVehicle, other: TrafficVehicle) -> float:
	var forward := Vector3(float(vehicle.lane_direction.x), 0.0, float(vehicle.lane_direction.y)).normalized()
	return (_vehicle_world_position(other) - _vehicle_world_position(vehicle)).dot(forward)

func _city_lanes_match(vehicle: TrafficVehicle, other: TrafficVehicle) -> bool:
	var forward := Vector3(float(vehicle.lane_direction.x), 0.0, float(vehicle.lane_direction.y)).normalized()
	var right := Vector3(-forward.z, 0.0, forward.x)
	var lateral_separation := absf((_vehicle_world_position(other) - _vehicle_world_position(vehicle)).dot(right))
	return lateral_separation < 0.95

func _find_city_leader(vehicle: TrafficVehicle, passing_lane: bool) -> Dictionary:
	var nearest: TrafficVehicle = null
	var nearest_gap := INF
	for other in _active_vehicles:
		if not is_instance_valid(other) or other == vehicle or not _is_city_traffic_segment(other):
			continue
		if other.lane_direction != vehicle.lane_direction or other.city_overtake_active != passing_lane or not _city_lanes_match(vehicle, other):
			continue
		var gap := _city_longitudinal_gap(vehicle, other)
		if gap > 0.0 and gap < nearest_gap:
			nearest_gap = gap
			nearest = other
	return {"vehicle": nearest, "gap": nearest_gap}

func _can_overtake_on_right(vehicle: TrafficVehicle, leader: TrafficVehicle) -> bool:
	# The active 7.4 m legacy/local cross-section has one lane per direction.
	# Do not invent a passing lane inside that width; wider classes opt in later.
	if not RoadProfiles.LEGACY_SUPPORTS_OVERTAKING:
		return false
	if not is_instance_valid(vehicle) or not is_instance_valid(leader) or not _is_city_traffic_segment(vehicle):
		return false
	if vehicle.lane_direction == Vector2i.ZERO or vehicle.city_overtake_active:
		return false
	if vehicle.route.is_empty() or vehicle._segment_index + 1 >= vehicle.route.size() or leader.current_speed < 0.0:
		return false
	var current_segment_speed := get_speed_for_segment(vehicle.route[vehicle._segment_index], vehicle.route[vehicle._segment_index + 1], vehicle.vehicle_kind)
	if leader.current_speed >= current_segment_speed - 0.5:
		return false
	# Never initiate a lane change immediately before a junction or turn.
	var segment_index := clampi(vehicle._segment_index, 0, vehicle.route.size() - 1)
	for look_ahead in range(1, 3):
		var route_index := segment_index + look_ahead
		if route_index < vehicle.route.size() and is_junction_cell(vehicle.route[route_index]):
			return false
		if route_index + 1 < vehicle.route.size():
			var next_direction: Vector2i = vehicle.route[route_index + 1] - vehicle.route[route_index]
			if next_direction != vehicle.lane_direction:
				return false
	# The driver's right-hand passing lane must have clear space ahead and behind.
	for other in _active_vehicles:
		if not is_instance_valid(other) or other == vehicle or not _is_city_traffic_segment(other):
			continue
		if other.lane_direction == vehicle.lane_direction and other.city_overtake_active:
			var same_direction_gap := _city_longitudinal_gap(vehicle, other)
			if same_direction_gap > -4.0 and same_direction_gap < 12.0:
				return false
	# The passing lane is physically inside this direction's carriageway;
	# only same-direction vehicles occupying that lane can block the manoeuvre.
	return true

func _has_passing_lane_conflict(vehicle: TrafficVehicle) -> bool:
	if not is_instance_valid(vehicle):
		return true
	for other in _active_vehicles:
		if not is_instance_valid(other) or other == vehicle or not _is_city_traffic_segment(other):
			continue
		if other.lane_direction != vehicle.lane_direction or not other.city_overtake_active:
			continue
		var gap := _city_longitudinal_gap(vehicle, other)
		if gap > -3.0 and gap < 5.0:
			return true
	return false

func _city_lane_change_clear(vehicle: TrafficVehicle, target_passing_lane: bool, rear_clearance: float, front_clearance: float) -> bool:
	for other in _active_vehicles:
		if not is_instance_valid(other) or other == vehicle or not _is_city_traffic_segment(other):
			continue
		if other.lane_direction != vehicle.lane_direction or other.city_overtake_active != target_passing_lane:
			continue
		var gap := _city_longitudinal_gap(vehicle, other)
		if gap > -rear_clearance and gap < front_clearance:
			return false
	return true

func _update_city_overtake_state(vehicle: TrafficVehicle) -> void:
	if not is_instance_valid(vehicle):
		return
	if not _is_city_traffic_segment(vehicle):
		vehicle.city_overtake_active = false
		vehicle.city_overtake_abort = false
		vehicle.city_overtake_target_id = 0
		return
	if vehicle.city_overtake_active:
		var return_lane_clear := _city_lane_change_clear(vehicle, false, 3.0, 5.0)
		var passing_lane_conflict := _has_passing_lane_conflict(vehicle)
		if passing_lane_conflict:
			vehicle.city_overtake_abort = true
		if vehicle.city_overtake_abort and return_lane_clear:
			vehicle.city_overtake_active = false
			vehicle.city_overtake_abort = false
			vehicle.city_overtake_target_id = 0
			return
		var passing_lane_leader := _find_city_leader(vehicle, true)
		var target := instance_from_id(vehicle.city_overtake_target_id) as TrafficVehicle
		var passed_target := not is_instance_valid(target)
		if is_instance_valid(target):
			passed_target = target.lane_direction == vehicle.lane_direction and _city_longitudinal_gap(vehicle, target) <= -OVERTAKE_CLEAR_GAP
		if not vehicle.city_overtake_abort and passed_target and passing_lane_leader["vehicle"] == null and return_lane_clear:
			vehicle.city_overtake_active = false
			vehicle.city_overtake_target_id = 0
			vehicle.city_overtake_abort = false
	else:
		vehicle.city_overtake_abort = false
		var leader_info := _find_city_leader(vehicle, false)
		var leader := leader_info["vehicle"] as TrafficVehicle
		var gap := float(leader_info["gap"])
		if is_instance_valid(leader) and gap >= OVERTAKE_START_GAP and gap <= OVERTAKE_MAX_START_GAP and _can_overtake_on_right(vehicle, leader):
			vehicle.city_overtake_active = true
			vehicle.city_overtake_abort = false
			vehicle.city_overtake_target_id = leader.get_instance_id()

func get_safe_vehicle_speed(vehicle: TrafficVehicle, desired_speed: float) -> float:
	if not is_instance_valid(vehicle):
		return 0.0
	_update_city_overtake_state(vehicle)
	# If another same-direction vehicle enters the passing lane, abort the pass.
	# Hold until the original lane has enough front/rear clearance for a safe return.
	if vehicle.city_overtake_active and vehicle.city_overtake_abort:
		return 0.0
	var nearest_gap := INF
	var nearest_required_gap := MIN_FOLLOWING_GAP
	var nearest_safe_gap := SAFE_FOLLOWING_GAP
	for other in _active_vehicles:
		if not is_instance_valid(other) or other == vehicle:
			continue
		var gap := INF
		if _is_city_traffic_segment(vehicle) and _is_city_traffic_segment(other):
			if other.lane_direction != vehicle.lane_direction or other.city_overtake_active != vehicle.city_overtake_active or not _city_lanes_match(vehicle, other):
				continue
			gap = _city_longitudinal_gap(vehicle, other)
		else:
			if other.route_key != vehicle.route_key or other.lane_direction != vehicle.lane_direction or _get_active_lane_index(other) != _get_active_lane_index(vehicle):
				continue
			gap = other.route_distance - vehicle.route_distance
		if gap > 0.0 and gap < nearest_gap:
			nearest_gap = gap
			if vehicle.motorway_only and other.motorway_only:
				nearest_required_gap = maxf(MIN_FOLLOWING_GAP, (vehicle.vehicle_length + other.vehicle_length) * 0.5 + 3.0)
				nearest_safe_gap = nearest_required_gap + 6.0
	if nearest_gap <= nearest_required_gap:
		return 0.0
	if nearest_gap < nearest_safe_gap:
		return desired_speed * clampf((nearest_gap - nearest_required_gap) / maxf(0.001, nearest_safe_gap - nearest_required_gap), 0.0, 1.0)
	if vehicle.congestion_release_active:
		return CONGESTION_CRAWL_SPEED
	var forward := Vector3(float(vehicle.lane_direction.x), 0.0, float(vehicle.lane_direction.y))
	for other in _active_vehicles:
		if not is_instance_valid(other) or other == vehicle:
			continue
		var offset := _vehicle_world_position(other) - _vehicle_world_position(vehicle)
		var ahead := offset.dot(forward)
		if ahead > 0.0 and ahead < 1.8 and Vector2(offset.x, offset.z).length() < 1.8:
			return 0.0
	return desired_speed

func recalculate_from_roads() -> void:
	traffic_demand = ceili(float(maxi(0, GameManager.population)) / float(RESIDENTS_PER_TRAFFIC_UNIT))
	road_capacity = 0
	var road_system = _get_road_system()
	var connected_roads: Dictionary = {}
	if road_system:
		connected_roads = road_system.get_gateway_connected_roads()
		for cell in connected_roads.keys():
			var road_cell: Vector2i = cell
			if _blocked_road_cells.has(road_cell):
				continue
			var lane_count: int = road_system.get_road_level(road_cell) * 2
			road_capacity += lane_count * TRAFFIC_UNITS_PER_LANE
	_validate_active_vehicle_routes(connected_roads)
	if traffic_demand <= 0:
		congestion_ratio = 0.0
	elif road_capacity <= 0:
		congestion_ratio = 2.0
	else:
		congestion_ratio = float(traffic_demand) / float(road_capacity)
	traffic_changed.emit(traffic_demand, road_capacity, congestion_ratio)

func build_gateway_round_trip_route() -> Array[Vector2i]:
	var road_system = _get_road_system()
	if not road_system:
		return []
	return _build_round_trip_route_from(road_system.GATEWAY_ROAD_CELL)

func get_road_cell_vehicle_load(grid_cell: Vector2i) -> int:
	var load := 0
	for vehicle in _active_vehicles:
		if not is_instance_valid(vehicle):
			continue
		if vehicle.route.is_empty():
			continue
		var segment_index := clampi(int(vehicle.get("_segment_index")), 0, vehicle.route.size() - 1)
		if vehicle.route[segment_index] == grid_cell:
			load += 1
		elif segment_index + 1 < vehicle.route.size() and vehicle.route[segment_index + 1] == grid_cell:
			load += 1
	return load

func get_road_cell_travel_cost(grid_cell: Vector2i) -> float:
	var road_system = _get_road_system()
	if not road_system or not road_system.has_road(grid_cell) or _blocked_road_cells.has(grid_cell):
		return INF
	var road_level: int = int(road_system.get_road_level(grid_cell))
	var capacity_discount := 1.0 / (1.0 + 0.18 * float(maxi(0, road_level - 1)))
	var congestion_penalty := float(get_road_cell_vehicle_load(grid_cell)) * 2.0
	var junction_penalty := 0.25 if is_junction_cell(grid_cell) else 0.0
	return capacity_discount + congestion_penalty + junction_penalty

func build_route_between(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var road_system = _get_road_system()
	if not road_system:
		return []
	var connected_roads: Dictionary = road_system.get_gateway_connected_roads()
	return _build_low_cost_route(start, goal, connected_roads)

func _build_low_cost_route(start: Vector2i, goal: Vector2i, connected_roads: Dictionary) -> Array[Vector2i]:
	if not connected_roads.has(start) or not connected_roads.has(goal) or _blocked_road_cells.has(start) or _blocked_road_cells.has(goal):
		return []
	var distances: Dictionary = {start: 0.0}
	var parents: Dictionary = {start: start}
	var open_cells: Array[Vector2i] = [start]
	var visited: Dictionary = {}
	while not open_cells.is_empty():
		var best_index := 0
		var best_cost := INF
		for index in range(open_cells.size()):
			var candidate: Vector2i = open_cells[index]
			var candidate_cost := float(distances.get(candidate, INF))
			if candidate_cost < best_cost:
				best_cost = candidate_cost
				best_index = index
		var current: Vector2i = open_cells.pop_at(best_index)
		if visited.has(current):
			continue
		visited[current] = true
		if current == goal:
			break
		for direction in CARDINAL_DIRECTIONS:
			var neighbour: Vector2i = current + direction
			if not connected_roads.has(neighbour) or _blocked_road_cells.has(neighbour) or visited.has(neighbour):
				continue
			var next_cost := best_cost + get_road_cell_travel_cost(neighbour)
			if next_cost < float(distances.get(neighbour, INF)):
				distances[neighbour] = next_cost
				parents[neighbour] = current
				if not open_cells.has(neighbour):
					open_cells.append(neighbour)
	if not parents.has(goal):
		return []
	var route: Array[Vector2i] = []
	var cursor := goal
	while cursor != start:
		route.push_front(cursor)
		if not parents.has(cursor):
			return []
		cursor = parents[cursor]
	route.push_front(start)
	return route

func _build_round_trip_route_from(start: Vector2i) -> Array[Vector2i]:
	var road_system = _get_road_system()
	if not road_system:
		return []
	var connected_roads: Dictionary = road_system.get_gateway_connected_roads()
	if not connected_roads.has(start) or _blocked_road_cells.has(start):
		return []
	var queue: Array[Vector2i] = [start]
	var hop_distances: Dictionary = {start: 0}
	var cursor_index := 0
	var farthest_hops := 0
	var farthest_cells: Array[Vector2i] = []
	while cursor_index < queue.size():
		var current: Vector2i = queue[cursor_index]
		cursor_index += 1
		var current_hops := int(hop_distances[current])
		if current_hops > farthest_hops:
			farthest_hops = current_hops
			farthest_cells.clear()
		if current_hops == farthest_hops and current != start:
			farthest_cells.append(current)
		for direction in CARDINAL_DIRECTIONS:
			var neighbour: Vector2i = current + direction
			if connected_roads.has(neighbour) and not _blocked_road_cells.has(neighbour) and not hop_distances.has(neighbour):
				hop_distances[neighbour] = current_hops + 1
				queue.append(neighbour)
	if farthest_cells.is_empty():
		return []
	var destination_index := posmod(_route_destination_cursor, farthest_cells.size())
	_route_destination_cursor += 1
	var destination: Vector2i = farthest_cells[destination_index]
	var outbound := _build_low_cost_route(start, destination, connected_roads)
	if outbound.size() < 2:
		return []
	var round_trip: Array[Vector2i] = outbound.duplicate()
	for index in range(outbound.size() - 2, -1, -1):
		round_trip.append(outbound[index])
	return round_trip
func _node_world_position(node: Node3D) -> Vector3:
	# Test fixtures may be queried before they are attached to the live scene.
	# Node3D.global_position reads get_global_transform() and emits an engine
	# error for detached nodes; root-level fixtures use their local position.
	return node.global_position if node.is_inside_tree() else node.position

func _get_station_access_road(station: Node3D) -> Vector2i:
	var road_system = _get_road_system()
	if not road_system or not is_instance_valid(station):
		return Vector2i(2147483647, 2147483647)
	var definition: Dictionary = station.get("definition")
	var size: Vector2i = definition.get("size", Vector2i.ONE)
	var origin_variant: Variant = station.get("world_footprint_origin")
	var footprint_origin := Vector2.ZERO
	if origin_variant is Vector2 and origin_variant.is_finite():
		footprint_origin = origin_variant
	else:
		var anchor: Vector2i = station.get("grid_pos")
		footprint_origin = Vector2(float(anchor.x) * BuildManager.GRID_SIZE, float(anchor.y) * BuildManager.GRID_SIZE)
	# Buildings can be placed at sub-grid world coordinates. Derive frontage
	# from the exact footprint edges, not the coarse legacy grid anchor.
	var candidates: Array[Vector2i] = []
	for probe in PlacementGeometry.access_probes_at_world(footprint_origin, size):
		var cell: Vector2i = probe["cell"]
		if not candidates.has(cell):
			candidates.append(cell)
	var footprint_center := Vector3(
		footprint_origin.x + float(size.x) * BuildManager.GRID_SIZE * 0.5,
		_node_world_position(station).y,
		footprint_origin.y + float(size.y) * BuildManager.GRID_SIZE * 0.5
	)
	var best := Vector2i(2147483647, 2147483647)
	var best_distance := INF
	for cell in candidates:
		if not road_system.is_road_connected_to_gateway(cell):
			continue
		var distance := BuildManager.grid_to_world(cell).distance_squared_to(footprint_center)
		if distance < best_distance:
			best_distance = distance
			best = cell
	return best

func build_station_patrol_route(station: Node3D) -> Array[Vector2i]:
	if not is_instance_valid(station) or str(station.get("status")) != "completed":
		return []
	var definition: Dictionary = station.get("definition")
	if str(definition.get("service_group", "")) not in ["police", "fire"]:
		return []
	var start := _get_station_access_road(station)
	if start.x == 2147483647:
		return []
	return _build_round_trip_route_from(start)

func _station_exit_position(station: Node3D, road_cell: Vector2i) -> Vector3:
	var road_position := BuildManager.grid_to_world(road_cell)
	var station_position := _node_world_position(station)
	var direction := Vector3(road_position.x - station_position.x, 0.0, road_position.z - station_position.z)
	if direction.length_squared() < 0.001:
		direction = Vector3.FORWARD
	direction = direction.normalized()
	var definition: Dictionary = station.get("definition")
	var size: Vector2i = definition.get("size", Vector2i.ONE)
	var origin_variant: Variant = station.get("world_footprint_origin")
	var footprint_center := station_position
	if origin_variant is Vector2 and origin_variant.is_finite():
		footprint_center.x = origin_variant.x + float(size.x) * BuildManager.GRID_SIZE * 0.5
		footprint_center.z = origin_variant.y + float(size.y) * BuildManager.GRID_SIZE * 0.5
	var half_width := float(size.x) * BuildManager.GRID_SIZE * 0.5
	var half_depth := float(size.y) * BuildManager.GRID_SIZE * 0.5
	var x_edge_distance := half_width / absf(direction.x) if absf(direction.x) > 0.001 else INF
	var z_edge_distance := half_depth / absf(direction.z) if absf(direction.z) > 0.001 else INF
	var edge_distance := minf(x_edge_distance, z_edge_distance)
	return footprint_center + direction * (edge_distance + 0.15) + Vector3.UP * 0.05

func spawn_residential_vehicle_now() -> TrafficVehicle:
	if _active_public_vehicle_count() >= _get_public_vehicle_limit():
		return null
	var world := _get_world_parent()
	var road_system = _get_road_system()
	if not world or not road_system:
		return null
	var homes: Array[Node3D] = []
	for building_value in BuildManager.buildings.values():
		if not is_instance_valid(building_value):
			continue
		var home := building_value as Node3D
		if home == null or str(home.get("status")) != "completed":
			continue
		var definition: Dictionary = home.get("definition")
		if str(definition.get("category", "")) != "residential":
			continue
		var home_id := str(home.get("building_id"))
		var already_departed := false
		for active in _active_vehicles:
			if is_instance_valid(active) and active.origin_building_id == home_id:
				already_departed = true
				break
		if not already_departed:
			homes.append(home)
	if homes.is_empty():
		return null
	homes.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return str(a.get("building_id")) < str(b.get("building_id"))
	)
	var home := homes[posmod(_residential_home_cursor, homes.size())]
	_residential_home_cursor += 1
	var start := _get_station_access_road(home)
	if start.x == 2147483647 or not road_system.is_road_connected_to_gateway(start):
		return null
	var route := _build_round_trip_route_from(start)
	if route.size() < 2:
		return null
	var vehicle := TrafficVehicle.new()
	vehicle.route = route
	vehicle.vehicle_kind = "civilian"
	vehicle.origin_building_id = str(home.get("building_id"))
	vehicle.lane_offset = LANE_CENTER_OFFSET
	vehicle.speed = VEHICLE_BASE_SPEED
	vehicle.route_key = "residential:%s:%s" % [vehicle.origin_building_id, _route_key(route)]
	vehicle.initial_position = _station_exit_position(home, start)
	vehicle.use_initial_position = true
	vehicle.route_distance = -vehicle.initial_position.distance_to(vehicle._lane_position(route[0], route[1] - route[0]))
	vehicle.world_route_centers[route.size() - 1] = vehicle.initial_position
	vehicle.world_route_lane_offsets[route.size() - 1] = 0.0
	vehicle.route_completed.connect(_on_vehicle_route_completed)
	world.add_child(vehicle)
	_active_vehicles.append(vehicle)
	return vehicle
func spawn_vehicle_now() -> TrafficVehicle:
	if _active_public_vehicle_count() >= _get_public_vehicle_limit():
		return null
	var route := build_gateway_round_trip_route()
	if route.size() < 2:
		return null
	var world := _get_world_parent()
	if not world:
		return null
	var vehicle := TrafficVehicle.new()
	vehicle.route = route
	vehicle.vehicle_kind = "civilian"
	vehicle.lane_offset = LANE_CENTER_OFFSET
	vehicle.speed = VEHICLE_BASE_SPEED
	vehicle.route_key = _route_key(route)
	vehicle.lane_index = 0
	vehicle.route_completed.connect(_on_vehicle_route_completed)
	world.add_child(vehicle)
	_active_vehicles.append(vehicle)
	_active_vehicle = vehicle
	return vehicle

func build_highway_route(northbound: bool) -> Array[Vector2i]:
	var route: Array[Vector2i] = []
	var first_z := HIGHWAY_MAX_GRID_Z if northbound else HIGHWAY_MIN_GRID_Z
	var last_z := HIGHWAY_MIN_GRID_Z if northbound else HIGHWAY_MAX_GRID_Z
	var step := -1 if northbound else 1
	for z in range(first_z, last_z + step, step):
		route.append(Vector2i(HIGHWAY_GRID_X, z))
	return route

func build_highway_city_round_trip_route(northbound: bool) -> Array[Vector2i]:
	var road_system = _get_road_system()
	if not road_system:
		return []
	var city_route := build_gateway_round_trip_route()
	if city_route.size() < 2:
		return []
	# There is exactly one highway access: the straight two-way Gateway road.
	# Vehicles approach on the motorway, cross at grade, circulate in the city,
	# then return through the same opening. No auxiliary ramp or second exit.
	var outer_z := HIGHWAY_MAX_GRID_Z
	var gateway: Vector2i = Vector2i(road_system.GATEWAY_ROAD_CELL)
	var route: Array[Vector2i] = []
	for z in range(outer_z, -1, -1):
		route.append(Vector2i(HIGHWAY_GRID_X, z))
	for x in range(HIGHWAY_GRID_X + 1, gateway.x + 1):
		route.append(Vector2i(x, gateway.y))
	for index in range(1, city_route.size()):
		route.append(city_route[index])
	for x in range(gateway.x - 1, HIGHWAY_GRID_X - 1, -1):
		route.append(Vector2i(x, gateway.y))
	for z in range(-2, outer_z + 1):
		route.append(Vector2i(HIGHWAY_GRID_X, z))
	if northbound:
		route.reverse()
	return route

func _configure_highway_vehicle_world_route(vehicle: TrafficVehicle, route: Array[Vector2i], _northbound: bool) -> void:
	if not is_instance_valid(vehicle) or route.size() < 2:
		return
	var lane_offset := HIGHWAY_LANE_OFFSETS[clampi(vehicle.lane_index, 0, HIGHWAY_LANE_OFFSETS.size() - 1)]
	var gateway_center := GatewayConnectorScript.get_gateway_center()
	var highway_crossing_center := Vector3(GatewayConnectorScript.HIGHWAY_APPROACH_X, 0.18, gateway_center.z)
	var gateway_cell: Vector2i = GatewayConnectorScript.GATEWAY_ROAD_CELL
	var first_gateway_index := -1
	var last_gateway_index := -1
	for index in range(route.size()):
		if route[index] == gateway_cell:
			if first_gateway_index < 0:
				first_gateway_index = index
			last_gateway_index = index
	if first_gateway_index < 0 or last_gateway_index <= first_gateway_index:
		push_warning("[TrafficManager] Highway route does not contain a complete Gateway round trip.")
		return
	for route_index in range(route.size()):
		var cell: Vector2i = route[route_index]
		if cell.x == HIGHWAY_GRID_X and cell.y != -1:
			vehicle.world_route_centers[route_index] = Vector3(HIGHWAY_WORLD_X, vehicle.ground_height, float(cell.y) * 2.0 + 1.0)
			vehicle.world_route_lane_offsets[route_index] = lane_offset
		elif cell.y == -1 and cell.x >= HIGHWAY_GRID_X and cell.x <= -23:
			var progress := inverse_lerp(float(HIGHWAY_GRID_X), -23.0, float(cell.x))
			vehicle.world_route_centers[route_index] = highway_crossing_center.lerp(gateway_center, progress)
			vehicle.world_route_lane_offsets[route_index] = 1.85 if route_index <= first_gateway_index else -1.85

func spawn_motorway_flow_vehicle_now() -> TrafficVehicle:
	if _active_motorway_flow_count() >= MAX_MOTORWAY_FLOW_VEHICLES:
		return null
	var world := _get_world_parent()
	if not world:
		return null
	var spawn_index := _motorway_flow_cursor
	var northbound := posmod(spawn_index, 2) == 0
	var lane_index := posmod(int(spawn_index / 2), HIGHWAY_LANE_OFFSETS.size())
	_motorway_flow_cursor += 1
	var route := build_highway_route(northbound)
	if route.size() < 2:
		return null
	var vehicle := TrafficVehicle.new()
	vehicle.route = route
	vehicle.vehicle_kind = "highway"
	vehicle.motorway_only = true
	vehicle.ground_height = 0.15
	vehicle.speed = VEHICLE_BASE_SPEED
	vehicle.lane_index = lane_index
	vehicle.lane_offset = LANE_CENTER_OFFSET
	var direction_name := "northbound" if northbound else "southbound"
	vehicle.route_key = "coastal-highway-flow-%s-lane-%d" % [direction_name, lane_index]
	vehicle.vehicle_class = HIGHWAY_VEHICLE_CLASSES[posmod(spawn_index, HIGHWAY_VEHICLE_CLASSES.size())]
	match vehicle.vehicle_class:
		"semi_truck": vehicle.vehicle_length = 16.0
		"open_truck": vehicle.vehicle_length = 8.7
		"bus": vehicle.vehicle_length = 11.8
		"coach": vehicle.vehicle_length = 12.8
		"pickup": vehicle.vehicle_length = 5.35
		"suv": vehicle.vehicle_length = 4.85
		_: vehicle.vehicle_length = 4.45
	var paint_palette: Array[Color] = [Color("#BFC8D2"), Color("#343B45"), Color("#1769AA"), Color("#A8202C"), Color("#E8E7E1"), Color("#111820"), Color("#176B55"), Color("#A75B2A"), Color("#73808E"), Color("#D0B46C")]
	vehicle.paint_color = paint_palette[posmod(spawn_index * 3 + lane_index + (1 if northbound else 0), paint_palette.size())]
	vehicle.route_completed.connect(_on_vehicle_route_completed)
	world.add_child(vehicle)
	_active_vehicles.append(vehicle)
	return vehicle

func spawn_highway_vehicle_now() -> TrafficVehicle:
	if _active_public_vehicle_count() >= _get_public_vehicle_limit():
		return null
	var world := _get_world_parent()
	if not world:
		return null
	var northbound := posmod(_highway_direction_cursor, 2) == 0
	_highway_direction_cursor += 1
	var route := build_highway_city_round_trip_route(northbound)
	if route.size() < 2:
		return null
	var vehicle := TrafficVehicle.new()
	vehicle.route = route
	vehicle.vehicle_kind = "highway"
	vehicle.ground_height = 0.15
	vehicle.speed = VEHICLE_BASE_SPEED
	vehicle.route_key = "coastal-highway-city-northbound" if northbound else "coastal-highway-city-southbound"
	vehicle.lane_index = _highway_lane_cursor % HIGHWAY_LANE_OFFSETS.size()
	vehicle.lane_offset = LANE_CENTER_OFFSET
	_configure_highway_vehicle_world_route(vehicle, route, northbound)
	_highway_lane_cursor += 1
	vehicle.route_completed.connect(_on_vehicle_route_completed)
	world.add_child(vehicle)
	_active_vehicles.append(vehicle)
	return vehicle

func spawn_emergency_vehicle(station: Node3D) -> TrafficVehicle:
	if not is_instance_valid(station) or _active_emergency_vehicle_count() >= MAX_EMERGENCY_VEHICLES:
		return null
	var definition: Dictionary = station.get("definition")
	var service_group := str(definition.get("service_group", ""))
	var vehicle_kind := "police" if service_group == "police" else "fire"
	var start := _get_station_access_road(station)
	if start.x == 2147483647:
		return null
	var route := _build_round_trip_route_from(start)
	if route.size() < 2:
		return null
	var world := _get_world_parent()
	if not world:
		return null
	var vehicle := TrafficVehicle.new()
	vehicle.route = route
	vehicle.vehicle_kind = vehicle_kind
	vehicle.station_building_id = str(station.get("building_id"))
	vehicle.lane_offset = LANE_CENTER_OFFSET
	vehicle.initial_position = _station_exit_position(station, start)
	vehicle.use_initial_position = true
	vehicle.route_distance = -vehicle.initial_position.distance_to(vehicle._lane_position(route[0], route[1] - route[0]))
	vehicle.speed = VEHICLE_BASE_SPEED
	vehicle.route_key = _route_key(route)
	vehicle.route_completed.connect(_on_vehicle_route_completed)
	world.add_child(vehicle)
	_active_vehicles.append(vehicle)
	return vehicle

func _update_emergency_dispatch(delta: float) -> void:
	for station_value in BuildManager.buildings.values():
		# Validate the Variant before casting: removed construction sites can be
		# queued for deletion while a dispatch pass is already iterating.
		if not is_instance_valid(station_value):
			continue
		var station = station_value as Node3D
		if station == null or str(station.get("status")) != "completed":
			continue
		var definition: Dictionary = station.get("definition")
		var service_group := str(definition.get("service_group", ""))
		if service_group not in ["police", "fire"] or not BuildManager.is_building_operational(station):
			continue
		var station_id := str(station.get("building_id"))
		var elapsed := float(_station_dispatch_elapsed.get(station_id, EMERGENCY_SPAWN_INTERVAL)) + delta
		_station_dispatch_elapsed[station_id] = elapsed
		if elapsed >= EMERGENCY_SPAWN_INTERVAL and not _has_active_station_vehicle(station_id):
			if is_instance_valid(spawn_emergency_vehicle(station)):
				_station_dispatch_elapsed[station_id] = 0.0
	for station_id in _station_dispatch_elapsed.keys():
		if not BuildManager.buildings.has(station_id):
			_station_dispatch_elapsed.erase(station_id)

func _has_active_station_vehicle(station_id: String) -> bool:
	for vehicle in _active_vehicles:
		if is_instance_valid(vehicle) and vehicle.station_building_id == station_id:
			return true
	return false

func _route_key(route: Array[Vector2i]) -> String:
	var parts := PackedStringArray()
	for cell in route:
		parts.append("%d,%d" % [cell.x, cell.y])
	return "|".join(parts)

func clear_active_vehicle() -> void:
	for vehicle in _active_vehicles:
		# A completed vehicle emits route_completed before queue_free(); the
		# completion callback may leave it queued until the frame ends.
		# Never queue the same node for deletion twice during test/world cleanup.
		if is_instance_valid(vehicle) and not vehicle.is_queued_for_deletion():
			vehicle.queue_free()
	_active_vehicles.clear()
	_junction_reservations.clear()
	_blocked_road_cells.clear()
	_road_block_sources.clear()
	_active_vehicle = null
	_highway_spawn_elapsed = 0.0
	_motorway_flow_spawn_elapsed = 0.0
	_motorway_flow_cursor = 0
	_residential_spawn_elapsed = 0.0
	_residential_home_cursor = 0
	_highway_lane_cursor = 0
	_highway_direction_cursor = 0
	_emergency_elapsed = 0.0
	_junction_update_elapsed = 0.0
	_vehicle_prune_elapsed = 0.0
	_emergency_dispatch_scan_elapsed = 0.0
	_fleet_signal_elapsed = 0.0
	_last_emitted_public_count = -1
	_last_emitted_emergency_count = -1

func get_happiness_penalty() -> float:
	if congestion_ratio >= 1.5:
		return -12.0
	if congestion_ratio >= 1.0:
		return -8.0
	if congestion_ratio >= 0.8:
		return -4.0
	return 0.0

func get_congestion_percent() -> int:
	return roundi(clampf(congestion_ratio, 0.0, 2.0) * 100.0)

func _get_road_system():
	var scene := get_tree().current_scene
	return scene.get_node_or_null("World/RoadSystem") if scene else null

func _get_world_parent() -> Node3D:
	var scene := get_tree().current_scene
	if not scene:
		return null
	return scene.get_node_or_null("World") as Node3D

func set_road_cell_blocked(grid_cell: Vector2i, blocked: bool) -> bool:
	return set_road_cell_blocked_by_source(grid_cell, "manual", blocked)

func set_road_cell_blocked_by_source(grid_cell: Vector2i, source_id: String, blocked: bool) -> bool:
	var road_system = _get_road_system()
	if not road_system or not road_system.has_road(grid_cell) or grid_cell == road_system.GATEWAY_ROAD_CELL or source_id.strip_edges().is_empty():
		return false
	var was_blocked := _blocked_road_cells.has(grid_cell)
	var sources: Dictionary = _road_block_sources.get(grid_cell, {})
	if blocked:
		sources[source_id] = true
	else:
		sources.erase(source_id)
	if sources.is_empty():
		_road_block_sources.erase(grid_cell)
		_blocked_road_cells.erase(grid_cell)
	else:
		_road_block_sources[grid_cell] = sources
		_blocked_road_cells[grid_cell] = true
	if was_blocked != _blocked_road_cells.has(grid_cell):
		recalculate_from_roads()
	return true

func _nearest_connected_road(target: Vector2i, connected_roads: Dictionary) -> Vector2i:
	var nearest := Vector2i(2147483647, 2147483647)
	var best_distance := 2147483647
	for cell_value in connected_roads.keys():
		var cell: Vector2i = cell_value
		if _blocked_road_cells.has(cell):
			continue
		var distance := absi(cell.x - target.x) + absi(cell.y - target.y)
		if distance < best_distance:
			best_distance = distance
			nearest = cell
	return nearest

func _validate_active_vehicle_routes(connected_roads: Dictionary) -> void:
	_prune_vehicle_list()
	for vehicle in _active_vehicles.duplicate():
		if vehicle.vehicle_kind == "highway" or vehicle.route.size() < 2:
			continue
		var route_is_valid := true
		for cell in vehicle.route:
			if not connected_roads.has(cell) or _blocked_road_cells.has(cell):
				route_is_valid = false
				break
		if route_is_valid:
			continue
		var segment_index := clampi(vehicle._segment_index, 0, vehicle.route.size() - 1)
		var start: Vector2i = vehicle.route[segment_index]
		if not connected_roads.has(start) or _blocked_road_cells.has(start):
			start = _nearest_connected_road(start, connected_roads)
		var goal: Vector2i = vehicle.route.back()
		if not connected_roads.has(goal) or _blocked_road_cells.has(goal):
			goal = _nearest_connected_road(goal, connected_roads)
		if start.x == 2147483647 or goal.x == 2147483647:
			vehicle.queue_free()
			_active_vehicles.erase(vehicle)
			continue
		var replacement := _build_low_cost_route(start, goal, connected_roads)
		if replacement.size() >= 2:
			vehicle.replace_route(replacement)
		else:
			# No connected path remains. Retire only this unreachable trip.
			vehicle.queue_free()
			_active_vehicles.erase(vehicle)
	_prune_vehicle_list()

func _on_vehicle_route_completed() -> void:
	_prune_vehicle_list()
