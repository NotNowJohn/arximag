extends Node
## Глобальная инициализация: раскладка управления и общие горячие клавиши.
## Управление задаётся кодом, чтобы позже легко сделать экран переназначения клавиш.

const KEYS := {
	"move_forward": [KEY_W],
	"move_back": [KEY_S],
	"move_left": [KEY_A],
	"move_right": [KEY_D],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"walk": [KEY_CTRL],
	"crouch": [KEY_C],
	"interact": [KEY_E],
	"dodge": [KEY_ALT],
	"lock_on": [KEY_TAB],
	"element_air": [KEY_1],
	"element_fire": [KEY_2],
	"element_water": [KEY_3],
	"element_earth": [KEY_4],
	"ability_1": [KEY_Q],
	"ability_2": [KEY_F],
	"ability_3": [KEY_R],
	"map": [KEY_M],
	"inventory": [KEY_I],
	"pause": [KEY_ESCAPE],
	"toggle_debug": [KEY_F3],
	"toggle_fullscreen": [KEY_F11],
	"time_back": [KEY_BRACKETLEFT],
	"time_forward": [KEY_BRACKETRIGHT],
}

const MOUSE := {
	"attack": MOUSE_BUTTON_LEFT,
	"attack_heavy": MOUSE_BUTTON_RIGHT,
	"lock_on": MOUSE_BUTTON_MIDDLE,
}


func _enter_tree() -> void:
	_register_inputs()


func _register_inputs() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key: Key in KEYS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	for action: String in MOUSE:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var mb := InputEventMouseButton.new()
		mb.button_index = MOUSE[action]
		InputMap.action_add_event(action, mb)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
