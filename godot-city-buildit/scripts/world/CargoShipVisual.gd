extends Node3D

enum VoyageState { APPROACHING, BERTHED, UNLOADING, DEPARTING, WAITING, RETURNING }

const DOCK_X := 195.0
const OFFSHORE_X := 238.0
const DEPARTURE_X := 1260.0
const ROUTE_Z := -22.0
const SAIL_SPEED := 12.0
const EXIT_SPEED := 30.0
const WALK_SPEED := 2.8
const PASSENGER_COUNT := 8
const UNLOAD_INTERVAL := 0.52
const TERMINAL_X := 153.5
const CARGO_SHIP_SCENE := "res://assets/3d/cargo_ship.glb"

var _state: VoyageState = VoyageState.APPROACHING
var _state_timer := 0.0
var _unload_timer := 0.0
var _passengers_waiting: Array[Node3D] = []
var _passenger_walkers: Array[Dictionary] = []
var _unloaded_total := 0
var _voyage_count := 0
var _last_voyage_unloaded_count := 0
var _has_exited_open_sea := false

func _ready() -> void:
	position = Vector3(OFFSHORE_X, 0.12, ROUTE_Z)
	if DisplayServer.get_name() == "headless":
		_build_passengers()
		set_process(false)
		return
	_build_ship()
	_build_passengers()
	rotation.y = 0.0

func _process(delta: float) -> void:
	match _state:
		VoyageState.APPROACHING:
			position.x = move_toward(position.x, DOCK_X, SAIL_SPEED * delta)
			if is_equal_approx(position.x, DOCK_X):
				_state = VoyageState.BERTHED
				_state_timer = 0.65
				_voyage_count += 1
				rotation.y = lerp_angle(rotation.y, 0.0, minf(1.0, delta * 1.8))
		VoyageState.BERTHED:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_state = VoyageState.UNLOADING
				_unload_timer = UNLOAD_INTERVAL
		VoyageState.UNLOADING:
			_unload_timer += delta
			while _unload_timer >= UNLOAD_INTERVAL and not _passengers_waiting.is_empty():
				_unload_timer -= UNLOAD_INTERVAL
				_release_next_passenger()
			_update_passenger_walkers(delta)
			if _passengers_waiting.is_empty() and _passenger_walkers.is_empty():
				_state = VoyageState.DEPARTING
		VoyageState.DEPARTING:
			position.x = move_toward(position.x, DEPARTURE_X, EXIT_SPEED * delta)
			rotation.y = lerp_angle(rotation.y, -0.035, minf(1.0, delta * 1.2))
			if is_equal_approx(position.x, DEPARTURE_X):
				_has_exited_open_sea = true
				_state = VoyageState.WAITING
				_state_timer = 2.2
		VoyageState.WAITING:
			_state_timer -= delta
			if _state_timer <= 0.0:
				_reset_passengers()
				rotation.y = PI
				_state = VoyageState.RETURNING
		VoyageState.RETURNING:
			position.x = move_toward(position.x, OFFSHORE_X, EXIT_SPEED * delta)
			if is_equal_approx(position.x, OFFSHORE_X):
				rotation.y = 0.0
				_state = VoyageState.APPROACHING

func _build_ship() -> void:
	var packed_ship := load(CARGO_SHIP_SCENE) as PackedScene
	if packed_ship == null:
		push_error("Cargo ship GLB could not be loaded: " + CARGO_SHIP_SCENE)
		return
	var cargo_ship := packed_ship.instantiate() as Node3D
	if cargo_ship == null:
		push_error("Cargo ship GLB root is not Node3D")
		return
	cargo_ship.name = "CargoShipModel"
	# The GLB bow points toward -X; rotate it to face the ship's +X sailing route.
	cargo_ship.rotation.y = PI
	cargo_ship.scale = Vector3.ONE * 0.85
	# Seat the hull at the waterline while retaining the existing ship root path.
	cargo_ship.position.y = -0.16
	add_child(cargo_ship)

func _build_passengers() -> void:
	for index in range(PASSENGER_COUNT):
		var passenger := _create_passenger(index)
		passenger.name = "Passenger_%02d" % index
		var row := index / 4
		var lane := (index % 4) - 1.5
		# Keep the existing passenger actors visible on the cargo vessel's open bow deck.
		passenger.position = Vector3(5.0 - float(row) * 0.5, 0.82, lane * 0.48)
		add_child(passenger)
		_passengers_waiting.append(passenger)

func _create_passenger(index: int) -> Node3D:
	var person := Node3D.new()
	if DisplayServer.get_name() == "headless":
		person.name = "Passenger_%02d" % index
		return person
	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.19
	body_mesh.height = 0.78
	body.mesh = body_mesh
	body.position.y = 0.48
	var body_material := StandardMaterial3D.new()
	var palette: Array[Color] = [Color("#D76E4D"), Color("#4E83A1"), Color("#D6B45F"), Color("#648D68"), Color("#9B6B91"), Color("#D1D1C4"), Color("#C47E47"), Color("#507C78")]
	body_material.albedo_color = palette[index % palette.size()]
	body_material.roughness = 0.82
	body.material_override = body_material
	person.add_child(body)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.145
	head_mesh.height = 0.29
	head.mesh = head_mesh
	head.position = Vector3(0.0, 1.02, 0.0)
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color("#D7A27D")
	skin.roughness = 0.9
	head.material_override = skin
	person.add_child(head)
	return person

func _release_next_passenger() -> void:
	if _passengers_waiting.is_empty():
		return
	var passenger: Node3D = _passengers_waiting.pop_front()
	var parent := get_parent()
	if parent == null:
		return
	passenger.reparent(parent, true)
	var lane := float(_unloaded_total % 4) - 1.5
	var target := Vector3(TERMINAL_X + float(_unloaded_total / 4) * 0.9, 0.76, ROUTE_Z + lane * 1.15)
	passenger.set_meta("walk_target", target)
	passenger.set_meta("walk_phase", float(_unloaded_total) * 0.7)
	_unloaded_total += 1
	_passenger_walkers.append({"node": passenger, "target": target})

func _update_passenger_walkers(delta: float) -> void:
	for index in range(_passenger_walkers.size() - 1, -1, -1):
		var walker: Dictionary = _passenger_walkers[index]
		var passenger := walker["node"] as Node3D
		if not is_instance_valid(passenger):
			_passenger_walkers.remove_at(index)
			continue
		var target: Vector3 = walker["target"]
		passenger.global_position = passenger.global_position.move_toward(target, WALK_SPEED * delta)
		passenger.rotation.y = PI
		if passenger.global_position.distance_to(target) <= 0.18:
			passenger.queue_free()
			_passenger_walkers.remove_at(index)

func _reset_passengers() -> void:
	_last_voyage_unloaded_count = _unloaded_total
	for passenger in _passengers_waiting:
		if is_instance_valid(passenger):
			passenger.queue_free()
	_passengers_waiting.clear()
	_passenger_walkers.clear()
	_unloaded_total = 0
	_build_passengers()

func get_voyage_state() -> int:
	return _state

func get_waiting_passenger_count() -> int:
	return _passengers_waiting.size()

func get_walking_passenger_count() -> int:
	return _passenger_walkers.size()

func get_completed_voyages() -> int:
	return _voyage_count

func get_last_voyage_unloaded_count() -> int:
	return maxi(_last_voyage_unloaded_count, _unloaded_total)


func has_exited_to_open_sea() -> bool:
	return _has_exited_open_sea
