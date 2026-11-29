extends Node3D
## Directional traffic simulation driven by the authoritative Road V3 interchange.
## Vehicles enter from motorway boundaries or the city access road and despawn
## at their destination; no vehicle teleports around a closed loop.

const RoadSystemV3Script = preload("res://scripts/roads_v3/RoadSystemV3.gd")
const HIGHWAY_MIN_SPEED := 18.0
const HIGHWAY_MAX_SPEED := 32.0
const HIGHWAY_LANE_SPEED := 26.0
const HIGHWAY_ACCELERATION := 1.65
const HIGHWAY_BRAKING := 3.8
const HIGHWAY_SAFE_GAP := 22.0
const HIGHWAY_FOLLOW_LOOKAHEAD := 150.0
# Start the lane change before following logic begins reducing speed at the safe-gap threshold.
const HIGHWAY_OVERTAKE_TRIGGER_GAP := 105.0
const HIGHWAY_OVERTAKE_SPEED_DELTA := 2.0
const HIGHWAY_OVERTAKE_PASS_CLEARANCE := 18.0
const HIGHWAY_REAR_SAFE_GAP := 24.0
const HIGHWAY_FRONT_SAFE_GAP := 42.0
const HIGHWAY_LANE_CHANGE_DURATION := 1.45
const HIGHWAY_LANE_CHANGE_COOLDOWN := 3.5
const INITIAL_VEHICLES_PER_LANE := 4
const VEHICLE_SPAWN_INTERVAL_MIN := 2.8
const VEHICLE_SPAWN_INTERVAL_MAX := 4.0
const VEHICLE_GROUND_Y := 0.19

var _road_system: Node
var _owned_road_system: Node
var _routes: Dictionary = {}
var _vehicles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _spawn_timer := 1.2
var _spawn_serial := 0
var _overtake_trigger_checks := 0
var _overtake_started := 0
var _overtake_rejected_speed := 0
var _overtake_rejected_zone := 0
var _overtake_rejected_gap := 0
var _overtake_eastbound_checks := 0
var _overtake_westbound_checks := 0
var _overtake_eastbound_speed_rejects := 0
var _overtake_westbound_speed_rejects := 0
var _overtake_eastbound_started := 0
var _overtake_westbound_started := 0
var _completed_lane_changes := 0
var _completed_eastbound_lane_changes := 0
var _completed_westbound_lane_changes := 0
var _completed_city_entries := 0
var _completed_city_exits := 0
var _completed_eastbound_city_entries := 0
var _completed_westbound_city_entries := 0
var _completed_eastbound_city_exits := 0
var _completed_westbound_city_exits := 0
var _completed_through_trips := 0
var _despawned_vehicles := 0
var _spawned_vehicles := 0

func configure(road_system: Node) -> void:
	_road_system = road_system

func _exit_tree() -> void:
	if is_instance_valid(_owned_road_system):
		_owned_road_system.free()
		_owned_road_system = null

func _ready() -> void:
	_rng.randomize()
	if not is_instance_valid(_road_system) or not _road_system.has_method("get_directional_traffic_routes"):
		_owned_road_system = RoadSystemV3Script.new()
		_owned_road_system.set_render_scene_nodes_enabled(false)
		if not _owned_road_system.initialize_gateway():
			push_error("[HighwayTrafficVisual] Could not initialize the Road V3 interchange for traffic.")
			return
		_road_system = _owned_road_system
	_routes = _road_system.get_directional_traffic_routes()
	if _routes.size() != 6:
		push_error("[HighwayTrafficVisual] Road V3 must provide two through routes and four directional ramp routes.")
		return
	if not _prepare_route_cache():
		push_error("[HighwayTrafficVisual] Directional route geometry failed validation.")
		return
	_build_initial_fleet()

func get_vehicle_count() -> int:
	return _vehicles.size()

func get_overtake_diagnostics() -> Dictionary:
	return {
		"trigger_checks": _overtake_trigger_checks,
		"started": _overtake_started,
		"rejected_speed": _overtake_rejected_speed,
		"rejected_zone": _overtake_rejected_zone,
		"rejected_gap": _overtake_rejected_gap,
		"eastbound_checks": _overtake_eastbound_checks,
		"westbound_checks": _overtake_westbound_checks,
		"eastbound_speed_rejects": _overtake_eastbound_speed_rejects,
		"westbound_speed_rejects": _overtake_westbound_speed_rejects,
		"eastbound_started": _overtake_eastbound_started,
		"westbound_started": _overtake_westbound_started
	}

