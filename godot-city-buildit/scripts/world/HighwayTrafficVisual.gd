extends Node3D
## Adaptive, lightweight motorway traffic presentation.
## Vehicles retain lane discipline while independently varying speed, reacting
## to the vehicle ahead, and entering the visible loop at staggered intervals.

const HIGHWAY_CENTER_X := -55.0
const HIGHWAY_HALF_LENGTH := 350.0
const HIGHWAY_SURFACE_Y := 0.164
const HIGHWAY_LANE_OFFSETS: Array[float] = [8.0, 5.0, 2.0]
const HIGHWAY_LANE_SPEED := 26.0
const HIGHWAY_MIN_SPEED := 18.0
const HIGHWAY_MAX_SPEED := 32.0
const HIGHWAY_ACCELERATION := 1.65
const HIGHWAY_BRAKING := 3.8
const HIGHWAY_SAFE_GAP := 22.0
const HIGHWAY_FOLLOW_LOOKAHEAD := 150.0
const VEHICLES_PER_LANE := 2
const VEHICLE_GROUND_Y := 0.19
const LOOP_LENGTH := HIGHWAY_HALF_LENGTH * 2.0 - 16.0

var _vehicles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.randomize()
	_build_fleet()

func get_vehicle_count() -> int:
	return _vehicles.size()

func get_vehicle_position(index: int) -> Vector3:
	if index < 0 or index >= _vehicles.size():
		return Vector3.ZERO
	var vehicle: Dictionary = _vehicles[index]
	var node := vehicle.get("node") as Node3D
	return node.position if is_instance_valid(node) else Vector3.ZERO

func get_vehicle_lane(index: int) -> Dictionary:
	if index < 0 or index >= _vehicles.size():
		return {}
	var vehicle: Dictionary = _vehicles[index]
	return {
		"direction": int(vehicle["direction"]),
		"lane_offset": float(vehicle["lane_offset"]),
		"speed": float(vehicle["speed"]),
		"target_speed": float(vehicle["target_speed"]),
		"lane_index": int(vehicle["lane_index"])
	}

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var safe_delta := minf(delta, 0.1)
	for index in range(_vehicles.size()):
		var vehicle: Dictionary = _vehicles[index]
		var node := vehicle.get("node") as Node3D
		if not is_instance_valid(node):
			continue
		var direction := int(vehicle["direction"])
		var lane_index := int(vehicle["lane_index"])
		var lead := _find_lead_vehicle(index, lane_index, direction)
		var desired_speed := float(vehicle["target_speed"])
		var urgent_braking := false
		if not lead.is_empty():
			var gap := float(lead["gap"])
			var lead_speed := float(lead["speed"])
			var safe_gap := HIGHWAY_SAFE_GAP + float(vehicle["speed"]) * 0.65
			if gap < safe_gap + 30.0:
				var gap_factor := clampf((gap - safe_gap) / 30.0, 0.0, 1.0)
				desired_speed = minf(desired_speed, lerpf(maxf(HIGHWAY_MIN_SPEED, lead_speed - 2.5), float(vehicle["target_speed"]), gap_factor))
				urgent_braking = gap < safe_gap
		var current_speed := float(vehicle["speed"])
		var rate := HIGHWAY_ACCELERATION if desired_speed > current_speed else (7.0 if urgent_braking else HIGHWAY_BRAKING)
		current_speed = move_toward(current_speed, desired_speed, rate * safe_delta)
		vehicle["speed"] = current_speed
		vehicle["decision_timer"] = float(vehicle["decision_timer"]) - safe_delta
		if float(vehicle["decision_timer"]) <= 0.0:
			# Drivers have different preferred speeds and update them at irregular intervals.
			var personality := float(vehicle["personality"])
			vehicle["target_speed"] = clampf(HIGHWAY_LANE_SPEED + _rng.randf_range(-5.0, 5.0) + personality, HIGHWAY_MIN_SPEED, HIGHWAY_MAX_SPEED)
			vehicle["decision_timer"] = _rng.randf_range(2.8, 7.5)
		var next_z := node.position.z + float(direction) * current_speed * safe_delta
		if direction > 0 and next_z > HIGHWAY_HALF_LENGTH - 8.0:
			next_z = -HIGHWAY_HALF_LENGTH + 8.0 + (next_z - (HIGHWAY_HALF_LENGTH - 8.0))
		elif direction < 0 and next_z < -HIGHWAY_HALF_LENGTH + 8.0:
			next_z = HIGHWAY_HALF_LENGTH - 8.0 - ((-HIGHWAY_HALF_LENGTH + 8.0) - next_z)
		node.position.z = next_z
		_vehicles[index] = vehicle

