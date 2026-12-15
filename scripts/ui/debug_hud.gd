extends CanvasLayer
## Отладочная информация (F3): FPS, видеокарта, позиция героя, подсказки.

@export var player: Node3D
@export var day_night: Node
@onready var label: Label = $Label


const TOGGLES := {
	KEY_F5: "Трава",
	KEY_F6: "Деревья и кусты",
	KEY_F7: "Тени",
	KEY_F8: "Объёмный туман",
	KEY_F9: "SSAO + SSIL",
}
var _off := {}


func _ready() -> void:
	label.text = ""
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


## F5–F9: выключить/включить тяжёлые эффекты, чтобы найти, что съедает FPS.
func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: Key = event.physical_keycode
	if not TOGGLES.has(key):
		return
	_off[key] = not _off.get(key, false)
	var on: bool = not _off[key]
	var root := get_parent()
	match key:
		KEY_F5:
			var g := root.get_node_or_null("Grass")
			if g: g.visible = on
		KEY_F6:
			var v := root.get_node_or_null("Vegetation")
			if v: v.visible = on
		KEY_F7:
			for l: DirectionalLight3D in root.find_children("*", "DirectionalLight3D", false, false):
				l.shadow_enabled = on
		KEY_F8:
			var env := get_viewport().world_3d.environment
			if env: env.volumetric_fog_enabled = on
		KEY_F9:
			var env := get_viewport().world_3d.environment
			if env:
				env.ssao_enabled = on
				env.ssil_enabled = on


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
	var vp := get_viewport().get_viewport_rid()
	st += "Время кадра: CPU %.1f мс · GPU %.1f мс\n" % [
		RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
		RenderingServer.viewport_get_measured_render_time_gpu(vp)]
	var offs := PackedStringArray()
	for k in TOGGLES:
		offs.append("%s %s: %s" % [OS.get_keycode_string(k), TOGGLES[k], "выкл" if _off.get(k, false) else "вкл"])
	st += " · ".join(offs) + "\n"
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
