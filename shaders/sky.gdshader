shader_type sky;
// Небо: дневной градиент, рассвет/закат, ночь со звёздами, солнце (LIGHT0), луна (LIGHT1), облака.

uniform vec3 day_top : source_color = vec3(0.2, 0.42, 0.78);
uniform vec3 day_horizon : source_color = vec3(0.66, 0.77, 0.9);
uniform vec3 sunset : source_color = vec3(1.0, 0.48, 0.2);
uniform vec3 night_top : source_color = vec3(0.004, 0.008, 0.025);
uniform vec3 night_horizon : source_color = vec3(0.02, 0.035, 0.07);
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
uniform float cloud_cover = 0.5;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 dir = EYEDIR;
	vec3 sun = LIGHT0_ENABLED ? -LIGHT0_DIRECTION : vec3(0.0, -1.0, 0.0);
	float sun_h = sun.y;
	float day = smoothstep(-0.12, 0.25, sun_h);
	float up = clamp(dir.y, 0.0, 1.0);
	float hor = 1.0 - up;

	vec3 col_day = mix(day_horizon, day_top, pow(up, 0.55));
	vec3 col_night = mix(night_horizon, night_top, pow(up, 0.5));
	vec3 col = mix(col_night, col_day, day);

	// Зарево рассвета/заката у горизонта со стороны солнца
	float toward = max(dot(normalize(dir.xz + 1e-4), normalize(sun.xz + 1e-4)), 0.0);
	float glow = (1.0 - smoothstep(0.0, 0.35, abs(sun_h))) * pow(hor, 4.0) * (0.35 + 0.65 * pow(toward, 3.0));
	col = mix(col, sunset, glow * 0.85);

	// Солнечный диск и ореол
	float sd = dot(dir, sun);
	col += vec3(1.0, 0.9, 0.7) * smoothstep(0.9993, 0.9997, sd) * 30.0 * step(-0.05, sun_h);
	col += vec3(1.0, 0.75, 0.5) * pow(max(sd, 0.0), 300.0) * 1.5 * day;

	// Звёзды
	float night = 1.0 - smoothstep(-0.2, 0.05, sun_h);
	if (night > 0.0 && dir.y > 0.0) {
		vec3 cell = floor(dir * 260.0);
		float s = hash(cell);
		float star = step(0.9965, s) * (0.5 + 0.5 * sin(TIME * (1.0 + s * 4.0) + s * 40.0));
		col += vec3(0.85, 0.9, 1.0) * star * night * up * 1.4;
	}

	// Луна
	if (LIGHT1_ENABLED) {
		vec3 moon = -LIGHT1_DIRECTION;
		float md = dot(dir, moon);
		col += vec3(0.85, 0.9, 1.0) * smoothstep(0.9990, 0.9994, md) * 2.5 * night;
		col += vec3(0.4, 0.5, 0.7) * pow(max(md, 0.0), 80.0) * 0.25 * night;
	}

	// Облака на «куполе»
	if (dir.y > 0.0) {
		vec2 cuv = dir.xz / (dir.y + 0.12) * 0.25 + TIME * vec2(0.004, 0.0015);
		float c = texture(clouds, cuv).r;
		c = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + 0.35, c) * smoothstep(0.0, 0.18, dir.y);
		vec3 cloud_col = mix(vec3(0.03, 0.04, 0.07), mix(vec3(1.0, 0.62, 0.42), vec3(1.0), day), max(day, 0.15));
		cloud_col *= 0.75 + 0.25 * texture(clouds, cuv * 1.7 + 0.3).r;
		col = mix(col, cloud_col, c * 0.85);
	}

	COLOR = col;
}
