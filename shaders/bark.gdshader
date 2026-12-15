shader_type spatial;
// Кора: реалистичная PBR-текстура, качается вместе с ветвями.
#include "res://shaders/wind.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 uv_scale = vec2(2.0, 1.0);
uniform vec3 tint : source_color = vec3(0.55, 0.48, 0.42);

void vertex() {
	VERTEX += wind_offset(VERTEX, COLOR, MODEL_MATRIX, TIME);
}

void fragment() {
	vec2 uv = UV * uv_scale;
	ALBEDO = texture(albedo_tex, uv).rgb * tint;
	vec3 arm = texture(arm_tex, uv).rgb;
	AO = arm.r;
	ROUGHNESS = arm.g;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
}
