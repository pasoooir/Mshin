extends Node3D
## Procedural, batched motorway luminaires for Godot 4.3 Compatibility.
## Pole/arm geometry is shared in two MultiMeshes; twelve shadowless
## OmniLights are distributed evenly along both carriageways.

const HighwaySystemScript = preload("res://scripts/world/roads/HighwaySystem.gd")

const POLE_HEIGHT := 13.0
const POLE_X_OFFSET := 18.2
const ARM_REACH := 8.4
const POLE_Z_POSITIONS: Array[float] = [
	-360.0, -280.0, -200.0, -120.0, -40.0,
	40.0, 120.0, 200.0, 280.0, 360.0
]
const LIGHT_Z_POSITIONS: Array[float] = [
	-360.0, -216.0, -72.0, 72.0, 216.0, 360.0
]
const NIGHT_LIGHT_ENERGY := 28.0
const NIGHT_FIXTURE_EMISSION := 0.9
const ROAD_POOL_EMISSION := 0.0
const ROAD_POOL_ALPHA := 1.0
const ROAD_POOL_SPACING := 42.0
const ROAD_POOL_LENGTH := 50.0

var _pole_material: StandardMaterial3D
var _fixture_material: StandardMaterial3D
var _road_pool_material: ShaderMaterial
var _lights: Array[OmniLight3D] = []
var _last_web_daylight_sample := -1.0


func _ready() -> void:
	add_to_group("mshin_highway_lighting")


func build() -> void:
	_pole_material = StandardMaterial3D.new()
	_pole_material.albedo_color = Color("#46515A")
	_pole_material.metallic = 0.82
	_pole_material.roughness = 0.38

	_fixture_material = StandardMaterial3D.new()
	_fixture_material.albedo_color = Color("#D9DDE0")
	_fixture_material.metallic = 0.68
	_fixture_material.roughness = 0.34
	_fixture_material.emission_enabled = true
	_fixture_material.emission = Color("#FFF0D5")
	_fixture_material.emission_energy_multiplier = 0.02

	# Compatibility does not provide dependable diffuse bounce from a small
	# number of high-mounted OmniLights. Use a single transparent gradient shader
	# per carriageway: it creates soft, overlapping warm pools without hard-edged
	# decals, shadow maps, per-pole draw calls, or runtime texture generation.
	var pool_shader := Shader.new()
	pool_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 asphalt_color : source_color = vec3(0.075, 0.082, 0.078);
uniform vec3 glow_color : source_color = vec3(1.0, 0.72, 0.42);
uniform float night_factor : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_position;