func get_completed_lane_change_count() -> int:
	return _completed_lane_changes

func get_completed_lane_change_count_for_direction(direction: int) -> int:
	return _completed_eastbound_lane_changes if direction > 0 else _completed_westbound_lane_changes

func get_completed_city_entry_count() -> int:
	return _completed_city_entries

func get_completed_city_exit_count() -> int:
	return _completed_city_exits

func get_completed_city_entry_count_for_direction(direction: int) -> int:
	return _completed_eastbound_city_entries if direction > 0 else _completed_westbound_city_entries

func get_completed_city_exit_count_for_direction(direction: int) -> int:
	return _completed_eastbound_city_exits if direction > 0 else _completed_westbound_city_exits

func get_completed_through_trip_count() -> int:
	return _completed_through_trips

func get_despawned_vehicle_count() -> int:
	return _despawned_vehicles

func get_spawned_vehicle_count() -> int:
	return _spawned_vehicles

func get_vehicle_position(index: int) -> Vector3:
	if index < 0 or index >= _vehicles.size():
		return Vector3.ZERO
	var node := _vehicles[index].get("node") as Node3D
	return node.position if is_instance_valid(node) else Vector3.ZERO

func get_vehicle_route_id(index: int) -> String:
	if index < 0 or index >= _vehicles.size():
		return ""
	return str(_vehicles[index].get("route_id", ""))

func get_vehicle_lane(index: int) -> Dictionary:
	if index < 0 or index >= _vehicles.size():
		return {}
	var vehicle: Dictionary = _vehicles[index]
	return {
		"direction": int(vehicle["direction"]),
		"lane_offset": float(vehicle["lane_offset"]),
		"speed": float(vehicle["speed"]),
		"target_speed": float(vehicle["target_speed"]),
		"lane_index": int(vehicle["lane_index"]),
		"changing_lane": bool(vehicle["changing_lane"]),
		"route_id": str(vehicle["route_id"]),
		"route_kind": str(vehicle["route_kind"])
	}

func _get_route_lane_offsets(route: Dictionary) -> Array[float]:
	var raw_offsets: Array = route.get("lane_offsets", [-3.5, 0.0, 3.5])
	var offsets: Array[float] = []
	for value in raw_offsets:
		offsets.append(float(value))
	return offsets


func _prepare_route_cache() -> bool:
	for route_id in _routes.keys():
		var route: Dictionary = _routes[route_id]
		var points: PackedVector3Array = route.get("points", PackedVector3Array())
		if points.size() < 2:
			push_error("[HighwayTrafficVisual] Invalid directional route: " + str(route_id))
			_routes.clear()
			return false
		var cumulative := PackedFloat32Array([0.0])
		var length := 0.0
		for point_index in range(1, points.size()):
			var segment_length := points[point_index - 1].distance_to(points[point_index])
			if segment_length < 0.05:
				push_error("[HighwayTrafficVisual] Degenerate route segment in " + str(route_id))
				_routes.clear()
				return false
			length += segment_length
			cumulative.append(length)
		route["cumulative"] = cumulative
		route["length"] = length
		_routes[route_id] = route
	return _routes.size() == 6

