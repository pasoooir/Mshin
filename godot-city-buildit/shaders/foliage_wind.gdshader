shader_type spatial;
render_mode cull_back;

uniform float wind_amplitude = 0.12;
uniform float wind_frequency = 0.72;
uniform float gust_strength = 0.28;
uniform float wind_enabled = 1.0;

varying float wind_height;
varying vec3 instance_tint;

void vertex() {
    float phase = INSTANCE_CUSTOM.x * 6.2831853;
    float species_gain = INSTANCE_CUSTOM.y;
    float h = clamp(UV.y, 0.0, 1.0);
    float gust = 1.0 + sin(TIME * 0.19 + phase * 0.31) * gust_strength;
    float sway = sin(TIME * wind_frequency + phase + VERTEX.y * 0.7);
    float secondary = sin(TIME * wind_frequency * 1.63 + phase * 1.7 + VERTEX.x * 0.8);
    float envelope = h * h * (0.72 + 0.28 * h);
    VERTEX.x += (sway * 0.72 + secondary * 0.28) * wind_amplitude * species_gain * gust * envelope * wind_enabled;
    VERTEX.z += cos(TIME * wind_frequency * 0.83 + phase + VERTEX.y) * wind_amplitude * 0.22 * species_gain * envelope * wind_enabled;
    wind_height = h;
    instance_tint = COLOR.rgb;
}

void fragment() {
    ALBEDO = instance_tint;
    ROUGHNESS = 0.94;
    SPECULAR = 0.12;
}