float asphalt_grain(vec2 p) {
	vec2 cell = floor(p * 2.2);
	float hash_value = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	return (hash_value - 0.5) * 0.035;
}

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float x = abs(UV.x * 2.0 - 1.0);
	float z = abs(UV.y * 2.0 - 1.0);
	float lateral_falloff = pow(max(0.0, 1.0 - x * x), 1.15);
	float longitudinal_falloff = pow(max(0.0, 1.0 - z * z), 0.65);
	float falloff = lateral_falloff * longitudinal_falloff;
	float active = falloff * night_factor;
	vec3 base_asphalt = asphalt_color + vec3(asphalt_grain(world_position.xz));
	ALBEDO = mix(base_asphalt, glow_color, active * 0.86);
}
"""
	_road_pool_material = ShaderMaterial.new()
	_road_pool_material.shader = pool_shader
	_road_pool_material.set_shader_parameter("glow_color", Color(1.0, 0.78, 0.48, 1.0))
	_road_pool_material.set_shader_parameter("night_factor", 0.0)
	_road_pool_material.set_shader_parameter("pool_opacity", ROAD_POOL_ALPHA)
	_road_pool_material.set_shader_parameter("emission_strength", ROAD_POOL_EMISSION)
	_build_road_light_pools()

	var pole_mesh := _create_pole_mesh()
	var fixture_mesh := BoxMesh.new()
	fixture_mesh.size = Vector3(1.45, 0.18, 0.52)

	for side in [-1.0, 1.0]:
		var side_sign := float(side)
		var pole_batch := MultiMeshInstance3D.new()
		pole_batch.name = "HighwayPoleBatch_%s" % ("West" if side_sign < 0.0 else "East")
		var pole_multimesh := MultiMesh.new()
		pole_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		pole_multimesh.mesh = pole_mesh
		pole_multimesh.instance_count = POLE_Z_POSITIONS.size()
		for index in range(POLE_Z_POSITIONS.size()):
			var yaw := PI if side_sign > 0.0 else 0.0
			var basis := Basis(Vector3.UP, yaw)
			var pole_x := HighwaySystemScript.HIGHWAY_CENTER_X + side_sign * POLE_X_OFFSET
			pole_multimesh.set_instance_transform(
				index,
				Transform3D(basis, Vector3(pole_x, 0.0, POLE_Z_POSITIONS[index]))
			)
		pole_batch.multimesh = pole_multimesh
		pole_batch.material_override = _pole_material
		pole_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pole_batch)

		var fixture_batch := MultiMeshInstance3D.new()
		fixture_batch.name = "HighwayLEDHeadBatch_%s" % ("West" if side_sign < 0.0 else "East")
		var fixture_multimesh := MultiMesh.new()
		fixture_multimesh.transform_format = MultiMesh.TRANSFORM_3D
		fixture_multimesh.mesh = fixture_mesh
		fixture_multimesh.instance_count = POLE_Z_POSITIONS.size()
		for index in range(POLE_Z_POSITIONS.size()):
			var yaw := PI if side_sign > 0.0 else 0.0
			var basis := Basis(Vector3.UP, yaw)
			var pole_x := HighwaySystemScript.HIGHWAY_CENTER_X + side_sign * POLE_X_OFFSET
			var head_offset := Vector3(ARM_REACH, POLE_HEIGHT - 0.24, 0.0)
			fixture_multimesh.set_instance_transform(
				index,
				Transform3D(basis, Vector3(pole_x, 0.0, POLE_Z_POSITIONS[index]) + basis * head_offset)
			)
		fixture_batch.multimesh = fixture_multimesh
		fixture_batch.material_override = _fixture_material
		fixture_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(fixture_batch)

		for light_z in LIGHT_Z_POSITIONS:
			var pole_x := HighwaySystemScript.HIGHWAY_CENTER_X + side_sign * POLE_X_OFFSET
			var light := OmniLight3D.new()
			light.name = "HighwayLEDLight_%s_%d" % ["West" if side_sign < 0.0 else "East", int(light_z)]
			light.position = Vector3(pole_x - side_sign * ARM_REACH, POLE_HEIGHT - 1.5, light_z)
			light.light_color = Color("#F4EBD9")
			light.light_energy = NIGHT_LIGHT_ENERGY
			light.omni_range = 125.0
			light.omni_attenuation = 0.7
			light.shadow_enabled = false
			add_child(light)
			_lights.append(light)

	set_daylight(1.0)


func _build_road_light_pools() -> void:
	var pool_mesh := PlaneMesh.new()
	pool_mesh.size = Vector2(14.6, ROAD_POOL_LENGTH)
	for side in [-1.0, 1.0]:
		var side_sign := float(side)
		var batch := MultiMeshInstance3D.new()
		batch.name = "HighwayNightAsphaltLightPools_%s" % ("West" if side_sign < 0.0 else "East")
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = pool_mesh
		var pool_count := int(floor(HighwaySystemScript.HIGHWAY_LENGTH / ROAD_POOL_SPACING)) + 1
		multi.instance_count = pool_count
		for index in range(pool_count):
			var z := -HighwaySystemScript.HIGHWAY_LENGTH * 0.5 + float(index) * ROAD_POOL_SPACING
			var x := HighwaySystemScript.HIGHWAY_CENTER_X + side_sign * HighwaySystemScript.CARRIAGEWAY_OFFSET
			multi.set_instance_transform(index, Transform3D(Basis.IDENTITY, Vector3(x, HighwaySystemScript.ASPHALT_Y + 0.006, z)))
		batch.multimesh = multi
		batch.material_override = _road_pool_material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(batch)


func _create_pole_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	var base := CylinderMesh.new()
	base.top_radius = 0.19
	base.bottom_radius = 0.25
	base.height = 0.42
	base.radial_segments = 8
	base.rings = 1
	surface.append_from(base, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.21, 0.0)))

	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.075
	shaft.bottom_radius = 0.16
	shaft.height = POLE_HEIGHT
	shaft.radial_segments = 8
	shaft.rings = 2
	surface.append_from(shaft, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, POLE_HEIGHT * 0.5, 0.0)))

	var arm := BoxMesh.new()
	arm.size = Vector3(ARM_REACH, 0.16, 0.20)
	surface.append_from(arm, 0, Transform3D(Basis.IDENTITY, Vector3(ARM_REACH * 0.5, POLE_HEIGHT - 0.18, 0.0)))

	var neck := BoxMesh.new()
	neck.size = Vector3(0.42, 0.34, 0.28)
	surface.append_from(neck, 0, Transform3D(Basis.IDENTITY, Vector3(0.12, POLE_HEIGHT - 0.28, 0.0)))

	var mesh := surface.commit()
	return mesh


func set_daylight(daylight: float) -> void:
	var normalized_daylight := clampf(daylight, 0.0, 1.0)
	# Smooth dusk/dawn activation avoids a binary switch at the horizon.
	var night_factor := 1.0 - smoothstep(0.0, 0.5, normalized_daylight)
	var fixture_energy := lerpf(0.02, NIGHT_FIXTURE_EMISSION, night_factor)
	if is_instance_valid(_fixture_material):
		_fixture_material.emission_energy_multiplier = fixture_energy
	if is_instance_valid(_road_pool_material):
		_road_pool_material.set_shader_parameter("night_factor", night_factor)
	var maximum_light_energy := 0.0
	var active_light_count := 0
	for light in _lights:
		if is_instance_valid(light):
			light.light_energy = NIGHT_LIGHT_ENERGY * night_factor
			maximum_light_energy = maxf(maximum_light_energy, light.light_energy)
			if light.light_energy > 0.05:
				active_light_count += 1
	if OS.has_feature("web") and ( _last_web_daylight_sample < 0.0 or absf(normalized_daylight - _last_web_daylight_sample) >= 0.01 ):
		_last_web_daylight_sample = normalized_daylight
		var state := {
			"daylight": normalized_daylight,
			"night_factor": night_factor,
			"pole_count": POLE_Z_POSITIONS.size() * 2,
			"light_count": _lights.size(),
			"active_light_count": active_light_count,
			"maximum_light_energy": maximum_light_energy
		}
		JavaScriptBridge.eval("window.__mshinHighwayLightingState = " + JSON.stringify(state) + ";", true)