func _build_initial_fleet() -> void:
	_vehicles.clear()
	for direction in [1, -1]:
		var route_id := "eastbound_through" if int(direction) > 0 else "westbound_through"
		var route: Dictionary = _routes[route_id]
		var route_length := float(route["length"])
		var lane_offsets := _get_route_lane_offsets(route)
		var lane_stagger := 55.0
		var start_progress := 150.0
		var end_margin := 35.0
		var usable_span := route_length - start_progress - end_margin - float(lane_offsets.size() - 1) * lane_stagger
		var slot_spacing := usable_span / float(INITIAL_VEHICLES_PER_LANE - 1)
		for lane_index in range(lane_offsets.size()):
			for slot in range(INITIAL_VEHICLES_PER_LANE):
				# Spread the fleet through the highway section beyond the merge
				# zone, while staggering adjacent lanes for safe lane changes.
				var progress := start_progress + float(slot) * slot_spacing + float(lane_index) * lane_stagger + _rng.randf_range(-2.0, 2.0)
				_spawn_vehicle(route_id, lane_index, progress)
				# Seed a realistic spread of driver speeds. The faster first
				# vehicle catches the slower second vehicle beyond the interchange
				# weaving zone, where a staggered adjacent lane has a safe gap.
				var initial_speeds: Array[float] = [31.0, 27.0, 31.0, 22.0]
				var vehicle_index := _vehicles.size() - 1
				var initial_vehicle: Dictionary = _vehicles[vehicle_index]
				initial_vehicle["speed"] = initial_speeds[slot]
				initial_vehicle["target_speed"] = initial_speeds[slot]
				initial_vehicle["decision_timer"] = 26.0
				_vehicles[vehicle_index] = initial_vehicle

func _process(delta: float) -> void:
	if delta <= 0.0 or _routes.is_empty():
		return
	var safe_delta := minf(delta, 0.1)
	_spawn_timer -= safe_delta
	if _spawn_timer <= 0.0:
		_spawn_random_route_vehicle()
		_spawn_timer = _rng.randf_range(VEHICLE_SPAWN_INTERVAL_MIN, VEHICLE_SPAWN_INTERVAL_MAX)
	for index in range(_vehicles.size() - 1, -1, -1):
		var vehicle: Dictionary = _vehicles[index]
		var node := vehicle.get("node") as Node3D
		if not is_instance_valid(node):
			_vehicles.remove_at(index)
			continue
		var route: Dictionary = _routes[str(vehicle["route_id"])]
		var current_sample := _sample_route(route, float(vehicle["progress"]), float(vehicle["lane_offset"]))
		if current_sample.is_empty():
			continue
		var lead := _find_lead_vehicle(index, current_sample)
		var desired_speed := float(vehicle["target_speed"])
		var urgent_braking := false
		if not lead.is_empty():
			var gap := float(lead["gap"])
			var lead_speed := float(lead["speed"])
			var safe_gap := HIGHWAY_SAFE_GAP + float(vehicle["speed"]) * 0.65
			if gap < safe_gap + 30.0:
				var factor := clampf((gap - safe_gap) / 30.0, 0.0, 1.0)
				desired_speed = minf(desired_speed, lerpf(maxf(8.0, lead_speed - 2.5), desired_speed, factor))
				urgent_braking = gap < safe_gap
		var current_speed := float(vehicle["speed"])
		var rate := HIGHWAY_ACCELERATION if desired_speed > current_speed else (7.0 if urgent_braking else HIGHWAY_BRAKING)
		current_speed = move_toward(current_speed, desired_speed, rate * safe_delta)
		vehicle["speed"] = current_speed
		vehicle["decision_timer"] = float(vehicle["decision_timer"]) - safe_delta
		vehicle["lane_change_cooldown"] = maxf(0.0, float(vehicle["lane_change_cooldown"]) - safe_delta)
		if float(vehicle["decision_timer"]) <= 0.0:
			vehicle["target_speed"] = clampf(HIGHWAY_LANE_SPEED + _rng.randf_range(-5.0, 5.0) + float(vehicle["personality"]), HIGHWAY_MIN_SPEED, HIGHWAY_MAX_SPEED)
			vehicle["decision_timer"] = _rng.randf_range(2.8, 7.5)
		if str(vehicle["route_kind"]) == "through" and not bool(vehicle["changing_lane"]):
			_vehicles[index] = vehicle
			if int(vehicle["lane_index"]) == int(route.get("passing_lane_index", _get_route_lane_offsets(route).size() - 1)):
				_try_return_to_cruising_lane(index, lead, current_sample)
			else:
				_try_overtake(index, lead, current_sample)
			vehicle = _vehicles[index]
		if bool(vehicle["changing_lane"]):
			vehicle["lane_change_elapsed"] = float(vehicle["lane_change_elapsed"]) + safe_delta
			var weight := clampf(float(vehicle["lane_change_elapsed"]) / HIGHWAY_LANE_CHANGE_DURATION, 0.0, 1.0)
			var smooth_weight := weight * weight * (3.0 - 2.0 * weight)
			vehicle["lane_offset"] = lerpf(float(vehicle["lane_change_from_offset"]), float(vehicle["lane_change_to_offset"]), smooth_weight)
			if weight >= 1.0:
				vehicle["changing_lane"] = false
				vehicle["lane_index"] = int(vehicle["lane_change_to_lane"])
				vehicle["lane_offset"] = _get_route_lane_offsets(route)[int(vehicle["lane_index"])]
				if int(vehicle["lane_index"]) == int(vehicle["return_lane_index"]):
					vehicle["return_lane_index"] = -1
					vehicle["overtake_target_node"] = null
				_completed_lane_changes += 1
				if int(vehicle["direction"]) > 0:
					_completed_eastbound_lane_changes += 1
				else:
					_completed_westbound_lane_changes += 1
		vehicle["progress"] = float(vehicle["progress"]) + current_speed * safe_delta
		var route_length := float(route["length"])
		if float(vehicle["progress"]) >= route_length:
			_complete_vehicle_trip(vehicle)
			_despawn_vehicle(index)
			continue
		var next_sample := _sample_route(route, float(vehicle["progress"]), float(vehicle["lane_offset"]))
		if not next_sample.is_empty():
			node.position = next_sample["position"]
			var tangent: Vector3 = next_sample["tangent"]
			node.rotation.y = atan2(-tangent.x, -tangent.z)
		_vehicles[index] = vehicle

