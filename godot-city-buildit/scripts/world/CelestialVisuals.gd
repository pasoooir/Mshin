extends Node3D
class_name MshinCelestialVisuals

## Batched, low-cost moon and star visuals for the GL Compatibility renderer.

const STAR_COUNT := 144
const SKY_RADIUS := 850.0

var _camera: Camera3D
var _star_field: MultiMeshInstance3D
var _moon: MeshInstance3D
var _star_material: StandardMaterial3D
var _moon_material: StandardMaterial3D
var _star_multimesh: MultiMesh
var _star_time := 0.0
var _star_update_accumulator := 0.0

func configure(scene_root: Node) -> void:
	_camera = scene_root.find_child("Camera3D", true, false) as Camera3D
	# The dummy headless renderer cannot own mesh resources; keep CPU-side
	# visibility logic testable without creating render-server objects.
	if DisplayServer.get_name() == "headless":
		return
	_create_star_field()
	_create_moon()

func _process(delta: float) -> void:
	if is_instance_valid(_camera):
		global_position = _camera.global_position
	if is_instance_valid(_star_field) and _star_field.visible and is_instance_valid(_star_multimesh):
		_star_time += delta
		_star_update_accumulator += delta
		if _star_update_accumulator >= 0.12:
			_star_update_accumulator = 0.0
			_update_star_twinkle()

func get_star_visibility(daylight: float) -> float:
	return smoothstep(0.34, 0.88, 1.0 - clampf(daylight, 0.0, 1.0))

func get_moon_visibility(daylight: float) -> float:
	return smoothstep(0.16, 0.72, 1.0 - clampf(daylight, 0.0, 1.0))

func update_time_of_day(hours: float, daylight: float, _twilight: float) -> void:
	var star_strength := get_star_visibility(daylight)
	var moon_strength := get_moon_visibility(daylight)
	if not is_instance_valid(_star_field) or not is_instance_valid(_moon):
		return
	_star_field.visible = star_strength > 0.01
	_star_material.albedo_color = Color(0.72, 0.83, 1.0, star_strength)
	_star_material.emission_energy_multiplier = lerpf(0.0, 1.8, star_strength)

	_moon.visible = moon_strength > 0.01
	_moon_material.albedo_color = Color(0.86, 0.89, 0.92, moon_strength)
	_moon_material.emission_energy_multiplier = lerpf(0.0, 0.75, moon_strength)
	var moon_progress := fposmod((hours - 18.0) / 12.0, 1.0)
	_moon.position = Vector3(
		lerpf(-410.0, 410.0, moon_progress),
		sin(moon_progress * PI) * 285.0 + 72.0,
		-590.0
	)

func _create_star_field() -> void:
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.38
	star_mesh.height = 0.76
	star_mesh.radial_segments = 5
	star_mesh.rings = 3

	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = star_mesh
	multimesh.instance_count = STAR_COUNT
	var rng := RandomNumberGenerator.new()
	rng.seed = 734219
	for index in range(STAR_COUNT):
		var y := rng.randf_range(0.04, 0.98)
		var angle := rng.randf_range(0.0, TAU)
		var horizontal := sqrt(1.0 - y * y)
		var direction := Vector3(cos(angle) * horizontal, y, sin(angle) * horizontal)
		var scale := rng.randf_range(0.55, 1.55)
		var basis := Basis().scaled(Vector3.ONE * scale)
		multimesh.set_instance_transform(index, Transform3D(basis, direction * SKY_RADIUS))
		multimesh.set_instance_color(index, Color(0.82, 0.90, 1.0, rng.randf_range(0.58, 1.0)))

	_star_multimesh = multimesh
	_star_material = StandardMaterial3D.new()
	_star_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_material.vertex_color_use_as_albedo = true
	_star_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_star_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_star_material.albedo_color = Color(0.72, 0.83, 1.0, 0.0)
	_star_material.emission_enabled = true
	_star_material.emission = Color(0.62, 0.78, 1.0)
	_star_material.emission_energy_multiplier = 0.0
	star_mesh.material = _star_material

	_star_field = MultiMeshInstance3D.new()
	_star_field.name = "StarField"
	_star_field.multimesh = multimesh
	_star_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_star_field.visible = false
	add_child(_star_field)



func _update_star_twinkle() -> void:
	for index in range(STAR_COUNT):
		var phase := float(index) * 1.731
		var shimmer := 0.78 + 0.22 * sin(_star_time * 2.4 + phase)
		var alpha := 0.58 + 0.42 * (0.5 + 0.5 * sin(_star_time * 1.7 + phase * 0.73))
		_star_multimesh.set_instance_color(index, Color(0.82 * shimmer, 0.90 * shimmer, shimmer, alpha))

func _create_moon() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 7.5
	sphere.height = 15.0
	sphere.radial_segments = 20
	sphere.rings = 12

	_moon_material = StandardMaterial3D.new()
	_moon_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_moon_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_moon_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_moon_material.albedo_color = Color(0.86, 0.89, 0.92, 0.0)
	_moon_material.emission_enabled = true
	_moon_material.emission = Color(0.62, 0.72, 0.88)
	_moon_material.emission_energy_multiplier = 0.0
	sphere.material = _moon_material

	_moon = MeshInstance3D.new()
	_moon.name = "Moon"
	_moon.mesh = sphere
	_moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_moon.visible = false
	add_child(_moon)
