shader_type spatial;
render_mode cull_disabled;
// Листва/хвоя на карточках: альфа-отсечение, ветер, просвечивание.
#include "res://shaders/wind.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tint : source_color = vec3(0.92, 1.0, 0.82);
uniform float alpha_cut = 0.45;
uniform vec3 translucency : source_color = vec3(0.32, 0.42, 0.1);

void vertex() {
	VERTEX += wind_offset(VERTEX, COLOR, MODEL_MATRIX, TIME);
}

void fragment() {
	vec4 c = texture(albedo_tex, UV);
	ALBEDO = c.rgb * tint * COLOR.r;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = alpha_cut;
	ROUGHNESS = 0.75;
	SPECULAR = 0.25;
	BACKLIGHT = translucency * COLOR.r;
	AO = mix(0.6, 1.0, COLOR.r);
}