func _spawn_random_route_vehicle() -> void:
	# A deterministic eight-slot cycle guarantees both directions receive
	# city-entry, city-exit and through traffic instead of starving westbound ramps.
	var route_slot := _spawn_serial % 8
	var route_id := ""
	var lane_index := 1
	match route_slot:
		0:
			route_id = "eastbound_city_entry"
		1:
			route_id = "eastbound_city_exit"
		2:
			route_id = "westbound_city_entry"
		3:
			route_id = "westbound_city_exit"
		4, 6:
			route_id = "eastbound_through"
			lane_index = _rng.randi_range(0, _get_route_lane_offsets(_routes[route_id]).size() - 1)
		5, 7:
			route_id = "westbound_through"
			lane_index = _rng.randi_range(0, _get_route_lane_offsets(_routes[route_id]).size() - 1)
	_spawn_vehicle(route_id, lane_index, 0.0)
	_spawn_serial += 1

func _spawn_vehicle(route_id: String, lane_index: int, progress: float) -> void:
	if not _routes.has(route_id):
		return
	var route: Dictionary = _routes[route_id]
	var kind := str(route["kind"])
	var lane_offsets := _get_route_lane_offsets(route)
	var actual_lane := clampi(lane_index, 0, lane_offsets.size() - 1)
	var lane_offset := lane_offsets[actual_lane] if kind == "through" else 0.0
	var palette: Array[Color] = [
		Color("#D64B3F"), Color("#E5E7E8"), Color("#285E91"),
		Color("#D8B64A"), Color("#3D454B"), Color("#6D9B72")
	]
	var node := _create_vehicle(palette[_spawned_vehicles % palette.size()])
	node.name = "HighwayCar_%04d" % _spawned_vehicles
	var route_length := float(route["length"])
	var clamped_progress := clampf(progress, 0.0, maxf(0.0, route_length - 0.1))
	var sample := _sample_route(route, clamped_progress, lane_offset)
	if sample.is_empty():
		node.free()
		return
	node.position = sample["position"]
	var tangent: Vector3 = sample["tangent"]
	node.rotation.y = atan2(-tangent.x, -tangent.z)
	add_child(node)
	var personality := _rng.randf_range(-2.8, 2.8)
	var cruise_speed := clampf(HIGHWAY_LANE_SPEED + _rng.randf_range(-4.0, 4.0) + personality, HIGHWAY_MIN_SPEED, HIGHWAY_MAX_SPEED)
	_vehicles.append({
		"node": node,
		"route_id": route_id,
		"route_kind": kind,
		"direction": int(route["direction"]),
		"lane_index": actual_lane,
		"lane_offset": lane_offset,
		"speed": cruise_speed,
		"target_speed": cruise_speed,
		"personality": personality,
		"decision_timer": _rng.randf_range(0.5, 5.0),
		"progress": clamped_progress,
		"changing_lane": false,
		"lane_change_from_offset": lane_offset,
		"lane_change_to_offset": lane_offset,
		"lane_change_to_lane": actual_lane,
		"return_lane_index": -1,
		"overtake_target_node": null,
		"lane_change_elapsed": 0.0,
		"lane_change_cooldown": _rng.randf_range(0.0, 2.0)
	})
	_spawned_vehicles += 1

