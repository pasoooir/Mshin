extends Node3D
class_name MshinWeatherEffects

## Camera-following precipitation volume sized to reach the actual world surfaces.
## The emitter is deliberately elevated above the camera and its lifetime is
## derived from its height, so rain and snow travel through the city view instead
## of remaining as a short-lived layer around the camera.

const RAIN_AMOUNT := 2000
const SNOW_AMOUNT := 1400
const WEATHER_TRANSITION_SECONDS := 1.4
const PRECIPITATION_FOOTPRINT := 34.0
const MIN_EMITTER_HEIGHT := 58.0
const RAIN_FALL_SPEED := 30.0
const SNOW_FALL_SPEED := 5.2

var current_weather: String = "clear"
var fog_density_boost: float = 0.0
var _camera: Camera3D
var _rain: CPUParticles3D
var _snow: CPUParticles3D
var _environment: Environment
var _rain_material: StandardMaterial3D
var _snow_material: StandardMaterial3D
var _transition: Tween
var _rain_base_amount := RAIN_AMOUNT
var _snow_base_amount := SNOW_AMOUNT
var _weather_clock := 0.0
var _target_fog_density_boost := 0.0
var _intensity := 0.0
var _emitter_height := MIN_EMITTER_HEIGHT

func configure(scene_root: Node, environment: Environment) -> void:
	_environment = environment
	_camera = scene_root.find_child("Camera3D", true, false) as Camera3D
	var rain_amount := RAIN_AMOUNT
	var snow_amount := SNOW_AMOUNT
	match GraphicsSettingsManager.quality:
		"low":
			rain_amount = 1100
			snow_amount = 700
		"medium":
			rain_amount = 1600
			snow_amount = 1000
	_rain_base_amount = rain_amount
	_snow_base_amount = snow_amount
	_rain = _create_precipitation_emitter("RainParticles", rain_amount, false)
	_snow = _create_precipitation_emitter("SnowParticles", snow_amount, true)
	add_child(_rain)
	add_child(_snow)
	_update_emitter_geometry()

func _process(delta: float) -> void:
	_weather_clock += delta
	var wind_x := sin(_weather_clock * 0.13) * 0.24
	var wind_z := cos(_weather_clock * 0.09) * 0.17
	if is_instance_valid(_rain):
		_rain.direction = Vector3(wind_x * 0.45, -1.0, wind_z * 0.45).normalized()
	if is_instance_valid(_snow):
		_snow.direction = Vector3(wind_x, -1.0, wind_z).normalized()
	if is_instance_valid(_camera):
		_update_emitter_geometry()

func _update_emitter_geometry() -> void:
	if not is_instance_valid(_camera):
		return
	# Keep the precipitation footprint centered over the camera's ground
	# projection while placing the spawn plane high enough to cross the city.
	_emitter_height = maxf(MIN_EMITTER_HEIGHT, _camera.global_position.y + 26.0)
	global_position = Vector3(_camera.global_position.x, _emitter_height, _camera.global_position.z)
	if is_instance_valid(_rain):
		_rain.lifetime = clampf((_emitter_height + 12.0) / RAIN_FALL_SPEED, 2.8, 7.0)
	if is_instance_valid(_snow):
		_snow.lifetime = clampf((_emitter_height + 12.0) / SNOW_FALL_SPEED, 12.0, 24.0)

func set_weather(weather: String) -> bool:
	var normalized := weather.strip_edges().to_lower()
	if not ["clear", "cloudy", "rain", "snow", "fog"].has(normalized):
		return false
	current_weather = normalized
	_target_fog_density_boost = 0.0015 if normalized == "fog" else (0.00045 if normalized == "rain" else (0.00018 if normalized == "cloudy" else 0.0))
	if is_instance_valid(_transition) and _transition.is_running():
		_transition.kill()
	if normalized == "rain":
		_rain.emitting = true
	if normalized == "snow":
		_snow.emitting = true
	_transition = create_tween()
	_transition.set_parallel(true)
	_transition.tween_property(self, "fog_density_boost", _target_fog_density_boost, WEATHER_TRANSITION_SECONDS)
	_transition.tween_property(_rain_material, "albedo_color", Color(0.66, 0.82, 0.96, 0.82 if normalized == "rain" else 0.0), WEATHER_TRANSITION_SECONDS)
	_transition.tween_property(_snow_material, "albedo_color", Color(0.88, 0.96, 1.0, 0.92 if normalized == "snow" else 0.0), WEATHER_TRANSITION_SECONDS)
	_transition.chain().tween_callback(Callable(self, "_finish_weather_transition"))
	return true

