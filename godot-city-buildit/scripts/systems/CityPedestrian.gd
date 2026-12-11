class_name CityPedestrian
extends Node3D

var route_points: PackedVector3Array = PackedVector3Array()
var speed: float = 0.85
var _segment_index := 0
var _segment_progress := 0.0
var _walk_clock := 0.0
var _started := false
var _left_leg: MeshInstance3D
var _right_leg: MeshInstance3D
var _left_arm: MeshInstance3D
var _right_arm: MeshInstance3D

func _ready() -> void:
	# Keep pedestrian routing/movement active in headless tests without
	# creating renderer-only body meshes on the dummy backend.
	if DisplayServer.get_name() != "headless":
		_build_human_mesh()
	if route_points.size() < 2:
		queue_free()
		return
	global_position = route_points[0]
	_started = true

func _process(delta: float) -> void:
	if not _started:
		return
	if _segment_index >= route_points.size() - 1:
		_started = false
		queue_free()
		return
	var from_point := route_points[_segment_index]
	var to_point := route_points[_segment_index + 1]
	var segment_length := from_point.distance_to(to_point)
	if segment_length <= 0.001:
		_segment_index += 1
		_segment_progress = 0.0
		return
	var step := minf(speed * delta, segment_length * (1.0 - _segment_progress))
	_segment_progress = minf(1.0, _segment_progress + step / segment_length)
	global_position = from_point.lerp(to_point, _segment_progress)
	var direction := to_point - from_point
	if Vector2(direction.x, direction.z).length_squared() > 0.0001:
		look_at(global_position + Vector3(direction.x, 0.0, direction.z), Vector3.UP)
	if is_instance_valid(_left_leg) and is_instance_valid(_right_leg) and is_instance_valid(_left_arm) and is_instance_valid(_right_arm):
		_walk_clock += delta * speed * 5.5
		var swing := sin(_walk_clock) * 0.42
		_left_leg.rotation.x = swing
		_right_leg.rotation.x = -swing
		_left_arm.rotation.x = -swing * 0.72
		_right_arm.rotation.x = swing * 0.72
	if _segment_progress >= 1.0:
		_segment_index += 1
		_segment_progress = 0.0

func _build_human_mesh() -> void:
	var clothing_palette: Array[Color] = [
		Color("#3E78A8"), Color("#C45D4A"), Color("#5C916B"),
		Color("#B18A45"), Color("#725C9C"), Color("#D0D3D5")
	]
	var clothing := StandardMaterial3D.new()
	clothing.albedo_color = clothing_palette[posmod(get_instance_id(), clothing_palette.size())]
	clothing.roughness = 0.88
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("#D7A47F")
	var trousers := StandardMaterial3D.new()
	trousers.albedo_color = Color("#34414D")
	var body := CapsuleMesh.new()
	body.radius = 0.13
	body.height = 0.48
	_add_mesh("Torso", body, clothing, Vector3(0.0, 0.66, 0.0))
	var head := SphereMesh.new()
	head.radius = 0.105
	head.height = 0.21
	_add_mesh("Head", head, skin, Vector3(0.0, 1.02, 0.0))
	_left_leg = _add_limb("LeftLeg", Vector3(-0.065, 0.30, 0.0), trousers, 0.31)
	_right_leg = _add_limb("RightLeg", Vector3(0.065, 0.30, 0.0), trousers, 0.31)
	_left_arm = _add_limb("LeftArm", Vector3(-0.17, 0.69, 0.0), skin, 0.29)
	_right_arm = _add_limb("RightArm", Vector3(0.17, 0.69, 0.0), skin, 0.29)

func _add_limb(node_name: String, limb_position: Vector3, material: Material, limb_length: float) -> MeshInstance3D:
	var limb_mesh := CapsuleMesh.new()
	limb_mesh.radius = 0.045
	limb_mesh.height = limb_length
	var limb := _add_mesh(node_name, limb_mesh, material, limb_position)
	limb.position.y -= limb_length * 0.32
	return limb

func _add_mesh(node_name: String, mesh: Mesh, material: Material, mesh_position: Vector3) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = mesh_position
	add_child(instance)
	return instance
