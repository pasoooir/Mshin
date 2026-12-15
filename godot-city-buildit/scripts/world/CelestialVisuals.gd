extends Node3D
class_name MshinCelestialVisuals

## Batched, low-cost moon and star visuals for the GL Compatibility renderer.

const STAR_COUNT := 512
const SKY_RADIUS := 850.0

var _camera: Camera3D
var _star_field: MultiMeshInstance3D
var _moon: MeshInstance3D
var _sun: MeshInstance3D
var _sun_halo: MeshInstance3D
var _moon_halo: MeshInstance3D
var _star_material: StandardMaterial3D
var _moon_material: StandardMaterial3D
var _sun_material: StandardMaterial3D
var _sun_halo_material: StandardMaterial3D
var _moon_halo_material: StandardMaterial3D
var _star_multimesh: MultiMesh
var _star_time := 0.0
var _star_update_accumulator := 0.0
var _sky_projection_debug_logged := false

func configure(scene_root: Node) -> void:
	_camera = scene_root.find_child("Camera3D", true, false) as Camera3D
	# The dummy headless renderer cannot own mesh resources; keep CPU-side
	# visibility logic testable without creating render-server objects.
	if DisplayServer.get_name() == "headless":
		return
	_create_star_field()
	_create_sun()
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
	if not _sky_projection_debug_logged and OS.has_feature("web") and is_instance_valid(_camera) and is_instance_valid(_sun) and is_instance_valid(_moon):
		var active_camera := get_viewport().get_camera_3d()
		print("[CelestialProjection] active_camera_matches=%s camera_path=%s sun_visible=%s sun_behind=%s sun_screen=%s moon_visible=%s moon_behind=%s moon_screen=%s viewport=%s camera_basis_z=%s" % [
			active_camera == _camera,
			_camera.get_path(),
			_sun.visible,
			_camera.is_position_behind(_sun.global_position),
			_camera.unproject_position(_sun.global_position),
			_moon.visible,
			_camera.is_position_behind(_moon.global_position),
			_camera.unproject_position(_moon.global_position),
			_camera.get_viewport().get_visible_rect().size,
			_camera.global_basis.z.normalized()
		])
		_sky_projection_debug_logged = true

func get_sun_visibility(daylight: float) -> float:
	return smoothstep(0.02, 0.12, clampf(daylight, 0.0, 1.0))

func get_star_visibility(daylight: float) -> float:
	# Stars fade out before sunrise instead of remaining visible into daylight.
	return smoothstep(0.72, 0.96, 1.0 - clampf(daylight, 0.0, 1.0))

func get_moon_visibility(daylight: float) -> float:
	return smoothstep(0.30, 0.80, 1.0 - clampf(daylight, 0.0, 1.0))

func get_sun_direction(hours: float) -> Vector3:
	var solar_phase := sin((hours - 6.0) * PI / 12.0)
	var elevation := deg_to_rad(solar_phase * 68.0)
	var azimuth := deg_to_rad(-105.0 + fposmod(hours - 6.0, 24.0) * 15.0)
	return Vector3(
		sin(azimuth) * cos(elevation),
		sin(elevation),
		-cos(azimuth) * cos(elevation)
	).normalized()

func get_moon_direction(hours: float) -> Vector3:
	var sun_azimuth := -105.0 + fposmod(hours - 6.0, 24.0) * 15.0
	var moon_azimuth := deg_to_rad(wrapf(sun_azimuth + 180.0, -180.0, 180.0))
	# The moon rises at sunset, reaches its highest point near midnight and
	# sets around sunrise; it is not clamped above the horizon during daytime.
	var moon_elevation := deg_to_rad(sin((hours - 18.0) * PI / 12.0) * 30.0)
	return Vector3(
		sin(moon_azimuth) * cos(moon_elevation),
		sin(moon_elevation),
		-cos(moon_azimuth) * cos(moon_elevation)
	).normalized()

