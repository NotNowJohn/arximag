extends CanvasLayer
## Отладочная информация (F3): FPS, видеокарта, позиция героя, подсказки.

@export var player: Node3D
@export var day_night: Node
@onready var label: Label = $Label


func _ready() -> void:
	label.text = ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		visible = not visible


func _process(_delta: float) -> void:
	if not visible:
		return
	var pos := player.global_position if player else Vector3.ZERO
	var st := ""
	if player and player.has_method("state_name"):
		var v: Vector3 = player.velocity
		st = "Состояние: %s · скорость %.1f м/с\n" % [player.state_name(), Vector2(v.x, v.z).length()]
	st += "Кадр: %.1f млн треугольников, %d вызовов отрисовки\n" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)]
	if day_night and day_night.has_method("clock_text"):
		st += "Время: %s  ([ и ] — час назад/вперёд)\n" % day_night.clock_text()
	label.text = "Arximag · этап 2\nFPS: %d\nGPU: %s\nПозиция: %.1f, %.1f, %.1f\n%s\nWASD — движение · Shift — спринт · Ctrl — шаг · Пробел — прыжок\nМышь — камера · Esc — освободить курсор · F11 — полный экран · F3 — скрыть" % [
		Engine.get_frames_per_second(),
		RenderingServer.get_video_adapter_name(),
		pos.x, pos.y, pos.z, st,
	]
