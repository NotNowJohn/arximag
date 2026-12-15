extends CanvasLayer
## Отладочная информация (F3): FPS, видеокарта, позиция героя, подсказки.

@export var player: Node3D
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
	label.text = "Arximag · этап 1\nFPS: %d\nGPU: %s\nПозиция: %.1f, %.1f, %.1f\n%s\nWASD — движение · Shift — спринт · Ctrl — шаг · Пробел — прыжок\nМышь — камера · Esc — освободить курсор · F11 — полный экран · F3 — скрыть" % [
		Engine.get_frames_per_second(),
		RenderingServer.get_video_adapter_name(),
		pos.x, pos.y, pos.z, st,
	]
