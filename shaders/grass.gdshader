shader_type spatial;
render_mode cull_disabled;
// Трава: градиент от тёмного основания к светлому кончику, ветер, плавное исчезновение у границы.
#include "res://shaders/wind.gdshaderinc"

uniform vec3 base_color : source_color = vec3(0.1, 0.12, 0.04);
uniform vec3 tip_color : source_color = vec3(0.36, 0.42, 0.15);
uniform vec3 dry_color : source_color = vec3(0.55, 0.5, 0.25);
uniform float fade_radius = 52.0;
uniform sampler2D variation : filter_linear, repeat_enable;

varying float tip;
varying float dryness;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float d = length(world.xz - cam.xz);
	float fade = 1.0 - smoothstep(fade_radius - 14.0, fade_radius, d);
	VERTEX.y *= fade;
	VERTEX += wind_offset(VERTEX, COLOR, MODEL_MATRIX, TIME) * 2.2;
	tip = COLOR.r;
	vec3 origin = MODEL_MATRIX[3].xyz;
	dryness = texture(variation, origin.xz * 0.01).r;
	// Мягкое освещение травы: нормаль ближе к вертикали
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.7) + vec3(0.0, 0.05, 0.0));
}

void fragment() {
	vec3 tipc = mix(tip_color, dry_color, smoothstep(0.55, 0.8, dryness));
	ALBEDO = mix(base_color, tipc, pow(clamp(tip, 0.0, 1.0), 0.8));
	ROUGHNESS = 0.7;
	SPECULAR = 0.12;
	BACKLIGHT = vec3(0.18, 0.24, 0.06) * tip;
	AO = mix(0.4, 1.0, tip);
}
