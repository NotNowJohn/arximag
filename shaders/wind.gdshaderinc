// Общий ветер для растительности. COLOR.a вершины — сила качания (0 у корня, 1 на кончике).
uniform float wind_strength = 0.14;
uniform float wind_speed = 1.2;

vec3 wind_offset(vec3 vertex, vec4 color, mat4 model, float time) {
	vec3 origin = model[3].xyz;
	float ph = origin.x * 0.37 + origin.z * 0.21;
	float s = color.a;
	float gust = 0.6 + 0.4 * sin(time * 0.35 + origin.x * 0.01);
	vec3 w = vec3(
		sin(time * wind_speed + ph) + 0.35 * sin(time * 2.7 * wind_speed + ph * 1.7 + vertex.y * 0.8),
		0.0,
		0.6 * cos(time * 0.83 * wind_speed + ph) + 0.3 * sin(time * 3.1 * wind_speed + vertex.x));
	return w * wind_strength * gust * s * (0.3 + vertex.y * 0.08);
}
