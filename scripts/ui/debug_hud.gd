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
	label.text = "Arximag · этап 0\nFPS: %d\nGPU: %s\nПозиция: %.1f, %.1f, %.1f\n\nWASD — ходьба · Shift — бег · Пробел — прыжок\nМышь — камера · Esc — освободить курсор · F11 — полный экран · F3 — скрыть" % [
		Engine.get_frames_per_second(),
		RenderingServer.get_video_adapter_name(),
		pos.x, pos.y, pos.z,
	]
