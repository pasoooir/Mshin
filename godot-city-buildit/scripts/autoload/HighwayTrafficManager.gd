extends Node

const HIGHWAY_CAR_SCRIPT = preload("res://scripts/systems/TrafficVehicle.gd")
const HIGHWAY_CENTER_X: float = -85.0
const CARRIAGEWAY_OFFSET: float = 7.8
const HIGHWAY_LENGTH: float = 700.0
const HIGHWAY_EDGE_Z: float = HIGHWAY_LENGTH * 0.5
const HIGHWAY_SPEED: float = 33.3333333
const VEHICLES_PER_DIRECTION: int = 12
const TOTAL_HIGHWAY_VEHICLES: int = VEHICLES_PER_DIRECTION * 2
const LANE_OFFSETS: Array[float] = [-5.55, -1.85, 1.85, 5.55]

var _fleet: Array[TrafficVehicle] = []
var _vehicle_data: Dictionary = {}
var _enabled: bool = true
var _diagnostic_elapsed: float = 0.0
var _distance_by_direction: Dictionary = {-1: 0.0, 1: 0.0}

func _ready() -> void:
	print("[HighwayTrafficManager] Independent two-way motorway fleet online")
	call_deferred("_populate_initial_fleet")

func _process(delta: float) -> void:
	if not _enabled:
		return
	# The main scene may become current after this autoload's _ready() runs.
	# Retry the evenly spaced initial layout once the playable world is ready.
	if _fleet.is_empty():
		_populate_initial_fleet()
		if _fleet.is_empty():
			return
	for vehicle in _fleet:
		if not is_instance_valid(vehicle) or vehicle.is_queued_for_deletion():
			continue
		var data: Dictionary = _vehicle_data.get(vehicle.get_instance_id(), {})
		if data.is_empty():
			continue
		var direction := int(data.get("direction", 1))
		_distance_by_direction[direction] = float(_distance_by_direction.get(direction, 0.0)) + HIGHWAY_SPEED * delta
		vehicle.position.z += float(direction) * HIGHWAY_SPEED * delta
		var reached_end := vehicle.position.z >= HIGHWAY_EDGE_Z if direction > 0 else vehicle.position.z <= -HIGHWAY_EDGE_Z
		if reached_end:
			vehicle.position.z = -HIGHWAY_EDGE_Z if direction > 0 else HIGHWAY_EDGE_Z
		vehicle.look_at(vehicle.position + Vector3(0.0, 0.0, float(direction)), Vector3.UP)
	_prune_fleet()
	_diagnostic_elapsed += delta
	if _diagnostic_elapsed >= 5.0:
		_diagnostic_elapsed = 0.0
		print("[HighwayTrafficManager][VisualAcceptance] %s" % JSON.stringify(get_visual_fleet_diagnostics()))

func _populate_initial_fleet() -> void:
	if not _fleet.is_empty():
		return
	var world := _get_world_parent()
	if world == null:
		return
	for direction in [-1, 1]:
		var carriageway_center := HIGHWAY_CENTER_X + float(direction) * CARRIAGEWAY_OFFSET
		for index in range(VEHICLES_PER_DIRECTION):
			var lane_index := index % LANE_OFFSETS.size()
			var lane_offset := LANE_OFFSETS[lane_index]
			var z_fraction := float(index) / float(VEHICLES_PER_DIRECTION)
			var z_position := -HIGHWAY_EDGE_Z + z_fraction * HIGHWAY_LENGTH if direction > 0 else HIGHWAY_EDGE_Z - z_fraction * HIGHWAY_LENGTH
			var vehicle := HIGHWAY_CAR_SCRIPT.new() as TrafficVehicle
			vehicle.name = "MotorwayCar_%s_%02d" % ["Eastbound" if direction > 0 else "Westbound", index + 1]
			vehicle.vehicle_kind = "highway"
			vehicle.highway_direction = direction
			vehicle.ground_height = 0.19
			vehicle.position = Vector3(carriageway_center + lane_offset, 0.19, z_position)
			world.add_child(vehicle)
			vehicle.look_at(vehicle.position + Vector3(0.0, 0.0, float(direction)), Vector3.UP)
			_fleet.append(vehicle)
			_vehicle_data[vehicle.get_instance_id()] = {"direction": direction, "lane": lane_index}
	print("[HighwayTrafficManager] Spawned %d independent motorway vehicles (%d per direction)" % [TOTAL_HIGHWAY_VEHICLES, VEHICLES_PER_DIRECTION])
	call_deferred("_log_visual_fleet_diagnostics")

func _log_visual_fleet_diagnostics() -> void:
	await get_tree().process_frame
	print("[HighwayTrafficManager][VisualAcceptance] %s" % JSON.stringify(get_visual_fleet_diagnostics()))

func _get_world_parent() -> Node3D:
	# This autoload also exists while isolated smoke-test scenes are running.
	# Never attach imported FBX vehicles to those temporary scenes: doing so
	# creates renderer resources during test teardown and can crash Godot 4.3.
	# Highway traffic belongs exclusively to the actual playable main scene.
	var current := get_tree().current_scene
	if current == null or current.scene_file_path != "res://scenes/main.tscn":
		return null
	var world := current.get_node_or_null("World") as Node3D
	return world if world != null else current

