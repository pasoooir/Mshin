extends Node

const HIGHWAY_CAR_SCRIPT = preload("res://scripts/systems/TrafficVehicle.gd")
const HIGHWAY_TRAFFIC_RULES = preload("res://scripts/systems/HighwayTrafficRules.gd")
const HIGHWAY_TUNNEL_PORTALS_SCRIPT = preload("res://scripts/world/roads/HighwayTunnelPortals.gd")
const HIGHWAY_CENTER_X: float = -85.0
const CARRIAGEWAY_OFFSET: float = 7.8
const HIGHWAY_LENGTH: float = 700.0
const HIGHWAY_EDGE_Z: float = HIGHWAY_LENGTH * 0.5
const HIGHWAY_SPEED: float = 33.3333333
const HIGHWAY_CRUISE_FACTORS: Array[float] = [0.88, 0.94, 0.91, 0.98, 0.90, 0.96, 0.99, 0.86, 0.95, 0.92, 1.00, 0.89]
const VEHICLES_PER_DIRECTION: int = 12
const TOTAL_HIGHWAY_VEHICLES: int = VEHICLES_PER_DIRECTION * 2
const HIGHWAY_CAR_SCENE_PATH: String = "res://assets/3d/cars/Low_Poly_City_Cars.fbx"
const LANE_OFFSETS: Array[float] = [-5.55, -1.85, 1.85, 5.55]

var _fleet: Array[TrafficVehicle] = []
var _vehicle_data: Dictionary = {}
var _enabled: bool = true
var _diagnostic_elapsed: float = 0.0
var _distance_by_direction: Dictionary = {-1: 0.0, 1: 0.0}
var _highway_car_template_attempted: bool = false
var _highway_car_template: Dictionary = {}
var _highway_car_materials: Dictionary = {}


## Loads the FBX asset pack once and retains only one complete vehicle mesh.
## Each live car gets a lightweight MeshInstance3D that shares the imported Mesh.
func get_highway_car_visual_template() -> Dictionary:
	if not _highway_car_template.is_empty():
		return _highway_car_template
	if _highway_car_template_attempted:
		return {}
	_highway_car_template_attempted = true
	if not ResourceLoader.exists(HIGHWAY_CAR_SCENE_PATH):
		push_error("[HighwayTrafficManager] Missing highway car asset: " + HIGHWAY_CAR_SCENE_PATH)
		return {}
	StartupProfiler.begin_stage("asset.highway_car_resource_load")
	var packed_scene := ResourceLoader.load(HIGHWAY_CAR_SCENE_PATH) as PackedScene
	StartupProfiler.end_stage("asset.highway_car_resource_load", {"path": HIGHWAY_CAR_SCENE_PATH, "loaded": packed_scene != null})
	if packed_scene == null:
		push_error("[HighwayTrafficManager] Highway car FBX did not import as a PackedScene.")
		return {}
	StartupProfiler.begin_stage("asset.highway_car_template_extract")
	var imported_model := packed_scene.instantiate() as Node3D
	if imported_model == null:
		StartupProfiler.end_stage("asset.highway_car_template_extract", {"success": false})
		push_error("[HighwayTrafficManager] Highway car FBX root must be Node3D.")
		return {}
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_highway_template_meshes(imported_model, mesh_nodes)
	var selected_mesh: MeshInstance3D = null
	var selected_bounds := AABB()
	var selected_extent := 0.0
	var selected_transform := Transform3D.IDENTITY
	for mesh_instance in mesh_nodes:
		if mesh_instance.mesh == null or mesh_instance.mesh.get_surface_count() == 0:
			continue
		var relative_transform := _get_template_relative_transform(imported_model, mesh_instance)
		var mesh_bounds: AABB = mesh_instance.mesh.get_aabb() * relative_transform
		var horizontal_extent := maxf(mesh_bounds.size.x, mesh_bounds.size.z)
		var horizontal_minor := minf(mesh_bounds.size.x, mesh_bounds.size.z)
		if mesh_bounds.size.y < 0.12 or horizontal_extent < 0.5 or horizontal_minor < 0.15:
			continue
		if horizontal_extent > selected_extent:
			selected_extent = horizontal_extent
			selected_mesh = mesh_instance
			selected_bounds = mesh_bounds
			selected_transform = relative_transform
	if selected_mesh == null or selected_bounds.size.length_squared() <= 0.0001:
		imported_model.free()
		StartupProfiler.end_stage("asset.highway_car_template_extract", {"success": false, "source_mesh_nodes": mesh_nodes.size()})
		push_error("[HighwayTrafficManager] FBX car pack contains no usable individual vehicle mesh.")
		return {}
	var selected_mesh_name := selected_mesh.name
	_highway_car_template = {
		"mesh": selected_mesh.mesh,
		"transform": selected_transform,
		"bounds": selected_bounds,
		"source_mesh_nodes": mesh_nodes.size()
	}
	imported_model.free()
	StartupProfiler.end_stage("asset.highway_car_template_extract", {
		"success": true,
		"source_mesh_nodes": mesh_nodes.size(),
		"selected_mesh": selected_mesh_name
	})
	print("[HighwayTrafficManager] Shared FBX car template ready; source_mesh_nodes=%d selected=%s" % [mesh_nodes.size(), selected_mesh_name])
	return _highway_car_template