func _complete_vehicle_trip(vehicle: Dictionary) -> void:
	var direction := int(vehicle["direction"])
	match str(vehicle["route_kind"]):
		"entry":
			_completed_city_entries += 1
			if direction > 0:
				_completed_eastbound_city_entries += 1
			else:
				_completed_westbound_city_entries += 1
		"exit":
			_completed_city_exits += 1
			if direction > 0:
				_completed_eastbound_city_exits += 1
			else:
				_completed_westbound_city_exits += 1
		_:
			_completed_through_trips += 1

func _despawn_vehicle(index: int) -> void:
	var vehicle: Dictionary = _vehicles[index]
	var node := vehicle.get("node") as Node3D
	if is_instance_valid(node):
		node.queue_free()
	_vehicles.remove_at(index)
	_despawned_vehicles += 1

func _sample_route(route: Dictionary, progress: float, lane_offset: float) -> Dictionary:
	var points: PackedVector3Array = route["points"]
	var cumulative: PackedFloat32Array = route["cumulative"]
	var clamped_progress := clampf(progress, 0.0, float(route["length"]))
	for point_index in range(1, points.size()):
		if clamped_progress > float(cumulative[point_index]) and point_index < points.size() - 1:
			continue
		var segment_length := float(cumulative[point_index]) - float(cumulative[point_index - 1])
		if segment_length <= 0.0001:
			continue
		var weight := clampf((clamped_progress - float(cumulative[point_index - 1])) / segment_length, 0.0, 1.0)
		var start: Vector3 = points[point_index - 1]
		var finish: Vector3 = points[point_index]
		var tangent := (finish - start).normalized()
		var lateral := Vector3(-tangent.z, 0.0, tangent.x).normalized()
		return {
			"position": start.lerp(finish, weight) + lateral * lane_offset,
			"tangent": tangent,
			"segment_index": point_index - 1
		}
	return {}

func _find_lead_vehicle(vehicle_index: int, own_sample: Dictionary) -> Dictionary:
	var own_position: Vector3 = own_sample["position"]
	var own_tangent: Vector3 = own_sample["tangent"]
	var own_direction := int(_vehicles[vehicle_index]["direction"])
	var best_gap := HIGHWAY_FOLLOW_LOOKAHEAD
	var best_speed := HIGHWAY_MAX_SPEED
	var best_node: Node3D = null
	for other_index in range(_vehicles.size()):
		if other_index == vehicle_index:
			continue
		var other: Dictionary = _vehicles[other_index]
		if int(other["direction"]) != own_direction:
			continue
		var other_route: Dictionary = _routes[str(other["route_id"])]
		var other_sample := _sample_route(other_route, float(other["progress"]), float(other["lane_offset"]))
		if other_sample.is_empty():
			continue
		var separation: Vector3 = other_sample["position"] - own_position
		var forward_gap := separation.dot(own_tangent)
		if forward_gap <= 0.5 or forward_gap >= best_gap:
			continue
		var lateral_separation := (separation - own_tangent * forward_gap).length()
		if lateral_separation > 2.7:
			continue
		best_gap = forward_gap
		best_speed = float(other["speed"])
		best_node = other.get("node") as Node3D
	if best_gap >= HIGHWAY_FOLLOW_LOOKAHEAD:
		return {}
	return {"gap": best_gap, "speed": best_speed, "node": best_node}

