class_name TrafficVehicle
extends Node3D

const RoadProfiles = preload("res://scripts/systems/RoadProfileCatalog.gd")

signal route_completed

var route: Array[Vector2i] = []
var speed: float = 2.0833333333
var current_speed: float = -1.0
var vehicle_kind: String = "civilian"
var vehicle_class: String = "sedan"
var motorway_only: bool = false
var paint_color: Color = Color.WHITE
var vehicle_length: float = 4.4
var station_building_id: String = ""
var origin_building_id: String = ""
var route_key: String = ""
var lane_index: int = 0
var lane_offset: float = RoadProfiles.LEGACY_TRAFFIC_LANE_OFFSET
var city_overtake_active: bool = false
var city_overtake_abort: bool = false
var city_overtake_target_id: int = 0
var city_lane_offset_current: float = RoadProfiles.LEGACY_TRAFFIC_LANE_OFFSET
var ground_height: float = 0.05
var lane_direction: Vector2i = Vector2i.ZERO
var route_distance: float = 0.0
var initial_position: Vector3 = Vector3.ZERO
var use_initial_position: bool = false

var _segment_index: int = 0
var _segment_progress: float = 0.0
var _started: bool = false
var _initial_leg_complete: bool = false
var _last_segment_direction: Vector2i = Vector2i.ZERO
var _route_recovery_pending: bool = false
var _traffic_stop_elapsed: float = 0.0
var congestion_release_active: bool = false
# World-space centreline overrides preserve grid cells for junction and traffic logic.
var world_route_centers: Dictionary = {}
var world_route_lane_offsets: Dictionary = {}

func _ready() -> void:
	# Traffic simulation remains active in headless tests, but its visual
	# car meshes require renderer resources that the dummy backend cannot own.
	if DisplayServer.get_name() != "headless":
		_build_vehicle_mesh()
	if route.size() < 2:
		return
	if use_initial_position:
		global_position = initial_position
	else:
		global_position = _route_position(0, route[1] - route[0])
	_initial_leg_complete = not use_initial_position
	city_lane_offset_current = lane_offset
	_started = true

func _process(delta: float) -> void:
	if not _started:
		return
	if _segment_index >= route.size() - 1:
		_started = false
		TrafficManager.release_all_junction_entries(self)
		route_completed.emit()
		queue_free()
		return

	var target_city_offset := TrafficManager.CITY_OVERTAKE_LANE_OFFSET if city_overtake_active else lane_offset
	city_lane_offset_current = move_toward(city_lane_offset_current, target_city_offset, 2.4 * delta)
	var from_cell: Vector2i = route[_segment_index]
	var to_cell: Vector2i = route[_segment_index + 1]
	var travel_direction: Vector2i = to_cell - from_cell
	lane_direction = travel_direction
	var from_position: Vector3
	var to_position: Vector3
	if not _initial_leg_complete:
		from_position = initial_position
		to_position = _route_position(_segment_index, travel_direction)
	else:
		from_position = global_position if _route_recovery_pending or (_last_segment_direction != Vector2i.ZERO and _last_segment_direction != travel_direction) else _route_position(_segment_index, travel_direction)
		to_position = _route_position(_segment_index + 1, travel_direction)

	var segment_length := from_position.distance_to(to_position)
	if segment_length <= 0.001:
		if not _initial_leg_complete:
			_initial_leg_complete = true
		else:
			_last_segment_direction = travel_direction
			_segment_index += 1
		_segment_progress = 0.0
		return

	var desired_speed: float = TrafficManager.get_speed_for_segment(from_cell, to_cell, vehicle_kind)
	var safe_speed: float = TrafficManager.get_safe_vehicle_speed(self, desired_speed)
	var junction_entry_denied := false
	# Junction admission is phase-controlled and remains a hard stop. The
	# four-second congestion recovery must never override a red/yellow phase.
	if safe_speed > 0.001:
		if not TrafficManager.request_junction_entry(self, to_cell, from_cell):
			junction_entry_denied = true
			safe_speed = 0.0
	else:
		TrafficManager.release_junction_entry(self, to_cell)
	if safe_speed <= 0.001:
		if TrafficManager.is_frontmost_vehicle_in_lane(self):
			_traffic_stop_elapsed += delta
			if _traffic_stop_elapsed >= TrafficManager.MAX_TRAFFIC_STOP_SECONDS:
				congestion_release_active = true
				safe_speed = TrafficManager.get_safe_vehicle_speed(self, desired_speed)
				if junction_entry_denied:
					safe_speed = 0.0
		else:
			# A follower is not allowed to start its own release timer or push
			# into the vehicle ahead; it waits for the leader to move.
			_traffic_stop_elapsed = 0.0
			congestion_release_active = false
		if safe_speed <= 0.001:
			current_speed = 0.0
			return
	else:
		_traffic_stop_elapsed = 0.0
		congestion_release_active = false
	current_speed = safe_speed
	var movement: float = safe_speed * delta
	var remaining: float = segment_length * (1.0 - _segment_progress)
	var step: float = minf(movement, remaining)
	_segment_progress = minf(1.0, _segment_progress + step / segment_length)
	route_distance += step
	global_position = from_position.lerp(to_position, _segment_progress)
	if global_position.distance_squared_to(to_position) > 0.0001:
		look_at(to_position, Vector3.UP)
	if _segment_progress >= 1.0:
		if not _initial_leg_complete:
			_initial_leg_complete = true
		else:
			_last_segment_direction = travel_direction
			_route_recovery_pending = false
			TrafficManager.release_junction_entry(self, from_cell)
			_segment_index += 1
		_segment_progress = 0.0