func get_highway_car_material(direction: int) -> StandardMaterial3D:
	var material_key := -1 if direction < 0 else 1
	if _highway_car_materials.has(material_key):
		return _highway_car_materials[material_key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#FFB52E") if material_key < 0 else Color("#32C9F4")
	material.roughness = 0.72
	material.metallic = 0.08
	_highway_car_materials[material_key] = material
	return material


func _collect_highway_template_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		output.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_highway_template_meshes(child, output)


func _get_template_relative_transform(root: Node3D, node: Node3D) -> Transform3D:
	var relative := Transform3D.IDENTITY
	var current: Node = node
	while current != root:
		if current is Node3D:
			relative = (current as Node3D).transform * relative
		current = current.get_parent()
		if current == null:
			return Transform3D.IDENTITY
	return relative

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
	# Calculate every follower's gap from the same frame snapshot before any
	# vehicle moves. This avoids update-order advantages inside the fleet loop.
	var frame_speeds: Dictionary = {}
	for vehicle in _fleet:
		if not is_instance_valid(vehicle) or vehicle.is_queued_for_deletion():
			continue
		var data: Dictionary = _vehicle_data.get(vehicle.get_instance_id(), {})
		if data.is_empty():
			continue
		var direction := int(data.get("direction", 1))
		if not _is_vehicle_inside_legal_carriageway(vehicle, direction):
			_retire_guardrail_violation(vehicle)
			continue
		var lane := int(data.get("lane", 0))
		_update_lane_choice(vehicle, data, direction, lane)
		data = _vehicle_data.get(vehicle.get_instance_id(), data)
		lane = int(data.get("lane", lane))
		var cruise_speed := HIGHWAY_SPEED * float(data.get("speed_factor", 1.0))
		var forward_gap := _get_forward_gap(vehicle, direction, lane)
		var safe_target := HIGHWAY_TRAFFIC_RULES.calculate_safe_highway_speed(cruise_speed, forward_gap)
		var previous_speed := float(data.get("current_speed", cruise_speed))
		# Braking is immediate when headway shrinks; acceleration is deliberately
		# slower so a vehicle cannot surge into a newly formed queue.
		var next_speed := safe_target if safe_target < previous_speed else move_toward(previous_speed, safe_target, 2.0 * delta)
		frame_speeds[vehicle.get_instance_id()] = next_speed
	for vehicle in _fleet:
		if not is_instance_valid(vehicle) or vehicle.is_queued_for_deletion():
			continue
		var vehicle_id := vehicle.get_instance_id()
		var data: Dictionary = _vehicle_data.get(vehicle_id, {})
		if data.is_empty():
			continue
		var direction := int(data.get("direction", 1))
		var speed := float(frame_speeds.get(vehicle_id, 0.0))
		data["current_speed"] = speed
		_vehicle_data[vehicle_id] = data
		_distance_by_direction[direction] = float(_distance_by_direction.get(direction, 0.0)) + speed * delta
		vehicle.position.z += float(direction) * speed * delta
		var lane_change_from := int(data.get("lane_change_from", -1))
		if lane_change_from >= 0:
			var elapsed := float(data.get("lane_change_elapsed", 0.0)) + delta
			var duration := 1.35
			var blend := smoothstep(0.0, 1.0, clampf(elapsed / duration, 0.0, 1.0))
			vehicle.position.x = lerpf(float(data.get("lane_change_start_x", vehicle.position.x)), float(data.get("lane_change_target_x", vehicle.position.x)), blend)
			if elapsed >= duration:
				vehicle.position.x = float(data.get("lane_change_target_x", vehicle.position.x))
				data["lane_change_from"] = -1
				data["lane_change_elapsed"] = 0.0
			else:
				data["lane_change_elapsed"] = elapsed
		if not _is_vehicle_inside_legal_carriageway(vehicle, direction):
			_retire_guardrail_violation(vehicle)
			continue
		_vehicle_data[vehicle_id] = data
		var reached_end := vehicle.position.z >= HIGHWAY_EDGE_Z if direction > 0 else vehicle.position.z <= -HIGHWAY_EDGE_Z
		if reached_end:
			vehicle.position.z = -HIGHWAY_EDGE_Z if direction > 0 else HIGHWAY_EDGE_Z
		vehicle.look_at(vehicle.position + Vector3(0.0, 0.0, float(direction)), Vector3.UP)
		vehicle.set_highway_tunnel_hidden(HIGHWAY_TUNNEL_PORTALS_SCRIPT.is_inside_tunnel(vehicle.position.z))
	_prune_fleet()
	_diagnostic_elapsed += delta
	if _diagnostic_elapsed >= 5.0:
		_diagnostic_elapsed = 0.0
		print("[HighwayTrafficManager][VisualAcceptance] %s" % JSON.stringify(get_visual_fleet_diagnostics()))

func _get_forward_gap(vehicle: TrafficVehicle, direction: int, lane: int) -> float:
	var current_progress := _get_longitudinal_progress(vehicle.position.z, direction)
	var nearest_gap := HIGHWAY_LENGTH
	for other in _fleet:
		if other == vehicle or not is_instance_valid(other) or other.is_queued_for_deletion():
			continue
		var other_data: Dictionary = _vehicle_data.get(other.get_instance_id(), {})
		if int(other_data.get("direction", 0)) != direction:
			continue
		if int(other_data.get("lane", -1)) != lane and int(other_data.get("lane_change_from", -1)) != lane:
			continue
		var other_progress := _get_longitudinal_progress(other.position.z, direction)
		var gap := fposmod(other_progress - current_progress, HIGHWAY_LENGTH)
		if gap > 0.01:
			nearest_gap = minf(nearest_gap, gap)
	return nearest_gap

func _get_rear_gap(vehicle: TrafficVehicle, direction: int, lane: int) -> float:
	var current_progress := _get_longitudinal_progress(vehicle.position.z, direction)
	var nearest_gap := HIGHWAY_LENGTH
	for other in _fleet:
		if other == vehicle or not is_instance_valid(other) or other.is_queued_for_deletion():
			continue
		var other_data: Dictionary = _vehicle_data.get(other.get_instance_id(), {})
		if int(other_data.get("direction", 0)) != direction:
			continue
		if int(other_data.get("lane", -1)) != lane and int(other_data.get("lane_change_from", -1)) != lane:
			continue
		var other_progress := _get_longitudinal_progress(other.position.z, direction)
		var gap := fposmod(current_progress - other_progress, HIGHWAY_LENGTH)
		if gap > 0.01:
			nearest_gap = minf(nearest_gap, gap)
	return nearest_gap

func _update_lane_choice(vehicle: TrafficVehicle, data: Dictionary, direction: int, lane: int) -> void:
	# A vehicle already crossing lane markings must finish that maneuver before
	# considering another one. During the transition it occupies both lanes.
	if int(data.get("lane_change_from", -1)) >= 0:
		return
	var preferred_lane := int(data.get("preferred_lane", lane))
	var target_lane := -1
	if lane != preferred_lane:
		var preferred_front := _get_forward_gap(vehicle, direction, preferred_lane)
		var preferred_rear := _get_rear_gap(vehicle, direction, preferred_lane)
		if HIGHWAY_TRAFFIC_RULES.can_return_to_preferred_lane(preferred_front, preferred_rear):
			target_lane = preferred_lane
	else:
		var current_front := _get_forward_gap(vehicle, direction, lane)
		var passing_lane := lane + 1 if direction > 0 else lane - 1
		if passing_lane >= 0 and passing_lane < LANE_OFFSETS.size():
			var passing_front := _get_forward_gap(vehicle, direction, passing_lane)
			var passing_rear := _get_rear_gap(vehicle, direction, passing_lane)
			target_lane = HIGHWAY_TRAFFIC_RULES.choose_overtaking_lane(lane, direction, current_front, passing_front, passing_rear, LANE_OFFSETS.size())
	if target_lane < 0 or target_lane == lane:
		return
	var carriageway_center := HIGHWAY_CENTER_X + float(direction) * CARRIAGEWAY_OFFSET
	var target_x := carriageway_center + LANE_OFFSETS[target_lane]
	if not _is_vehicle_center_inside_legal_carriageway(target_x, direction):
		return
	data["lane_change_from"] = lane
	data["lane_change_elapsed"] = 0.0
	data["lane_change_start_x"] = vehicle.position.x
	data["lane_change_target_x"] = target_x
	data["lane"] = target_lane
	_vehicle_data[vehicle.get_instance_id()] = data

func _is_vehicle_inside_legal_carriageway(vehicle: TrafficVehicle, direction: int) -> bool:
	if not is_instance_valid(vehicle):
		return false
	return _is_vehicle_center_inside_legal_carriageway(vehicle.global_position.x, direction)


func _is_vehicle_center_inside_legal_carriageway(world_x: float, direction: int) -> bool:
	return HIGHWAY_TRAFFIC_RULES.is_vehicle_center_inside_carriageway(
		world_x,
		direction,
		HIGHWAY_CENTER_X,
		CARRIAGEWAY_OFFSET,
		14.8,
		0.8,
		1.8,
		HIGHWAY_TRAFFIC_RULES.HIGHWAY_EDGE_CLEARANCE
	)


func _retire_guardrail_violation(vehicle: TrafficVehicle) -> void:
	if not is_instance_valid(vehicle):
		return
	push_warning("[HighwayTrafficManager] Retiring %s: vehicle footprint entered the central guardrail keep-out zone." % vehicle.name)
	_vehicle_data.erase(vehicle.get_instance_id())
	if not vehicle.is_queued_for_deletion():
		vehicle.queue_free()


func _get_longitudinal_progress(world_z: float, direction: int) -> float:
	var progress := world_z + HIGHWAY_EDGE_Z if direction > 0 else HIGHWAY_EDGE_Z - world_z
	return clampf(progress, 0.0, HIGHWAY_LENGTH)

func _populate_initial_fleet() -> void:
	if not _fleet.is_empty():
		return
	var world := _get_world_parent()
	if world == null:
		return
	StartupProfiler.begin_stage("traffic.highway_fleet_initial")
	for direction in [-1, 1]:
		var carriageway_center := HIGHWAY_CENTER_X + float(direction) * CARRIAGEWAY_OFFSET
		for index in range(VEHICLES_PER_DIRECTION):
			var lane_index := index % LANE_OFFSETS.size()
			var lane_offset := LANE_OFFSETS[lane_index]
			var lane_world_x := carriageway_center + lane_offset
			if not _is_vehicle_center_inside_legal_carriageway(lane_world_x, direction):
				push_error("[HighwayTrafficManager] Refusing initial spawn outside a legal carriageway lane.")
				continue
			var z_fraction := float(index) / float(VEHICLES_PER_DIRECTION)
			var z_position := -HIGHWAY_EDGE_Z + z_fraction * HIGHWAY_LENGTH if direction > 0 else HIGHWAY_EDGE_Z - z_fraction * HIGHWAY_LENGTH
			var vehicle := HIGHWAY_CAR_SCRIPT.new() as TrafficVehicle
			vehicle.name = "MotorwayCar_%s_%02d" % ["Eastbound" if direction > 0 else "Westbound", index + 1]
			vehicle.vehicle_kind = "highway"
			vehicle.highway_direction = direction
			vehicle.ground_height = 0.19
			vehicle.position = Vector3(lane_world_x, 0.19, z_position)
			world.add_child(vehicle)
			vehicle.set_highway_tunnel_hidden(HIGHWAY_TUNNEL_PORTALS_SCRIPT.is_inside_tunnel(z_position))
			vehicle.look_at(vehicle.position + Vector3(0.0, 0.0, float(direction)), Vector3.UP)
			_fleet.append(vehicle)
			_vehicle_data[vehicle.get_instance_id()] = {
				"direction": direction,
				"lane": lane_index,
				"preferred_lane": lane_index,
				"lane_change_from": -1,
				"lane_change_elapsed": 0.0,
				"speed_factor": HIGHWAY_CRUISE_FACTORS[index],
				"current_speed": HIGHWAY_SPEED * HIGHWAY_CRUISE_FACTORS[index]
			}
	StartupProfiler.end_stage("traffic.highway_fleet_initial", {"vehicles": _fleet.size(), "per_direction": VEHICLES_PER_DIRECTION})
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
			# Restore the fleet in the least-populated lane and place the new
			# vehicle halfway through that lane's largest circular gap. Never
			# respawn a replacement on top of a car at the motorway boundary.
			var lane_index := _get_least_populated_lane(direction)
			var spawn_z := _get_largest_lane_gap_spawn_z(direction, lane_index)
			var center_x := HIGHWAY_CENTER_X + float(direction) * CARRIAGEWAY_OFFSET
			var lane_world_x := center_x + LANE_OFFSETS[lane_index]
			if not _is_vehicle_center_inside_legal_carriageway(lane_world_x, direction):
				push_error("[HighwayTrafficManager] Refusing replacement spawn outside a legal carriageway lane.")
				break
			var vehicle := HIGHWAY_CAR_SCRIPT.new() as TrafficVehicle
			vehicle.name = "MotorwayReplacement_%s_%02d" % ["Eastbound" if direction > 0 else "Westbound", int(counts[direction]) + 1]
			vehicle.vehicle_kind = "highway"
			vehicle.highway_direction = direction
			vehicle.ground_height = 0.19
			vehicle.position = Vector3(lane_world_x, 0.19, spawn_z)
			world.add_child(vehicle)
			vehicle.set_highway_tunnel_hidden(HIGHWAY_TUNNEL_PORTALS_SCRIPT.is_inside_tunnel(spawn_z))
			vehicle.look_at(vehicle.position + Vector3(0.0, 0.0, float(direction)), Vector3.UP)
			_fleet.append(vehicle)
			var speed_factor := HIGHWAY_CRUISE_FACTORS[posmod(int(counts[direction]), HIGHWAY_CRUISE_FACTORS.size())]
			_vehicle_data[vehicle.get_instance_id()] = {
				"direction": direction,
				"lane": lane_index,
				"preferred_lane": lane_index,
				"lane_change_from": -1,
				"lane_change_elapsed": 0.0,
				"speed_factor": speed_factor,
				"current_speed": HIGHWAY_SPEED * speed_factor
			}
			counts[direction] = int(counts[direction]) + 1

func _get_least_populated_lane(direction: int) -> int:
	var lane_counts: Array[int] = []
	lane_counts.resize(LANE_OFFSETS.size())
	lane_counts.fill(0)
	for vehicle in _fleet:
		if not is_instance_valid(vehicle) or vehicle.is_queued_for_deletion():
			continue
		var data: Dictionary = _vehicle_data.get(vehicle.get_instance_id(), {})
		if int(data.get("direction", 0)) != direction:
			continue
		var lane := clampi(int(data.get("lane", 0)), 0, LANE_OFFSETS.size() - 1)
		lane_counts[lane] += 1
	var selected_lane := 0
	for lane in range(1, lane_counts.size()):
		if lane_counts[lane] < lane_counts[selected_lane]:
			selected_lane = lane
	return selected_lane

func _get_largest_lane_gap_spawn_z(direction: int, lane: int) -> float:
	var progress_positions: Array[float] = []
	for vehicle in _fleet:
		if not is_instance_valid(vehicle) or vehicle.is_queued_for_deletion():
			continue
		var data: Dictionary = _vehicle_data.get(vehicle.get_instance_id(), {})
		if int(data.get("direction", 0)) != direction or int(data.get("lane", -1)) != lane:
			continue
		progress_positions.append(_get_longitudinal_progress(vehicle.position.z, direction))
	if progress_positions.is_empty():
		return -HIGHWAY_EDGE_Z if direction > 0 else HIGHWAY_EDGE_Z
	progress_positions.sort()
	var largest_gap := -1.0
	var spawn_progress := 0.0
	for index in range(progress_positions.size()):
		var current_progress := progress_positions[index]
		var next_index := (index + 1) % progress_positions.size()
		var next_progress := progress_positions[next_index]
		var gap := next_progress - current_progress
		if next_index == 0:
			gap += HIGHWAY_LENGTH
		if gap > largest_gap:
			largest_gap = gap
			spawn_progress = fposmod(current_progress + gap * 0.5, HIGHWAY_LENGTH)
	return spawn_progress - HIGHWAY_EDGE_Z if direction > 0 else HIGHWAY_EDGE_Z - spawn_progress


func get_visual_fleet_diagnostics() -> Dictionary:
	var eastbound := 0
	var westbound := 0
	var renderable := 0
	var visible_in_tree := 0
	var visible_meshes := 0
	var missing_visuals: Array[String] = []
	var lane_violations: Array[String] = []
	var guardrail_violations: Array[String] = []
	var tunnel_hidden := 0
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
		var expected_tunnel_occlusion := bool(visual.get("tunnel_hidden", false))
		if bool(visual.get("visible", false)):
			visible_in_tree += 1
		elif not expected_tunnel_occlusion:
			# A hidden model is valid only when the vehicle has entered a tunnel.
			missing_visuals.append(vehicle.name)
		if not _is_vehicle_inside_legal_carriageway(vehicle, direction):
			guardrail_violations.append(vehicle.name)
		if expected_tunnel_occlusion:
			tunnel_hidden += 1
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
		"guardrail_violations": guardrail_violations,
		"tunnel_hidden": tunnel_hidden,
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
