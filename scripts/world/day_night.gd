extends Node3D
## Простой цикл дня и ночи: вращает солнце и меняет его цвет и яркость.
## Полноценная версия (луна, звёзды, ночное освещение) — этап 2.

@export var sun: DirectionalLight3D
@export var environment: WorldEnvironment
## Длина суток в секундах реального времени.
@export var day_length := 600.0
## Время суток 0..1 (0.25 — рассвет, 0.5 — полдень, 0.75 — закат).
@export_range(0.0, 1.0) var time_of_day := 0.38
@export var paused := false


func _process(delta: float) -> void:
	if not paused:
		time_of_day = fmod(time_of_day + delta / day_length, 1.0)
	_apply()


func _apply() -> void:
	if sun == null:
		return
	var angle := (time_of_day - 0.25) * TAU  # 0 на рассвете, PI/2 в полдень
	sun.rotation = Vector3(-sin(angle) * PI * 0.5 - 0.05, deg_to_rad(-35), 0)
	var height := sin(angle)
	var day := clampf(height * 3.0 + 0.2, 0.0, 1.0)
	var warm := 1.0 - clampf(height * 2.0, 0.0, 1.0)
	sun.light_energy = day * 1.4
	sun.light_color = Color(1.0, 0.95 - warm * 0.35, 0.9 - warm * 0.55)
	sun.visible = day > 0.01
	if environment and environment.environment:
		environment.environment.ambient_light_energy = lerpf(0.12, 1.0, day)