func replace_route(new_route: Array[Vector2i]) -> void:
	if new_route.size() < 2:
		return
	route = new_route.duplicate()
	world_route_centers.clear()
	world_route_lane_offsets.clear()
	city_overtake_active = false
	city_overtake_abort = false
	city_overtake_target_id = 0
	city_lane_offset_current = lane_offset
	current_speed = -1.0
	_segment_index = 0
	_segment_progress = 0.0
	_initial_leg_complete = true
	_last_segment_direction = Vector2i.ZERO
	_route_recovery_pending = true
	_traffic_stop_elapsed = 0.0
	congestion_release_active = false
	route_key = TrafficManager._route_key(route)
	lane_direction = route[1] - route[0]
	_started = true
	TrafficManager.release_all_junction_entries(self)

func _route_position(route_index: int, travel_direction: Vector2i) -> Vector3:
	if route_index < 0 or route_index >= route.size() or not world_route_centers.has(route_index):
		return _lane_position(route[route_index], travel_direction)
	var center: Vector3 = world_route_centers[route_index]
	var tangent := Vector3(float(travel_direction.x), 0.0, float(travel_direction.y))
	if route_index + 1 < route.size():
		var next_center: Vector3 = world_route_centers.get(route_index + 1, _lane_position(route[route_index + 1], travel_direction))
		tangent = next_center - center
	elif route_index > 0:
		var previous_center: Vector3 = world_route_centers.get(route_index - 1, _lane_position(route[route_index - 1], travel_direction))
		tangent = center - previous_center
	var direction := Vector2(tangent.x, tangent.z).normalized()
	if direction.length_squared() <= 0.0001:
		direction = Vector2(float(travel_direction.x), float(travel_direction.y)).normalized()
	var right := Vector2(-direction.y, direction.x)
	var lateral_offset := float(world_route_lane_offsets.get(route_index, lane_offset))
	return center + Vector3(right.x * lateral_offset, 0.0, right.y * lateral_offset)

func _cell_center(cell: Vector2i) -> Vector3:
	var world_x := float(cell.x) * 2.0 + 1.0
	if vehicle_kind == "highway" and cell.x == TrafficManager.HIGHWAY_GRID_X:
		world_x = TrafficManager.HIGHWAY_WORLD_X
	return Vector3(world_x, ground_height, float(cell.y) * 2.0 + 1.0)

