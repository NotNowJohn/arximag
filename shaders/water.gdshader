shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// Вода: цвет по глубине, преломление, рябь из двух слоёв, пена у берега.

uniform sampler2D DEPTH_TEXTURE : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D wave_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D wave_b : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 shallow : source_color = vec3(0.12, 0.32, 0.3);
uniform vec3 deep : source_color = vec3(0.015, 0.06, 0.09);
uniform float depth_fade = 0.22;
uniform float refraction = 0.025;
uniform float foam_width = 0.45;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz;
	vec3 na = texture(wave_a, uv * 0.045 + TIME * vec2(0.018, 0.011)).rgb;
	vec3 nb = texture(wave_b, uv * 0.11 - TIME * vec2(0.012, 0.024)).rgb;
	vec3 n = normalize(mix(na, nb, 0.5) * 2.0 - 1.0);
	NORMAL_MAP = n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 0.55;

	// Глубина воды под пикселем (в метрах вдоль луча)
	float d_raw = texture(DEPTH_TEXTURE, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d_raw, 1.0);
	behind.xyz /= behind.w;
	float thickness = max(VERTEX.z - behind.z, 0.0);
	float k = clamp(1.0 - exp(-thickness * depth_fade), 0.0, 1.0);

	vec2 ruv = SCREEN_UV + n.xy * refraction * k;
	vec3 under = texture(SCREEN_TEXTURE, ruv).rgb;
	vec3 water = mix(shallow, deep, k);
	vec3 col = mix(under * mix(vec3(1.0), shallow * 2.2, 0.6), water, smoothstep(0.0, 0.85, k));

	float foam = (1.0 - smoothstep(0.0, foam_width, thickness)) * smoothstep(0.35, 0.65, na.r + nb.g * 0.5);
	col = mix(col, vec3(0.85, 0.9, 0.9), foam * 0.6);

	ALBEDO = col;
	ROUGHNESS = 0.08 + foam * 0.5;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
