shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D mountain_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 mountain_tint : source_color = vec4(1.0);
uniform sampler2D mountain_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_mountain_normal = false;
uniform float mountain_normal_depth = 1.0;
uniform sampler2D mountain_orm : filter_linear_mipmap, repeat_enable;
uniform bool has_mountain_orm = false;
uniform sampler2D mountain_roughness_texture : filter_linear_mipmap, repeat_enable;
uniform bool has_mountain_roughness_texture = false;
uniform sampler2D mountain_metallic_texture : filter_linear_mipmap, repeat_enable;
uniform bool has_mountain_metallic_texture = false;
uniform float mountain_roughness = 0.92;
uniform float mountain_metallic = 0.0;

void fragment() {
	vec3 source_color = texture(mountain_albedo, UV).rgb * mountain_tint.rgb;
	// The supplied GLB packs rock, snow-white and bright-green platform pixels
	// into one atlas and one mesh surface. Preserve the atlas luminance detail,
	// but remap its full palette into a restrained neutral-rock range.
	float source_luminance = dot(source_color, vec3(0.2126, 0.7152, 0.0722));
	float rock_value = clamp(0.105 + source_luminance * 0.245, 0.12, 0.34);
	ALBEDO = vec3(rock_value * 0.94, rock_value * 0.97, rock_value);
	ROUGHNESS = mountain_roughness;
	METALLIC = mountain_metallic;
	if (has_mountain_orm) {
		vec3 orm = texture(mountain_orm, UV).rgb;
		AO = orm.r;
		ROUGHNESS = orm.g;
		METALLIC = orm.b;
	}
	if (has_mountain_roughness_texture) {
		ROUGHNESS = texture(mountain_roughness_texture, UV).r;
	}
	if (has_mountain_metallic_texture) {
		METALLIC = texture(mountain_metallic_texture, UV).r;
	}
	if (has_mountain_normal) {
		NORMAL_MAP = texture(mountain_normal, UV).rgb;
		NORMAL_MAP_DEPTH = mountain_normal_depth;
	}
}