func _lane_position(cell: Vector2i, travel_direction: Vector2i) -> Vector3:
	# Right-hand traffic: the vehicle occupies the lane to the driver's right.
	# In X/Z world coordinates this perpendicular points to the right for
	# every cardinal travel direction, so opposing traffic uses the other side.
	var direction := Vector2(float(travel_direction.x), float(travel_direction.y)).normalized()
	var right := Vector2(-direction.y, direction.x)
	var center := _cell_center(cell)
	var is_motorway_segment := vehicle_kind == "highway" and cell.x == TrafficManager.HIGHWAY_GRID_X
	var is_gateway_connector := vehicle_kind == "highway" and cell.y == -1 and cell.x >= TrafficManager.HIGHWAY_GRID_X and cell.x <= -23
	var uses_city_lanes := vehicle_kind == "civilian" or (vehicle_kind == "highway" and not is_motorway_segment and not is_gateway_connector)
	var lateral_offset := city_lane_offset_current if uses_city_lanes else lane_offset
	# On the six-lane motorway, lane_index selects one of three physical
	# lanes on the driver's right-hand carriageway. On the city connector and
	# city roads, vehicles merge back to the standard city lane offset.
	if vehicle_kind == "highway" and cell.x == TrafficManager.HIGHWAY_GRID_X and travel_direction.x == 0:
		var highway_offsets: Array[float] = TrafficManager.HIGHWAY_LANE_OFFSETS
		lateral_offset = highway_offsets[clampi(lane_index, 0, highway_offsets.size() - 1)]

	return center + Vector3(right.x * lateral_offset, 0.0, right.y * lateral_offset)