func set_intensity(intensity: float) -> void:
	_intensity = clampf(intensity, 0.0, 1.0)
	if is_instance_valid(_rain):
		_rain.amount = maxi(80, roundi(float(_rain_base_amount) * lerpf(0.42, 1.0, _intensity)))
		_rain.initial_velocity_min = lerpf(24.0, 29.0, _intensity)
		_rain.initial_velocity_max = lerpf(31.0, 38.0, _intensity)
	if is_instance_valid(_snow):
		_snow.amount = maxi(60, roundi(float(_snow_base_amount) * lerpf(0.40, 1.0, _intensity)))
		_snow.initial_velocity_min = lerpf(3.2, 5.0, _intensity)
		_snow.initial_velocity_max = lerpf(5.2, 7.2, _intensity)

func get_visual_diagnostics() -> Dictionary:
	return {
		"weather": current_weather,
		"intensity": _intensity,
		"emitter_height": _emitter_height,
		"rain_emitting": is_instance_valid(_rain) and _rain.emitting,
		"snow_emitting": is_instance_valid(_snow) and _snow.emitting,
		"rain_amount": _rain.amount if is_instance_valid(_rain) else 0,
		"snow_amount": _snow.amount if is_instance_valid(_snow) else 0,
		"rain_lifetime": _rain.lifetime if is_instance_valid(_rain) else 0.0,
		"snow_lifetime": _snow.lifetime if is_instance_valid(_snow) else 0.0
	}

func _finish_weather_transition() -> void:
	if current_weather != "rain":
		_rain.emitting = false
	if current_weather != "snow":
		_snow.emitting = false

func _create_precipitation_emitter(node_name: String, particle_count: int, is_snow: bool) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.name = node_name
	particles.amount = particle_count
	particles.lifetime = 12.0 if is_snow else 3.0
	particles.local_coords = true
	particles.emitting = false
	particles.visibility_aabb = AABB(Vector3(-58.0, -150.0, -58.0), Vector3(116.0, 180.0, 116.0))
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(PRECIPITATION_FOOTPRINT, 0.8, PRECIPITATION_FOOTPRINT)
	particles.direction = Vector3(0.0, -1.0, 0.0)
	particles.spread = 12.0 if is_snow else 4.0
	particles.initial_velocity_min = 3.2 if is_snow else 24.0
	particles.initial_velocity_max = 5.2 if is_snow else 31.0
	particles.gravity = Vector3(0.0, -0.55 if is_snow else -8.0, 0.0)
	particles.scale_amount_min = 0.9 if is_snow else 0.85
	particles.scale_amount_max = 1.45 if is_snow else 1.25

	var quad := QuadMesh.new()
	quad.size = Vector2(0.44, 0.44) if is_snow else Vector2(0.105, 1.65)
	particles.mesh = quad

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.88, 0.96, 1.0, 0.0) if is_snow else Color(0.66, 0.82, 0.96, 0.0)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	material.no_depth_test = false
	if is_snow:
		# Keep the lightweight billboard quad, but mask its corners with a
		# smooth radial alpha texture so each flake renders as a soft circle.
		material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
		material.albedo_texture = _create_round_snowflake_texture()
	quad.material = material
	if is_snow:
		_snow_material = material
	else:
		_rain_material = material
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles



func _create_round_snowflake_texture() -> ImageTexture:
	const TEXTURE_SIZE := 32
	var image := Image.create(TEXTURE_SIZE, TEXTURE_SIZE, false, Image.FORMAT_RGBA8)
	var center := Vector2((TEXTURE_SIZE - 1) * 0.5, (TEXTURE_SIZE - 1) * 0.5)
	var radius := float(TEXTURE_SIZE) * 0.5 - 1.0
	for y in range(TEXTURE_SIZE):
		for x in range(TEXTURE_SIZE):
			var normalized_distance := Vector2(x, y).distance_to(center) / radius
			var alpha := 1.0 - smoothstep(0.82, 1.0, normalized_distance)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(image)
