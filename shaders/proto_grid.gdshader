shader_type spatial;
// Прототипная сетка для тестовых уровней: метровые клетки и линии каждые 10 м.

uniform vec3 base_color : source_color = vec3(0.34, 0.36, 0.38);
uniform vec3 line_color : source_color = vec3(0.85, 0.87, 0.9);
uniform float roughness_value = 0.9;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid(vec2 p, float size, float width) {
	vec2 g = abs(fract(p / size - 0.5) - 0.5) / fwidth(p / size);
	return 1.0 - clamp(min(g.x, g.y) - width, 0.0, 1.0);
}

void fragment() {
	vec2 p = world_pos.xz;
	if (abs(NORMAL.y) < 0.5) {
		p = abs(NORMAL.x) > 0.5 ? world_pos.zy : world_pos.xy;
	}
	float fine = grid(p, 1.0, 0.5) * 0.35;
	float coarse = grid(p, 10.0, 1.0);
	ALBEDO = mix(base_color, line_color, max(fine, coarse));
	ROUGHNESS = roughness_value;
}