func _try_overtake(vehicle_index: int, lead: Dictionary, own_sample: Dictionary) -> void:
	if lead.is_empty() or float(lead["gap"]) > HIGHWAY_OVERTAKE_TRIGGER_GAP:
		return
	_overtake_trigger_checks += 1
	var vehicle: Dictionary = _vehicles[vehicle_index]
	var own_direction := int(vehicle["direction"])
	if own_direction > 0:
		_overtake_eastbound_checks += 1
	else:
		_overtake_westbound_checks += 1
	if float(vehicle["lane_change_cooldown"]) > 0.0:
		return
	if float(vehicle["target_speed"]) < float(lead["speed"]) + HIGHWAY_OVERTAKE_SPEED_DELTA:
		_overtake_rejected_speed += 1
		if own_direction > 0:
			_overtake_eastbound_speed_rejects += 1
		else:
			_overtake_westbound_speed_rejects += 1
		return
	var own_position: Vector3 = own_sample["position"]
	# Do not initiate a lane change inside the interchange weaving zone.
	if absf(own_position.z) < 180.0:
		_overtake_rejected_zone += 1
		return
	var current_lane := int(vehicle["lane_index"])
	var lane_offsets := _get_route_lane_offsets(_routes[str(vehicle["route_id"])])
	var passing_lane_index := int(_routes[str(vehicle["route_id"])].get("passing_lane_index", lane_offsets.size() - 1))
	if current_lane >= passing_lane_index:
		return
	var candidate_lane := passing_lane_index
	var gaps := _get_lane_gaps(vehicle_index, candidate_lane)
	if float(gaps["front"]) < HIGHWAY_FRONT_SAFE_GAP or float(gaps["rear"]) < HIGHWAY_REAR_SAFE_GAP:
		_overtake_rejected_gap += 1
		return
	var node := vehicle.get("node") as Node3D
	if not is_instance_valid(node):
		return
	vehicle["return_lane_index"] = current_lane
	vehicle["overtake_target_node"] = lead.get("node")
	vehicle["lane_change_from_offset"] = float(vehicle["lane_offset"])
	vehicle["lane_change_to_offset"] = lane_offsets[candidate_lane]
	vehicle["lane_change_to_lane"] = candidate_lane
	vehicle["lane_change_elapsed"] = 0.0
	vehicle["changing_lane"] = true
	vehicle["lane_change_cooldown"] = HIGHWAY_LANE_CHANGE_COOLDOWN
	_overtake_started += 1
	if own_direction > 0:
		_overtake_eastbound_started += 1
	else:
		_overtake_westbound_started += 1
	_vehicles[vehicle_index] = vehicle

func _try_return_to_cruising_lane(vehicle_index: int, lead: Dictionary, own_sample: Dictionary) -> void:
	var vehicle: Dictionary = _vehicles[vehicle_index]
	var return_lane := int(vehicle.get("return_lane_index", -1))
	var lane_offsets := _get_route_lane_offsets(_routes[str(vehicle["route_id"])])
	var passing_lane_index := int(_routes[str(vehicle["route_id"])].get("passing_lane_index", lane_offsets.size() - 1))
	if return_lane < 0 or return_lane >= passing_lane_index:
		return
	if float(vehicle["lane_change_cooldown"]) > 0.0:
		return
	var own_position: Vector3 = own_sample["position"]
	if absf(own_position.z) < 180.0:
		return
	var target_node := vehicle.get("overtake_target_node") as Node3D
	if is_instance_valid(target_node):
		var own_tangent: Vector3 = own_sample["tangent"]
		var target_gap := (target_node.position - own_position).dot(own_tangent)
		if target_gap > -HIGHWAY_OVERTAKE_PASS_CLEARANCE:
			return
	elif not lead.is_empty() and float(lead["gap"]) < HIGHWAY_FRONT_SAFE_GAP:
		return
	var gaps := _get_lane_gaps(vehicle_index, return_lane)
	if float(gaps["front"]) < HIGHWAY_FRONT_SAFE_GAP or float(gaps["rear"]) < HIGHWAY_REAR_SAFE_GAP:
		return
	vehicle["lane_change_from_offset"] = float(vehicle["lane_offset"])
	vehicle["lane_change_to_offset"] = lane_offsets[return_lane]
	vehicle["lane_change_to_lane"] = return_lane
	vehicle["lane_change_elapsed"] = 0.0
	vehicle["changing_lane"] = true
	vehicle["lane_change_cooldown"] = HIGHWAY_LANE_CHANGE_COOLDOWN
	_vehicles[vehicle_index] = vehicle

