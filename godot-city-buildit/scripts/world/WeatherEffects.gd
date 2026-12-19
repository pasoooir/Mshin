extends Node3D
class_name MshinWeatherEffects

## Low-cost precipitation for the Compatibility renderer.
## One camera-following CPUParticles3D emitter per precipitation type.

const RAIN_AMOUNT := 560
const SNOW_AMOUNT := 320
const WEATHER_TRANSITION_SECONDS := 1.4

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

func configure(scene_root: Node, environment: Environment) -> void:
	_environment = environment
	_camera = scene_root.find_child("Camera3D", true, false) as Camera3D
	var rain_amount := RAIN_AMOUNT
	var snow_amount := SNOW_AMOUNT
	match GraphicsSettingsManager.quality:
		"low":
			rain_amount = 220
			snow_amount = 110
		"medium":
			rain_amount = 380
			snow_amount = 220
	_rain_base_amount = rain_amount
	_snow_base_amount = snow_amount
	_rain = _create_precipitation_emitter("RainParticles", rain_amount, false)
	_snow = _create_precipitation_emitter("SnowParticles", snow_amount, true)
	add_child(_rain)
	add_child(_snow)

func _process(delta: float) -> void:
	_weather_clock += delta
	var wind_x := sin(_weather_clock * 0.13) * 0.24
	var wind_z := cos(_weather_clock * 0.09) * 0.17
	if is_instance_valid(_rain):
		_rain.direction = Vector3(wind_x * 0.45, -1.0, wind_z * 0.45).normalized()
	if is_instance_valid(_snow):
		_snow.direction = Vector3(wind_x, -1.0, wind_z).normalized()
	if is_instance_valid(_camera):
		global_position = _camera.global_position + Vector3(0.0, 18.0, 0.0)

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
	_transition.tween_property(_rain_material, "albedo_color", Color(0.66, 0.82, 0.96, 0.58 if normalized == "rain" else 0.0), WEATHER_TRANSITION_SECONDS)
	_transition.tween_property(_snow_material, "albedo_color", Color(0.88, 0.96, 1.0, 0.78 if normalized == "snow" else 0.0), WEATHER_TRANSITION_SECONDS)
	_transition.chain().tween_callback(Callable(self, "_finish_weather_transition"))
	return true

func set_intensity(intensity: float) -> void:
	var normalized := clampf(intensity, 0.0, 1.0)
	if is_instance_valid(_rain):
		_rain.amount = maxi(24, roundi(float(_rain_base_amount) * lerpf(0.45, 1.0, normalized)))
	if is_instance_valid(_snow):
		_snow.amount = maxi(16, roundi(float(_snow_base_amount) * lerpf(0.35, 1.0, normalized)))


func _finish_weather_transition() -> void:
	if current_weather != "rain":
		_rain.emitting = false
	if current_weather != "snow":
		_snow.emitting = false

func _create_precipitation_emitter(node_name: String, particle_count: int, is_snow: bool) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.name = node_name
	particles.amount = particle_count
	particles.lifetime = 2.4 if is_snow else 1.25
	particles.local_coords = true
	particles.emitting = true
	particles.visibility_aabb = AABB(Vector3(-48.0, -30.0, -48.0), Vector3(96.0, 65.0, 96.0))

	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(36.0, 8.0, 36.0) if is_snow else Vector3(30.0, 8.0, 30.0)
	particles.direction = Vector3(0.0, -1.0, 0.0)
	particles.spread = 8.0 if is_snow else 3.0
	particles.initial_velocity_min = 1.8 if is_snow else 25.0
	particles.initial_velocity_max = 3.4 if is_snow else 34.0
	particles.gravity = Vector3(0.0, -1.4 if is_snow else -8.0, 0.0)
	particles.scale_amount_min = 0.8 if is_snow else 0.75
	particles.scale_amount_max = 1.3 if is_snow else 1.2

	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14) if is_snow else Vector2(0.06, 0.95)
	particles.mesh = quad

	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0.88, 0.96, 1.0, 0.0) if is_snow else Color(0.66, 0.82, 0.96, 0.0)
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = material
	if is_snow:
		_snow_material = material
	else:
		_rain_material = material
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.emitting = false
	return particles