func update_time_of_day(hours: float, daylight: float, _twilight: float) -> void:
	var sun_strength := get_sun_visibility(daylight)
	var star_strength := get_star_visibility(daylight)
	var moon_strength := get_moon_visibility(daylight)
	if not is_instance_valid(_star_field) or not is_instance_valid(_moon) or not is_instance_valid(_sun):
		return
	_sun.visible = sun_strength > 0.01
	_sun_material.albedo_color = Color(1.0, 0.95, 0.82, sun_strength)
	_sun_material.emission_energy_multiplier = lerpf(0.0, 2.1, sun_strength)
	_sun_halo.visible = _sun.visible
	_sun_halo_material.albedo_color = Color(1.0, 0.58, 0.30, 0.22 * sun_strength)
	_sun_halo_material.emission_energy_multiplier = lerpf(0.0, 0.55, sun_strength)
	var sun_position := get_sun_direction(hours) * SKY_RADIUS
	_sun.position = sun_position
	_sun_halo.position = sun_position
	_star_field.visible = star_strength > 0.01
	_star_material.albedo_color = Color(0.72, 0.83, 1.0, star_strength)
	_star_material.emission_energy_multiplier = lerpf(0.0, 2.4, star_strength)

	_moon.visible = moon_strength > 0.01
	_moon_material.albedo_color = Color(0.86, 0.89, 0.92, moon_strength)
	_moon_material.emission_energy_multiplier = lerpf(0.0, 0.90, moon_strength)
	var moon_position := get_moon_direction(hours) * SKY_RADIUS
	_moon.position = moon_position
	_moon_halo.visible = _moon.visible
	_moon_halo.position = moon_position
	_moon_halo_material.albedo_color = Color(0.60, 0.74, 0.92, 0.14 * moon_strength)
	_moon_halo_material.emission_energy_multiplier = lerpf(0.0, 0.28, moon_strength)

func _create_star_field() -> void:
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 1.0
	star_mesh.height = 2.0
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
		var y := rng.randf_range(0.02, 0.98)
		var angle := rng.randf_range(0.0, TAU)
		var horizontal := sqrt(1.0 - y * y)
		var direction := Vector3(cos(angle) * horizontal, y, sin(angle) * horizontal)
		var scale := rng.randf_range(2.40, 4.20)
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



func _create_sun() -> void:
	var sun_mesh := SphereMesh.new()
	sun_mesh.radius = 24.0
	sun_mesh.height = 36.0
	sun_mesh.radial_segments = 20
	sun_mesh.rings = 12
	_sun_material = StandardMaterial3D.new()
	_sun_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sun_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sun_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sun_material.albedo_color = Color(1.0, 0.95, 0.82, 0.0)
	_sun_material.emission_enabled = true
	_sun_material.emission = Color("#FFF0C8")
	_sun_material.emission_energy_multiplier = 0.0
	sun_mesh.material = _sun_material
	_sun = MeshInstance3D.new()
	_sun.name = "SunDisc"
	_sun.mesh = sun_mesh
	_sun.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun.visible = false
	add_child(_sun)

	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 42.0
	halo_mesh.height = 84.0
	halo_mesh.radial_segments = 16
	halo_mesh.rings = 10
	_sun_halo_material = StandardMaterial3D.new()
	_sun_halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sun_halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sun_halo_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sun_halo_material.albedo_color = Color(1.0, 0.58, 0.30, 0.0)
	_sun_halo_material.emission_enabled = true
	_sun_halo_material.emission = Color("#F7B978")
	_sun_halo_material.emission_energy_multiplier = 0.0
	halo_mesh.material = _sun_halo_material
	_sun_halo = MeshInstance3D.new()
	_sun_halo.name = "SunHalo"
	_sun_halo.mesh = halo_mesh
	_sun_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun_halo.visible = false
	add_child(_sun_halo)

func _create_moon() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 28.0
	sphere.height = 44.0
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

	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 42.0
	halo_mesh.height = 84.0
	halo_mesh.radial_segments = 16
	halo_mesh.rings = 10
	_moon_halo_material = StandardMaterial3D.new()
	_moon_halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_moon_halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_moon_halo_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_moon_halo_material.albedo_color = Color(0.60, 0.74, 0.92, 0.0)
	_moon_halo_material.emission_enabled = true
	_moon_halo_material.emission = Color("#9BB9E4")
	_moon_halo_material.emission_energy_multiplier = 0.0
	halo_mesh.material = _moon_halo_material
	_moon_halo = MeshInstance3D.new()
	_moon_halo.name = "MoonHalo"
	_moon_halo.mesh = halo_mesh
	_moon_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_moon_halo.visible = false
	add_child(_moon_halo)


func _create_radial_halo(node_name: String, diameter: float, tint: Color, glow: Color, glow_energy: float) -> MeshInstance3D:
	# A single alpha-gradient billboard gives the sun and moon a soft halo
	# without a post-processing glow pass or a screen-space overlay.
	const TEXTURE_SIZE := 64
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(TEXTURE_SIZE):
		for x in range(TEXTURE_SIZE):
			var uv := Vector2((float(x) + 0.5) / TEXTURE_SIZE, (float(y) + 0.5) / TEXTURE_SIZE)
			var distance := uv.distance_to(Vector2(0.5, 0.5)) * 2.0
			var falloff := pow(clampf(1.0 - distance, 0.0, 1.0), 2.25)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, falloff))
	var halo_texture := ImageTexture.create_from_image(image)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.albedo_texture = halo_texture
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = glow
	material.emission_energy_multiplier = glow_energy
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * diameter
	quad.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = quad
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visible = false
	add_child(instance)
	return instance