func _build_vehicle_mesh() -> void:
	var civilian_palette: Array[Color] = [
		Color("#C5CCD3"), Color("#343B45"), Color("#1769AA"), Color("#A8202C"),
		Color("#E8E7E1"), Color("#111820"), Color("#176B55"), Color("#A75B2A")
	]
	var color_seed := origin_building_id if not origin_building_id.is_empty() else route_key
	var body_color := paint_color if paint_color != Color.WHITE else civilian_palette[posmod(absi(hash(color_seed)), civilian_palette.size())]
	var paint_material := StandardMaterial3D.new()
	paint_material.albedo_color = body_color
	paint_material.metallic = 0.78
	paint_material.roughness = 0.24
	paint_material.clearcoat_enabled = true
	paint_material.clearcoat = 0.82
	paint_material.clearcoat_roughness = 0.16
	var trim_material := StandardMaterial3D.new()
	trim_material.albedo_color = Color("#252B31")
	trim_material.metallic = 0.35
	trim_material.roughness = 0.34
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = Color("#153342")
	glass_material.metallic = 0.28
	glass_material.roughness = 0.16
	var tire_material := StandardMaterial3D.new()
	tire_material.albedo_color = Color("#090B0D")
	tire_material.roughness = 0.92
	var rim_material := StandardMaterial3D.new()
	rim_material.albedo_color = Color("#AEB8C2")
	rim_material.metallic = 0.86
	rim_material.roughness = 0.22
	var light_material := StandardMaterial3D.new()
	light_material.albedo_color = Color("#FFF0C8")
	light_material.emission_enabled = true
	light_material.emission = Color("#E6B86A") * 0.7
	var rear_light_material := StandardMaterial3D.new()
	rear_light_material.albedo_color = Color("#C51F27")
	rear_light_material.emission_enabled = true
	rear_light_material.emission = Color("#8C1018") * 0.45
	var chassis_material := StandardMaterial3D.new()
	chassis_material.albedo_color = Color("#34383B")
	chassis_material.roughness = 0.78
	var cargo_material := StandardMaterial3D.new()
	cargo_material.albedo_color = Color("#987044")
	cargo_material.roughness = 0.88
	var cargo_alt_material := StandardMaterial3D.new()
	cargo_alt_material.albedo_color = Color("#6D8056")
	cargo_alt_material.roughness = 0.9
	var reflective_material := StandardMaterial3D.new()
	reflective_material.albedo_color = Color("#D7DDE2")
	reflective_material.metallic = 0.92
	reflective_material.roughness = 0.18
	var window_seal_material := StandardMaterial3D.new()
	window_seal_material.albedo_color = Color("#11191E")
	window_seal_material.roughness = 0.62

	if vehicle_kind == "police":
		body_color = Color("#E9EDF0")
		paint_material.albedo_color = body_color
		paint_material.metallic = 0.38
	elif vehicle_kind == "fire":
		body_color = Color("#C91F27")
		paint_material.albedo_color = body_color
		paint_material.metallic = 0.42

	match vehicle_class:
		"semi_truck":
			vehicle_length = 16.0
			_add_box("Chassis", Vector3(2.42, 0.42, 14.2), Vector3(0.0, 0.66, 0.55), chassis_material)
			_add_box("SemiCab", Vector3(2.48, 2.95, 3.65), Vector3(0.0, 1.82, -4.25), paint_material)
			_add_box("SemiCabRoof", Vector3(2.36, 0.22, 1.65), Vector3(0.0, 3.38, -4.48), paint_material)
			_add_box("SemiWindshield", Vector3(2.16, 1.0, 0.045), Vector3(0.0, 2.55, -6.10), glass_material)
			_add_box("SemiTrailer", Vector3(2.52, 3.35, 9.35), Vector3(0.0, 2.28, 2.25), paint_material)
			_add_box("TrailerFrontTrim", Vector3(2.54, 0.12, 0.16), Vector3(0.0, 3.95, -2.42), rim_material)
			_add_box("TrailerRearDoor", Vector3(2.36, 2.95, 0.06), Vector3(0.0, 2.26, 6.94), trim_material)
			_add_box("TrailerSideRailL", Vector3(0.055, 0.11, 9.2), Vector3(-1.28, 0.72, 2.25), rim_material)
			_add_box("TrailerSideRailR", Vector3(0.055, 0.11, 9.2), Vector3(1.28, 0.72, 2.25), rim_material)
			_add_box("SemiGrille", Vector3(1.05, 0.58, 0.06), Vector3(0.0, 1.18, -6.10), rim_material)
			_add_box("SemiBumper", Vector3(2.42, 0.18, 0.18), Vector3(0.0, 0.55, -6.15), trim_material)
			_add_box("SemiHeadlights", Vector3(2.0, 0.22, 0.07), Vector3(0.0, 1.0, -6.14), light_material)
			_add_wheel_set(1.25, 0.43, [
				{"z": -5.05, "dual": false}, {"z": -2.10, "dual": true},
				{"z": -0.75, "dual": true}, {"z": 4.85, "dual": true}, {"z": 6.15, "dual": true}
			], tire_material, rim_material)
		"open_truck":
			vehicle_length = 8.7
			_add_box("TruckChassis", Vector3(2.3, 0.42, 7.8), Vector3(0.0, 0.66, 0.2), chassis_material)
			_add_box("TruckCab", Vector3(2.42, 2.45, 2.65), Vector3(0.0, 1.55, -2.65), paint_material)
			_add_box("TruckCabRoof", Vector3(2.3, 0.18, 1.7), Vector3(0.0, 2.84, -2.82), paint_material)
			_add_box("TruckWindshield", Vector3(2.12, 0.92, 0.05), Vector3(0.0, 2.02, -4.0), glass_material)
			_add_box("OpenBedFloor", Vector3(2.38, 0.18, 4.7), Vector3(0.0, 1.02, 1.55), chassis_material)
			_add_box("OpenBedLeftRail", Vector3(0.10, 0.72, 4.65), Vector3(-1.18, 1.38, 1.55), paint_material)
			_add_box("OpenBedRightRail", Vector3(0.10, 0.72, 4.65), Vector3(1.18, 1.38, 1.55), paint_material)
			_add_box("OpenBedFrontRail", Vector3(2.34, 0.72, 0.10), Vector3(0.0, 1.38, -0.78), paint_material)
			_add_box("CargoCrateA", Vector3(0.88, 0.74, 1.0), Vector3(-0.55, 1.48, 0.25), cargo_material)
			_add_box("CargoCrateB", Vector3(0.88, 0.82, 1.0), Vector3(0.48, 1.52, 0.35), cargo_alt_material)
			_add_box("CargoCrateC", Vector3(0.92, 0.66, 1.15), Vector3(-0.48, 1.42, 1.55), cargo_alt_material)
			_add_box("CargoCrateD", Vector3(0.86, 0.76, 1.0), Vector3(0.48, 1.48, 1.65), cargo_material)
			_add_box("TruckGrille", Vector3(1.05, 0.48, 0.06), Vector3(0.0, 1.0, -4.0), rim_material)
			_add_box("TruckBumper", Vector3(2.35, 0.18, 0.16), Vector3(0.0, 0.48, -4.05), trim_material)
			_add_wheel_set(1.22, 0.42, [{"z": -2.7, "dual": false}, {"z": 2.25, "dual": true}, {"z": 3.15, "dual": true}], tire_material, rim_material)
		"bus", "coach":
			vehicle_length = 12.8 if vehicle_class == "coach" else 11.8
			var bus_length := vehicle_length - 0.35
			_add_box("BusChassis", Vector3(2.38, 0.42, bus_length), Vector3(0.0, 0.66, 0.0), chassis_material)
			_add_box("BusBody", Vector3(2.48, 2.85, bus_length), Vector3(0.0, 1.95, 0.0), paint_material)
			_add_box("BusRoof", Vector3(2.42, 0.16, bus_length - 0.4), Vector3(0.0, 3.43, 0.0), paint_material)
			_add_box("BusWindowBandL", Vector3(0.045, 1.05, bus_length - 1.25), Vector3(-1.25, 2.35, 0.0), glass_material)
			_add_box("BusWindowBandR", Vector3(0.045, 1.05, bus_length - 1.25), Vector3(1.25, 2.35, 0.0), glass_material)
			_add_box("BusWindshield", Vector3(2.14, 1.45, 0.05), Vector3(0.0, 2.45, -bus_length * 0.5), glass_material)
			_add_box("BusRearWindow", Vector3(2.1, 1.1, 0.05), Vector3(0.0, 2.35, bus_length * 0.5), glass_material)
			_add_box("BusFrontBumper", Vector3(2.35, 0.18, 0.16), Vector3(0.0, 0.55, -bus_length * 0.5 - 0.04), trim_material)
			_add_box("BusHeadlights", Vector3(1.95, 0.2, 0.06), Vector3(0.0, 0.9, -bus_length * 0.5 - 0.04), light_material)
			_add_wheel_set(1.24, 0.43, [{"z": -4.35, "dual": false}, {"z": 4.15, "dual": true}, {"z": 5.15, "dual": true}], tire_material, rim_material)
		"pickup":
			vehicle_length = 5.35
			_add_box("PickupBody", Vector3(1.98, 0.88, 5.0), Vector3(0.0, 0.82, 0.0), paint_material)
			_add_box("PickupCab", Vector3(1.82, 1.18, 2.35), Vector3(0.0, 1.72, -0.72), paint_material)
			_add_box("PickupGlass", Vector3(1.62, 0.82, 0.05), Vector3(0.0, 1.92, -1.92), glass_material)
			_add_box("PickupBed", Vector3(1.72, 0.12, 1.55), Vector3(0.0, 1.30, 1.48), chassis_material)
			_add_box("PickupBedRailL", Vector3(0.10, 0.35, 1.65), Vector3(-0.88, 1.47, 1.48), paint_material)
			_add_box("PickupBedRailR", Vector3(0.10, 0.35, 1.65), Vector3(0.88, 1.47, 1.48), paint_material)
			_add_wheel_set(1.0, 0.37, [{"z": -1.55, "dual": false}, {"z": 1.55, "dual": false}], tire_material, rim_material)
		"suv":
			vehicle_length = 4.85
			_add_box("SUVBody", Vector3(2.0, 1.45, 4.75), Vector3(0.0, 0.94, 0.0), paint_material)
			_add_box("SUVCabin", Vector3(1.78, 1.18, 2.65), Vector3(0.0, 2.0, 0.05), paint_material)
			_add_box("SUVGlass", Vector3(1.62, 0.86, 0.05), Vector3(0.0, 2.13, -1.31), glass_material)
			_add_wheel_set(1.02, 0.39, [{"z": -1.55, "dual": false}, {"z": 1.55, "dual": false}], tire_material, rim_material)
		_:
			vehicle_class = "sedan"
			vehicle_length = 4.45
			_add_box("Body", Vector3(1.86, 1.18, 4.35), Vector3(0.0, 0.83, 0.0), paint_material)
			_add_box("Cabin", Vector3(1.62, 1.0, 2.28), Vector3(0.0, 1.72, 0.08), paint_material)
			_add_box("SedanWindshield", Vector3(1.48, 0.82, 0.05), Vector3(0.0, 1.82, -1.08), glass_material)
			_add_box("SedanRearGlass", Vector3(1.45, 0.72, 0.05), Vector3(0.0, 1.78, 1.18), glass_material)
			_add_wheel_set(0.94, 0.35, [{"z": -1.35, "dual": false}, {"z": 1.35, "dual": false}], tire_material, rim_material)


	# Vehicle-specific side glazing, mirrors and road-visible trim make the
	# silhouettes readable from the elevated motorway camera.
	match vehicle_class:
		"semi_truck":
			for side in [-1.0, 1.0]:
				_add_box("SemiSideWindow", Vector3(0.045, 0.86, 1.28), Vector3(side * 1.255, 2.45, -4.25), glass_material)
				_add_box("SemiMirrorArm", Vector3(0.12, 0.10, 0.72), Vector3(side * 1.36, 2.12, -5.15), trim_material)
				_add_box("SemiMirror", Vector3(0.10, 0.48, 0.34), Vector3(side * 1.42, 2.26, -5.48), reflective_material)
				_add_box("TrailerReflectiveStripe", Vector3(0.045, 0.12, 8.6), Vector3(side * 1.285, 1.02, 2.25), reflective_material)
				_add_box("TrailerSideMarker", Vector3(0.055, 0.14, 0.18), Vector3(side * 1.30, 0.92, 5.85), rear_light_material)
		"open_truck":
			for side in [-1.0, 1.0]:
				_add_box("TruckSideWindow", Vector3(0.045, 0.78, 1.18), Vector3(side * 1.225, 2.03, -2.72), glass_material)
				_add_box("TruckMirrorArm", Vector3(0.10, 0.09, 0.52), Vector3(side * 1.29, 1.92, -3.58), trim_material)
				_add_box("TruckMirror", Vector3(0.09, 0.36, 0.26), Vector3(side * 1.34, 2.02, -3.82), reflective_material)
				_add_box("BedReflectiveStrip", Vector3(0.045, 0.10, 3.9), Vector3(side * 1.205, 0.94, 1.55), reflective_material)
		"bus", "coach":
			for side in [-1.0, 1.0]:
				_add_box("BusMirrorArm", Vector3(0.12, 0.10, 0.72), Vector3(side * 1.30, 2.65, -(vehicle_length - 0.35) * 0.42), trim_material)
				_add_box("BusMirror", Vector3(0.10, 0.42, 0.30), Vector3(side * 1.38, 2.75, -(vehicle_length - 0.35) * 0.46), reflective_material)
				_add_box("BusLowerTrim", Vector3(0.045, 0.12, vehicle_length - 1.05), Vector3(side * 1.255, 0.86, 0.0), trim_material)
		"pickup":
			for side in [-1.0, 1.0]:
				_add_box("PickupSideWindow", Vector3(0.045, 0.72, 1.02), Vector3(side * 0.925, 1.98, -0.75), glass_material)
				_add_box("PickupMirrorArm", Vector3(0.10, 0.08, 0.40), Vector3(side * 1.00, 1.82, -1.45), trim_material)
				_add_box("PickupMirror", Vector3(0.08, 0.30, 0.22), Vector3(side * 1.04, 1.91, -1.68), reflective_material)
		"suv":
			for side in [-1.0, 1.0]:
				_add_box("SUVSideWindow", Vector3(0.045, 0.78, 1.85), Vector3(side * 0.90, 2.16, 0.05), glass_material)
				_add_box("SUVMirrorArm", Vector3(0.10, 0.08, 0.38), Vector3(side * 1.00, 1.96, -1.25), trim_material)
				_add_box("SUVMirror", Vector3(0.08, 0.30, 0.22), Vector3(side * 1.04, 2.04, -1.46), reflective_material)
		_:
			for side in [-1.0, 1.0]:
				_add_box("SedanSideWindow", Vector3(0.045, 0.66, 0.92), Vector3(side * 0.82, 1.94, -0.42), glass_material)
				_add_box("SedanRearSideWindow", Vector3(0.045, 0.62, 0.70), Vector3(side * 0.82, 1.92, 0.62), glass_material)
				_add_box("SedanMirrorArm", Vector3(0.10, 0.08, 0.34), Vector3(side * 0.94, 1.78, -1.12), trim_material)
				_add_box("SedanMirror", Vector3(0.08, 0.28, 0.20), Vector3(side * 0.98, 1.86, -1.30), reflective_material)

	if vehicle_kind == "police" or vehicle_kind == "fire":
		var beacon_material := StandardMaterial3D.new()
		beacon_material.albedo_color = Color("#F51F24") if vehicle_kind == "fire" else Color("#245BFF")
		beacon_material.emission_enabled = true
		beacon_material.emission = beacon_material.albedo_color * 1.8
		_add_box("EmergencyLightbar", Vector3(0.72, 0.12, 0.2), Vector3(0.0, 2.38, 0.0), beacon_material)
		if vehicle_kind == "fire":
			_add_box("FireEquipment", Vector3(1.6, 0.42, 1.8), Vector3(0.0, 1.8, 0.8), paint_material)
	else:
		_add_box("FrontGrille", Vector3(0.72, 0.28, 0.055), Vector3(0.0, 0.72, -vehicle_length * 0.46), trim_material)
		_add_box("FrontBumper", Vector3(1.7, 0.16, 0.12), Vector3(0.0, 0.38, -vehicle_length * 0.48), trim_material)
		_add_box("Headlights", Vector3(1.42, 0.16, 0.05), Vector3(0.0, 0.82, -vehicle_length * 0.47), light_material)
		_add_box("RearLights", Vector3(1.5, 0.13, 0.05), Vector3(0.0, 0.78, vehicle_length * 0.47), rear_light_material)

