shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back;

uniform float snow_coverage : hint_range(0.0, 1.0) = 0.0;
uniform vec4 snow_color : source_color = vec4(0.88, 0.93, 0.96, 1.0);

varying float snow_surface_mask;

void vertex() {
	vec3 world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	snow_surface_mask = smoothstep(0.32, 0.76, world_normal.y);
}

void fragment() {
	float settled_snow = clamp(snow_coverage, 0.0, 1.0) * snow_surface_mask * 0.92;
	ALBEDO = snow_color.rgb;
	ALPHA = settled_snow;
}
