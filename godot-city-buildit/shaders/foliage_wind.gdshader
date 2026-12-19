shader_type spatial;
render_mode cull_back;

uniform float wind_amplitude = 0.12;
uniform float wind_frequency = 0.72;
uniform float gust_strength = 0.28;
uniform float wind_enabled = 1.0;
uniform float snow_coverage : hint_range(0.0, 1.0) = 0.0;
uniform vec3 snow_color : source_color = vec3(0.88, 0.93, 0.96);

varying vec3 instance_tint;
varying float snow_surface_mask;

void vertex() {
    float phase = INSTANCE_CUSTOM.x * 6.2831853;
    float species_gain = INSTANCE_CUSTOM.y;
    float crown_height_inverse = max(INSTANCE_CUSTOM.z, 0.001);
    float height_weight = clamp(VERTEX.y * crown_height_inverse, 0.0, 1.0);
    float envelope = height_weight * height_weight * (0.72 + 0.28 * height_weight);

    float gust = 1.0 + sin(TIME * 0.19 + phase * 0.31) * gust_strength;
    float primary_sway = sin(TIME * wind_frequency + phase + VERTEX.y * 0.7);
    float secondary_sway = sin(TIME * wind_frequency * 1.63 + phase * 1.7 + VERTEX.x * 0.8);

    VERTEX.x += (primary_sway * 0.72 + secondary_sway * 0.28)
        * wind_amplitude * species_gain * gust * envelope * wind_enabled;
    VERTEX.z += cos(TIME * wind_frequency * 0.83 + phase + VERTEX.y)
        * wind_amplitude * 0.22 * species_gain * envelope * wind_enabled;

    instance_tint = COLOR.rgb;
    vec3 world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
    float upward_surface = smoothstep(0.30, 0.78, world_normal.y);
    float exposed_height = smoothstep(0.36, 0.70, height_weight);
    float is_grass = step(0.55, species_gain) * step(0.55, crown_height_inverse);
    float grass_tip_mask = smoothstep(0.70, 0.98, height_weight);
    snow_surface_mask = mix(upward_surface * exposed_height, grass_tip_mask, is_grass);
}

void fragment() {
    float snow_amount = clamp(snow_coverage * snow_surface_mask * 0.94, 0.0, 1.0);
    ALBEDO = mix(instance_tint, snow_color, snow_amount);
    ROUGHNESS = 0.94;
    SPECULAR = 0.12;
}
