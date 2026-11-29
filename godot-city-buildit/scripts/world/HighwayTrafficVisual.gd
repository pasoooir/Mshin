extends Node3D
## Lightweight, deterministic motorway traffic presentation.
## Vehicles stay inside the six marked motorway lanes and loop at the visible
## ends of the highway. This is visual highway traffic, not city route AI.

const HIGHWAY_CENTER_X := -55.0
const HIGHWAY_HALF_LENGTH := 350.0
const HIGHWAY_SURFACE_Y := 0.164
const HIGHWAY_LANE_OFFSETS: Array[float] = [8.0, 5.0, 2.0]
const HIGHWAY_LANE_SPEED := 26.0
const VEHICLES_PER_LANE := 2
const VEHICLE_GROUND_Y := 0.19

var _vehicles: Array[Dictionary] = []

func _ready() -> void:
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
		"speed": float(vehicle["speed"])
	}

func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	for vehicle in _vehicles:
		var node := vehicle.get("node") as Node3D
		if not is_instance_valid(node):
			continue
		var direction := int(vehicle["direction"])
		node.position.z += float(direction) * float(vehicle["speed"]) * delta
		if node.position.z > HIGHWAY_HALF_LENGTH - 8.0:
			node.position.z = -HIGHWAY_HALF_LENGTH + 8.0
		elif node.position.z < -HIGHWAY_HALF_LENGTH + 8.0:
			node.position.z = HIGHWAY_HALF_LENGTH - 8.0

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
				var lane_z := -250.0 + float(slot) * 320.0 if direction == 1 else 250.0 - float(slot) * 320.0
				node.position = Vector3(lane_x, HIGHWAY_SURFACE_Y, lane_z)
				add_child(node)
				_vehicles.append({
					"node": node,
					"direction": int(direction),
					"lane_index": lane_index,
					"lane_offset": lane_offset,
					"speed": HIGHWAY_LANE_SPEED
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
	_add_box(vehicle, "Body", Vector3(1.12, 0.38, 2.28), Vector3(0.0, 0.36, 0.0), body_material)
	_add_box(vehicle, "Cabin", Vector3(0.91, 0.39, 1.12), Vector3(0.0, 0.72, 0.08), glass_material)
	_add_box(vehicle, "Hood", Vector3(0.94, 0.13, 0.58), Vector3(0.0, 0.57, -0.72), body_material)
	_add_box(vehicle, "FrontBumper", Vector3(1.02, 0.11, 0.10), Vector3(0.0, 0.23, -1.12), tire_material)
	_add_box(vehicle, "RearBumper", Vector3(1.02, 0.11, 0.10), Vector3(0.0, 0.23, 1.12), tire_material)
	for side in [-1.0, 1.0]:
		_add_box(vehicle, "Headlight", Vector3(0.16, 0.09, 0.035), Vector3(side * 0.36, 0.42, -1.145), headlight_material)
		_add_box(vehicle, "TailLight", Vector3(0.16, 0.09, 0.035), Vector3(side * 0.36, 0.42, 1.145), tail_material)
		for axle_z in [-0.70, 0.70]:
			var wheel := MeshInstance3D.new()
			wheel.name = "Wheel"
			var wheel_mesh := CylinderMesh.new()
			wheel_mesh.top_radius = 0.22
			wheel_mesh.bottom_radius = 0.22
			wheel_mesh.height = 0.16
			wheel.mesh = wheel_mesh
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(side * 0.55, 0.22, axle_z)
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