func _find_lead_vehicle(vehicle_index: int, lane_index: int, direction: int) -> Dictionary:
	var source_node := _vehicles[vehicle_index].get("node") as Node3D
	if not is_instance_valid(source_node):
		return {}
	var source_progress := source_node.position.z * float(direction)
	var nearest_gap := HIGHWAY_FOLLOW_LOOKAHEAD
	var nearest_speed := 0.0
	for other_index in range(_vehicles.size()):
		if other_index == vehicle_index:
			continue
		var other: Dictionary = _vehicles[other_index]
		if int(other["direction"]) != direction or int(other["lane_index"]) != lane_index:
			continue
		var other_node := other.get("node") as Node3D
		if not is_instance_valid(other_node):
			continue
		var other_progress := other_node.position.z * float(direction)
		var gap := fposmod(other_progress - source_progress, LOOP_LENGTH)
		if gap > 0.5 and gap < nearest_gap:
			nearest_gap = gap
			nearest_speed = float(other["speed"])
	if nearest_gap >= HIGHWAY_FOLLOW_LOOKAHEAD:
		return {}
	return {"gap": nearest_gap, "speed": nearest_speed}

func _build_fleet() -> void:
	_vehicles.clear()
	var palette: Array[Color] = [
		Color("#D64B3F"), Color("#E5E7E8"), Color("#285E91"),
		Color("#D8B64A"), Color("#3D454B"), Color("#6D9B72")
	]
	var vehicle_index := 0
	for direction in [1, -1]:
		for lane_index in range(HIGHWAY_LANE_OFFSETS.size()):
			var lane_offset := HIGHWAY_LANE_OFFSETS[lane_index]
			for slot in range(VEHICLES_PER_LANE):
				var node := _create_vehicle(palette[vehicle_index % palette.size()], int(direction))
				node.name = "HighwayCar_%02d" % vehicle_index
				var lane_x := HIGHWAY_CENTER_X - lane_offset if direction == 1 else HIGHWAY_CENTER_X + lane_offset
				var base_z := -250.0 if direction == 1 else 250.0
				var lane_z := base_z + float(slot) * 320.0 + _rng.randf_range(-42.0, 42.0)
				node.position = Vector3(lane_x, HIGHWAY_SURFACE_Y, lane_z)
				add_child(node)
				var personality := _rng.randf_range(-2.8, 2.8)
				var cruise_speed := clampf(HIGHWAY_LANE_SPEED + _rng.randf_range(-4.0, 4.0) + personality, HIGHWAY_MIN_SPEED, HIGHWAY_MAX_SPEED)
				_vehicles.append({
					"node": node,
					"direction": int(direction),
					"lane_index": lane_index,
					"lane_offset": lane_offset,
					"speed": cruise_speed,
					"target_speed": cruise_speed,
					"personality": personality,
					"decision_timer": _rng.randf_range(0.5, 5.0)
				})
				vehicle_index += 1

func _create_vehicle(body_color: Color, direction: int) -> Node3D:
	var vehicle := Node3D.new()
	vehicle.rotation.y = PI if direction > 0 else 0.0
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
