extends Node3D
class_name MetroTransitSystem

const HIGHWAY_CENTER_X := -85.0
const PORTAL_Z := 350.0
const TRACK_LENGTH := PORTAL_Z * 2.0
const TRAVEL_SECONDS := 15.0
const DWELL_SECONDS := 15.0
const TRACK_GAUGE := 0.62
const TRACK_Y := 0.755
const SLEEPER_SPACING := 2.4

var _train: Node3D
var _moving := true
var _direction := 1.0
var _leg_elapsed := 0.0
var _dwell_elapsed := 0.0
var _leg_start_z := -PORTAL_Z

func _ready() -> void:
	_build_track()
	_build_single_train()
	print("[MetroTransitSystem] One metro train online; 15 s travel / 15 s dwell")

func _process(delta: float) -> void:
	if not is_instance_valid(_train):
		return
	if _moving:
		_leg_elapsed = minf(_leg_elapsed + delta, TRAVEL_SECONDS)
		var progress := _leg_elapsed / TRAVEL_SECONDS
		var eased_progress := progress * progress * (3.0 - 2.0 * progress)
		_train.position.z = lerpf(_leg_start_z, -_leg_start_z, eased_progress)
		if _leg_elapsed >= TRAVEL_SECONDS:
			_train.position.z = -_leg_start_z
			_moving = false
			_dwell_elapsed = 0.0
	else:
		_dwell_elapsed += delta
		if _dwell_elapsed >= DWELL_SECONDS:
			_leg_start_z = _train.position.z
			_direction *= -1.0
			_moving = true
			_leg_elapsed = 0.0
			_train.rotation.y = 0.0 if _direction > 0.0 else PI

func _build_track() -> void:
	var rail_material := _make_material(Color("#777C82"), 0.28, 0.72)
	var sleeper_material := _make_material(Color("#51483E"), 0.92, 0.0)
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(0.075, 0.11, TRACK_LENGTH)
	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		rail.name = "MetroRail_%s" % ("Left" if side < 0.0 else "Right")
		rail.mesh = rail_mesh
		rail.position = Vector3(HIGHWAY_CENTER_X + float(side) * TRACK_GAUGE * 0.5, TRACK_Y, 0.0)
		rail.material_override = rail_material
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rail)

	var sleeper_mesh := BoxMesh.new()
	sleeper_mesh.size = Vector3(0.78, 0.12, 0.34)
	var sleepers := MultiMesh.new()
	sleepers.transform_format = MultiMesh.TRANSFORM_3D
	sleepers.mesh = sleeper_mesh
	var sleeper_count := int(ceil(TRACK_LENGTH / SLEEPER_SPACING)) + 1
	sleepers.instance_count = sleeper_count
	for index in range(sleeper_count):
		var z := -PORTAL_Z + minf(float(index) * SLEEPER_SPACING, TRACK_LENGTH)
		sleepers.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(HIGHWAY_CENTER_X, TRACK_Y - 0.075, z)))
	var sleeper_instance := MultiMeshInstance3D.new()
	sleeper_instance.name = "MetroSleepers"
	sleeper_instance.multimesh = sleepers
	sleeper_instance.material_override = sleeper_material
	sleeper_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sleeper_instance)

func _build_single_train() -> void:
	_train = Node3D.new()
	_train.name = "MetroTrain_Single"
	_train.position = Vector3(HIGHWAY_CENTER_X, 0.74, -PORTAL_Z)
	add_child(_train)
	var body_material := _make_material(Color("#DDE6E9"), 0.32, 0.08)
	var lower_material := _make_material(Color("#176A86"), 0.38, 0.12)
	var glass_material := _make_material(Color("#173D50"), 0.18, 0.18)
	var accent_material := _make_material(Color("#F4B942"), 0.35, 0.08)
	var wheel_material := _make_material(Color("#25292C"), 0.72, 0.35)
	_add_train_box("TrainUnderframe", Vector3(0.0, 0.48, 0.0), Vector3(1.05, 0.42, 13.8), lower_material)
	_add_train_box("TrainMainBody", Vector3(0.0, 1.28, 0.0), Vector3(1.22, 1.45, 14.8), body_material)
	_add_train_box("TrainRoof", Vector3(0.0, 2.04, 0.0), Vector3(1.16, 0.12, 13.9), lower_material)
	_add_train_box("TrainFrontNose", Vector3(0.0, 1.12, 7.42), Vector3(1.12, 1.15, 0.75), body_material)
	_add_train_box("TrainRearNose", Vector3(0.0, 1.12, -7.42), Vector3(1.12, 1.15, 0.75), body_material)
	_add_train_box("TrainFrontWindow", Vector3(0.0, 1.55, 7.83), Vector3(0.78, 0.48, 0.035), glass_material)
	_add_train_box("TrainRearWindow", Vector3(0.0, 1.55, -7.83), Vector3(0.78, 0.48, 0.035), glass_material)
	_add_train_box("TrainFrontStripe", Vector3(0.0, 0.73, 7.83), Vector3(0.88, 0.12, 0.04), accent_material)
	for side in [-1.0, 1.0]:
		for window_index in range(6):
			var z := -5.2 + float(window_index) * 2.08
			_add_train_box("PassengerWindow_%s_%d" % [str(side), window_index], Vector3(float(side) * 0.616, 1.55, z), Vector3(0.035, 0.58, 1.22), glass_material)
		for bogie_z in [-5.0, 5.0]:
			_add_train_box("Bogie_%s_%s" % [str(side), str(bogie_z)], Vector3(float(side) * 0.42, 0.18, bogie_z), Vector3(0.18, 0.2, 1.55), lower_material)
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.11
			wheel.bottom_radius = 0.11
			wheel.height = 0.14
			wheel.radial_segments = 12
			var wheel_instance := MeshInstance3D.new()
			wheel_instance.name = "RailWheel_%s_%s" % [str(side), str(bogie_z)]
			wheel_instance.mesh = wheel
			wheel_instance.position = Vector3(float(side) * 0.31, 0.18, bogie_z)
			wheel_instance.rotation.z = PI * 0.5
			wheel_instance.material_override = wheel_material
			wheel_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_train.add_child(wheel_instance)
	_train.rotation.y = 0.0

func _add_train_box(node_name: String, local_position: Vector3, dimensions: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh_instance.mesh = mesh
	mesh_instance.position = local_position
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_train.add_child(mesh_instance)

func _make_material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material
