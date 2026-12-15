extends Node3D
## Смена дня и ночи: солнце и луна, цвет света, общий свет, туман.
## Время суток 0..1: 0.25 — рассвет (6:00), 0.5 — полдень, 0.75 — закат (18:00).
## Клавиши [ и ] — перемотка на час (для проверки).

@export var sun: DirectionalLight3D
@export var moon: DirectionalLight3D
@export var environment: WorldEnvironment
## Длина суток в секундах реального времени.
@export var day_length := 1440.0
@export_range(0.0, 1.0) var time_of_day := 0.36
@export var paused := false

const SUN_DAY := Color(1.0, 0.96, 0.9)
const SUN_LOW := Color(1.0, 0.62, 0.36)
const MOON_COLOR := Color(0.55, 0.65, 0.9)
const FOG_DAY := Color(0.64, 0.72, 0.82)
const FOG_DUSK := Color(0.75, 0.55, 0.45)
const FOG_NIGHT := Color(0.03, 0.045, 0.08)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("time_forward"):
		time_of_day = fmod(time_of_day + 1.0 / 24.0, 1.0)
	elif event.is_action_pressed("time_back"):
		time_of_day = fmod(time_of_day - 1.0 / 24.0 + 1.0, 1.0)


func _process(delta: float) -> void:
	if not paused:
		time_of_day = fmod(time_of_day + delta / day_length, 1.0)
	_apply()


func clock_text() -> String:
	var minutes := int(time_of_day * 24.0 * 60.0)
	return "%02d:%02d" % [minutes / 60, minutes % 60]


## Высота солнца: -1 (полночь) .. 1 (полдень).
func sun_height() -> float:
	return sin((time_of_day - 0.25) * TAU)


func _apply() -> void:
	if sun == null:
		return
	var a := (time_of_day - 0.25) * TAU
	# Солнце идёт с востока (+X) на запад, слегка наклонная траектория
	var sun_dir := Vector3(cos(a), sin(a), 0.35).normalized()
	_aim(sun, sun_dir)
	var h := sun_dir.y
	var day := clampf(smoothstep(-0.08, 0.2, h), 0.0, 1.0)
	var low := 1.0 - smoothstep(0.05, 0.45, h)
	sun.light_color = SUN_DAY.lerp(SUN_LOW, low)
	sun.light_energy = day * lerpf(0.6, 1.5, smoothstep(0.0, 0.5, h))
	sun.visible = h > -0.08
	sun.shadow_enabled = h > 0.0

	var night := 1.0 - smoothstep(-0.18, 0.05, h)
	if moon:
		_aim(moon, Vector3(-sun_dir.x, -sun_dir.y * 0.8 + 0.25, -0.2).normalized())
		moon.light_color = MOON_COLOR
		moon.light_energy = night * 0.22
		moon.visible = night > 0.01
		moon.shadow_enabled = night > 0.5

	if environment and environment.environment:
		var env := environment.environment
		env.ambient_light_energy = lerpf(0.08, 1.0, day)
		env.background_energy_multiplier = lerpf(0.35, 1.0, day)
		var fog := FOG_NIGHT.lerp(FOG_DAY, day)
		fog = fog.lerp(FOG_DUSK, low * day * 0.6)
		env.fog_light_color = fog
		env.volumetric_fog_albedo = fog
		env.tonemap_exposure = lerpf(1.6, 1.0, day)


func _aim(light: DirectionalLight3D, toward_light: Vector3) -> void:
	# DirectionalLight светит вдоль своей -Z: направляем -Z от источника к земле.
	var fwd := -toward_light
	var up := Vector3.UP if absf(fwd.y) < 0.99 else Vector3.FORWARD
	light.global_transform = Transform3D(Basis.looking_at(fwd, up), light.global_position)