func _get_lane_gaps(vehicle_index: int, lane_index: int) -> Dictionary:
	var source: Dictionary = _vehicles[vehicle_index]
	var source_route: Dictionary = _routes[str(source["route_id"])]
	var source_offsets := _get_route_lane_offsets(source_route)
	var source_sample := _sample_route(source_route, float(source["progress"]), source_offsets[clampi(lane_index, 0, source_offsets.size() - 1)])
	if source_sample.is_empty():
		return {"front": 0.0, "rear": 0.0}
	var target_position: Vector3 = source_sample["position"]
	var target_tangent: Vector3 = source_sample["tangent"]
	var own_direction := int(source["direction"])
	var front_gap := HIGHWAY_FOLLOW_LOOKAHEAD
	var rear_gap := HIGHWAY_FOLLOW_LOOKAHEAD
	for other_index in range(_vehicles.size()):
		if other_index == vehicle_index:
			continue
		var other: Dictionary = _vehicles[other_index]
		if int(other["direction"]) != own_direction:
			continue
		var other_route: Dictionary = _routes[str(other["route_id"])]
		var occupied_offsets: Array[float] = [float(other["lane_offset"])]
		if bool(other["changing_lane"]):
			occupied_offsets.append(float(other["lane_change_from_offset"]))
			occupied_offsets.append(float(other["lane_change_to_offset"]))
		for occupied_offset in occupied_offsets:
			var other_sample := _sample_route(other_route, float(other["progress"]), occupied_offset)
			if other_sample.is_empty():
				continue
			var separation: Vector3 = other_sample["position"] - target_position
			var forward_gap := separation.dot(target_tangent)
			if absf(forward_gap) <= 0.5 or absf(forward_gap) >= HIGHWAY_FOLLOW_LOOKAHEAD:
				continue
			var lateral_separation := (separation - target_tangent * forward_gap).length()
			if lateral_separation > 2.7:
				continue
			if forward_gap > 0.0:
				front_gap = minf(front_gap, forward_gap)
			else:
				rear_gap = minf(rear_gap, -forward_gap)
	return {"front": front_gap, "rear": rear_gap}

func _create_vehicle(body_color: Color) -> Node3D:
	var vehicle := Node3D.new()
	var body_material := _material(body_color, 0.48)
	var glass_material := _material(Color("#243C4A"), 0.2, 0.08)
	var tire_material := _material(Color("#111416"), 0.9)
	var headlight_material := _material(Color("#FFF0C5"), 0.25)
	var tail_material := _material(Color("#C92F2F"), 0.35, 0.0, Color("#7D1111"))
	_add_box(vehicle, "Body", Vector3(1.62, 0.45, 3.90), Vector3(0.0, 0.36, 0.0), body_material)
	_add_box(vehicle, "Cabin", Vector3(1.34, 0.44, 1.78), Vector3(0.0, 0.88, 0.12), glass_material)
	_add_box(vehicle, "Hood", Vector3(1.34, 0.16, 1.05), Vector3(0.0, 0.66, -1.12), body_material)
	_add_box(vehicle, "FrontBumper", Vector3(1.48, 0.14, 0.12), Vector3(0.0, 0.30, -1.95), tire_material)
	_add_box(vehicle, "RearBumper", Vector3(1.48, 0.14, 0.12), Vector3(0.0, 0.30, 1.95), tire_material)
	for side in [-1.0, 1.0]:
		_add_box(vehicle, "Headlight", Vector3(0.22, 0.12, 0.04), Vector3(side * 0.54, 0.46, -1.99), headlight_material)
		_add_box(vehicle, "TailLight", Vector3(0.22, 0.12, 0.04), Vector3(side * 0.54, 0.46, 1.99), tail_material)
		for axle_z in [-1.22, 1.22]:
			var wheel := MeshInstance3D.new()
			wheel.name = "Wheel"
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.28
			wheel_mesh.bottom_radius = 0.28
			wheel_mesh.height = 0.20
			wheel.mesh = wheel_mesh
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(side * 0.78, 0.28, axle_z)
			wheel.material_override = tire_material
			wheel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vehicle.add_child(wheel)
	return vehicle

func _add_box(parent: Node3D, node_name: String, size: Vector3, offset: Vector3, material: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = offset
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)

func _material(color: Color, roughness: float, metallic: float = 0.0, emission: Color = Color.BLACK) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if emission != Color.BLACK:
		material.emission_enabled = true
		material.emission = emission
	return material