func _prune_fleet() -> void:
	var valid: Array[TrafficVehicle] = []
	for vehicle in _fleet:
		if is_instance_valid(vehicle) and not vehicle.is_queued_for_deletion():
			valid.append(vehicle)
		else:
			_vehicle_data.erase(vehicle.get_instance_id() if is_instance_valid(vehicle) else 0)
	_fleet = valid
	if _fleet.size() < TOTAL_HIGHWAY_VEHICLES:
		_populate_missing_vehicles()

func _populate_missing_vehicles() -> void:
	var world := _get_world_parent()
	if world == null:
		return
	var counts := {-1: 0, 1: 0}
	for vehicle in _fleet:
		var data: Dictionary = _vehicle_data.get(vehicle.get_instance_id(), {})
		var direction := int(data.get("direction", 1))
		counts[direction] = int(counts[direction]) + 1
	for direction in [-1, 1]:
		while int(counts[direction]) < VEHICLES_PER_DIRECTION:
			var lane_index := int(counts[direction]) % LANE_OFFSETS.size()
			var center_x := HIGHWAY_CENTER_X + float(direction) * CARRIAGEWAY_OFFSET
			var vehicle := HIGHWAY_CAR_SCRIPT.new() as TrafficVehicle
			vehicle.name = "MotorwayReplacement_%s_%02d" % ["Eastbound" if direction > 0 else "Westbound", int(counts[direction]) + 1]
			vehicle.vehicle_kind = "highway"
			vehicle.highway_direction = direction
			vehicle.ground_height = 0.19
			vehicle.position = Vector3(center_x + LANE_OFFSETS[lane_index], 0.19, -HIGHWAY_EDGE_Z if direction > 0 else HIGHWAY_EDGE_Z)
			world.add_child(vehicle)
			vehicle.look_at(vehicle.position + Vector3(0.0, 0.0, float(direction)), Vector3.UP)
			_fleet.append(vehicle)
			_vehicle_data[vehicle.get_instance_id()] = {"direction": direction, "lane": lane_index}
			counts[direction] = int(counts[direction]) + 1


func get_visual_fleet_diagnostics() -> Dictionary:
	var eastbound := 0
	var westbound := 0
	var renderable := 0
	var visible_in_tree := 0
	var visible_meshes := 0
	var missing_visuals: Array[String] = []
	var lane_violations: Array[String] = []
	var projected_vehicles: Array[Dictionary] = []
	var camera := get_viewport().get_camera_3d()
	for vehicle in _fleet:
		if not is_instance_valid(vehicle) or vehicle.is_queued_for_deletion():
			continue
		var data: Dictionary = _vehicle_data.get(vehicle.get_instance_id(), {})
		var direction := int(data.get("direction", 0))
		if direction > 0:
			eastbound += 1
		else:
			westbound += 1
		var visual: Dictionary = vehicle.get_highway_visual_diagnostics()
		if projected_vehicles.size() < 24:
			var screen_position := Vector2(-1.0, -1.0)
			var camera_depth := -1.0
			var in_front := false
			if camera != null:
				screen_position = camera.unproject_position(vehicle.global_position + Vector3.UP * 0.65)
				camera_depth = -(camera.global_transform.affine_inverse() * vehicle.global_position).z
				in_front = not camera.is_position_behind(vehicle.global_position)
			projected_vehicles.append({"id": vehicle.name, "world": {"x": vehicle.global_position.x, "y": vehicle.global_position.y, "z": vehicle.global_position.z}, "screen": {"x": screen_position.x, "y": screen_position.y}, "direction": direction, "depth": camera_depth, "in_front": in_front, "mesh_visible": bool(visual.get("mesh_visible", false)), "mesh_bounds": {"x": float(visual.get("mesh_bounds", Vector3.ZERO).x), "y": float(visual.get("mesh_bounds", Vector3.ZERO).y), "z": float(visual.get("mesh_bounds", Vector3.ZERO).z)}})
		visible_meshes += int(visual.get("mesh_count", 0))
		if bool(visual.get("ready", false)) and int(visual.get("mesh_count", 0)) > 0:
			renderable += 1
		if bool(visual.get("visible", false)):
			visible_in_tree += 1
		else:
			missing_visuals.append(vehicle.name)
		var expected_center := HIGHWAY_CENTER_X + float(direction) * CARRIAGEWAY_OFFSET
		var expected_lane := LANE_OFFSETS
		var lateral := absf(vehicle.global_position.x - expected_center)
		if lateral > expected_lane[expected_lane.size() - 1] + 0.75:
			lane_violations.append(vehicle.name)
	return {
		"active": _fleet.size(),
		"eastbound": eastbound,
		"westbound": westbound,
		"renderable": renderable,
		"visible_in_tree": visible_in_tree,
		"visible_meshes": visible_meshes,
		"eastbound_distance": float(_distance_by_direction.get(1, 0.0)),
		"westbound_distance": float(_distance_by_direction.get(-1, 0.0)),
		"missing_visuals": missing_visuals,
		"lane_violations": lane_violations,
		"viewport_size": {"x": get_viewport().get_visible_rect().size.x, "y": get_viewport().get_visible_rect().size.y},
		"projected_vehicles": projected_vehicles
	}

func get_active_count() -> int:
	_prune_fleet()
	return _fleet.size()

func clear_active_vehicles() -> void:
	for vehicle in _fleet:
		if is_instance_valid(vehicle) and not vehicle.is_queued_for_deletion():
			vehicle.queue_free()
	_fleet.clear()
	_vehicle_data.clear()
