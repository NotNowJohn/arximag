shader_type spatial;
render_mode cull_disabled;
// Ландшафт: трава / лесная подстилка / скала / песок, смешивание по уклону, высоте и шуму.
// Скала — трёхпроекционная (triplanar), чтобы не растягивалась на крутых склонах.

group_uniforms grass;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_arm : filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms ground;
uniform sampler2D ground_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ground_arm : filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms rock;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_arm : filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms sand;
uniform sampler2D sand_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_arm : filter_linear_mipmap_anisotropic, repeat_enable;
group_uniforms;
uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;

uniform float grass_scale = 0.16;
uniform float ground_scale = 0.2;
uniform float rock_scale = 0.08;
uniform float sand_scale = 0.25;
uniform float water_level = 0.0;
uniform float sand_band = 2.2;
uniform float rock_slope_start = 0.32;
uniform float rock_slope_end = 0.48;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// Две выборки разного масштаба: убирает заметные повторы текстуры.
vec4 sample2(sampler2D t, vec2 uv) {
	return mix(texture(t, uv), texture(t, uv * 0.31 + vec2(0.37, 0.71)), 0.35);
}

vec3 unpack_n(vec4 c) {
	return c.rgb * 2.0 - 1.0;
}

void fragment() {
	vec2 uv = wpos.xz;
	float slope = 1.0 - clamp(wnorm.y, 0.0, 1.0);
	float macro = texture(macro_noise, uv * 0.004).r;
	float macro2 = texture(macro_noise, uv * 0.021 + 0.5).r;

	// Веса слоёв
	float w_rock = smoothstep(rock_slope_start, rock_slope_end, slope + (macro2 - 0.5) * 0.12);
	float w_sand = 1.0 - smoothstep(water_level + sand_band * 0.4, water_level + sand_band, wpos.y + (macro2 - 0.5) * 1.2);
	float w_ground = smoothstep(0.45, 0.65, macro + (macro2 - 0.5) * 0.3) * (1.0 - w_sand);
	w_sand *= (1.0 - w_rock);
	w_ground *= (1.0 - w_rock);
	float w_grass = max(0.0, 1.0 - w_rock - w_sand - w_ground);

	// Плоские слои: выборки только для слоёв с заметным весом (обычно 1–2 из 4).
	// Двойная выборка против повторов — только для цвета.
	vec2 g_uv = uv * grass_scale;
	vec2 d_uv = uv * ground_scale;
	vec2 s_uv = uv * sand_scale;
	vec3 alb = vec3(0.0);
	vec3 arm = vec3(0.0);
	vec3 t_flat = vec3(0.0);
	if (w_grass > 0.01) {
		alb += sample2(grass_albedo, g_uv).rgb * w_grass;
		arm += texture(grass_arm, g_uv).rgb * w_grass;
		t_flat += unpack_n(texture(grass_normal, g_uv)) * w_grass;
	}
	if (w_ground > 0.01) {
		alb += sample2(ground_albedo, d_uv).rgb * w_ground;
		arm += texture(ground_arm, d_uv).rgb * w_ground;
		t_flat += unpack_n(texture(ground_normal, d_uv)) * w_ground;
	}
	if (w_sand > 0.01) {
		alb += sample2(sand_albedo, s_uv).rgb * w_sand;
		arm += texture(sand_arm, s_uv).rgb * w_sand;
		t_flat += unpack_n(texture(sand_normal, s_uv)) * w_sand;
	}

	// Скала triplanar — только где она есть; проекции с малым весом пропускаем.
	vec3 r_alb = vec3(0.0);
	vec3 r_arm = vec3(0.0);
	vec3 r_off = vec3(0.0);
	if (w_rock > 0.01) {
		vec3 bw = pow(abs(wnorm), vec3(4.0));
		bw /= max(bw.x + bw.y + bw.z, 1e-4);
		vec3 rp = wpos * rock_scale;
		if (bw.x > 0.02) {
			r_alb += texture(rock_albedo, rp.zy).rgb * bw.x;
			r_arm += texture(rock_arm, rp.zy).rgb * bw.x;
			vec3 tx = unpack_n(texture(rock_normal, rp.zy));
			r_off += vec3(0.0, tx.y, tx.x) * bw.x;
		}
		if (bw.y > 0.02) {
			r_alb += texture(rock_albedo, rp.xz).rgb * bw.y;
			r_arm += texture(rock_arm, rp.xz).rgb * bw.y;
			vec3 ty = unpack_n(texture(rock_normal, rp.xz));
			r_off += vec3(ty.x, 0.0, ty.y) * bw.y;
		}
		if (bw.z > 0.02) {
			r_alb += texture(rock_albedo, rp.xy).rgb * bw.z;
			r_arm += texture(rock_arm, rp.xy).rgb * bw.z;
			vec3 tz = unpack_n(texture(rock_normal, rp.xy));
			r_off += vec3(tz.x, tz.y, 0.0) * bw.z;
		}
	}

	alb += r_alb * w_rock;
	arm += r_arm * w_rock;
	// Возмущаем геометрическую нормаль в мировом пространстве (у меша нет касательных).
	vec3 off = vec3(t_flat.x, 0.0, t_flat.y) * (1.0 - w_rock) + r_off * w_rock;
	// Защита от NaN: возмущённая нормаль всегда сохраняет составляющую вдоль геометрической.
	vec3 nn = wnorm + off * 0.9;
	nn += wnorm * max(0.0, 0.35 - dot(nn, wnorm));
	vec3 n_world = normalize(nn);

	// Цветовой шум: живая неоднородность травы на расстоянии
	// Дальний план: крупная выборка травы гасит «клетку» повторов
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float far_w = smoothstep(40.0, 160.0, dist) * w_grass;
	if (far_w > 0.01) {
		alb = mix(alb, texture(grass_albedo, uv * 0.012).rgb * 0.95, far_w * 0.7);
	}
	// Цвет: зеленее и живее, с крупными пятнами оттенков
	alb *= mix(0.86, 1.1, macro2);
	alb = mix(alb, alb * vec3(0.72, 0.95, 0.55), w_grass * (0.75 + 0.25 * macro));

	ALBEDO = alb;
	AO = arm.r;
	ROUGHNESS = clamp(arm.g, 0.35, 1.0);
	METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
}