func _add_box(node_name: String, box_size: Vector3, local_position: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance

func _add_wheel_set(half_width: float, wheel_radius: float, axles: Array, tire_material: Material, rim_material: Material) -> void:
	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = wheel_radius
	wheel_mesh.bottom_radius = wheel_radius
	wheel_mesh.height = 0.24
	var wheel_batch := MultiMesh.new()
	wheel_batch.transform_format = MultiMesh.TRANSFORM_3D
	wheel_batch.mesh = wheel_mesh
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = wheel_radius * 0.46
	rim_mesh.bottom_radius = wheel_radius * 0.46
	rim_mesh.height = 0.035
	var rim_batch := MultiMesh.new()
	rim_batch.transform_format = MultiMesh.TRANSFORM_3D
	rim_batch.mesh = rim_mesh
	var wheel_transforms: Array[Transform3D] = []
	var rim_transforms: Array[Transform3D] = []
	for axle_value in axles:
		var axle: Dictionary = axle_value
		var axle_z := float(axle.get("z", 0.0))
		var dual := bool(axle.get("dual", false))
		for side in [-1.0, 1.0]:
			var outer_x := float(side) * (half_width + 0.12)
			var tire_count := 2 if dual else 1
			for tire_index in range(tire_count):
				var dual_offset := float(side) * (0.15 if tire_index == 1 else 0.0)
				var wheel_x := outer_x + dual_offset
				var wheel_basis := Basis(Vector3(0.0, 0.0, 1.0), PI * 0.5)
				wheel_transforms.append(Transform3D(wheel_basis, Vector3(wheel_x, wheel_radius, axle_z)))
				rim_transforms.append(Transform3D(wheel_basis, Vector3(wheel_x + float(side) * 0.125, wheel_radius, axle_z)))
	wheel_batch.instance_count = wheel_transforms.size()
	rim_batch.instance_count = rim_transforms.size()
	for index in range(wheel_transforms.size()):
		wheel_batch.set_instance_transform(index, wheel_transforms[index])
		rim_batch.set_instance_transform(index, rim_transforms[index])
	var wheel_instance := MultiMeshInstance3D.new()
	wheel_instance.name = "WheelSet"
	wheel_instance.multimesh = wheel_batch
	wheel_instance.material_override = tire_material
	wheel_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wheel_instance)
	var rim_instance := MultiMeshInstance3D.new()
	rim_instance.name = "MetalWheelHubs"
	rim_instance.multimesh = rim_batch
	rim_instance.material_override = rim_material
	rim_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rim_instance)
