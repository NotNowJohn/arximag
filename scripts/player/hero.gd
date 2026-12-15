class_name Hero
extends CharacterBody3D
## Герой: движение от третьего лица в духе AC, прыжки, падения, приземления, кувырок.
## Анимационный граф собирается в коде (см. _build_animation_tree), анимации — Catalog.

enum State { GROUND, AIR, LANDING, ROLL, SWIM, HANG, CLIMB_UP, WALL_CLIMB, VAULT }

# --- Скорости подобраны под темп анимаций Mixamo, чтобы ноги не скользили.
@export var walk_speed := 1.5
@export var run_speed := 3.8
@export var sprint_speed := 6.0
@export var acceleration := 9.0
@export var air_control := 2.5
@export var turn_speed := 10.0
@export var jump_velocity := 5.6
@export var gravity_scale := 1.6

# --- Приземление: пороги скорости падения (м/с).
@export var soft_landing_speed := 6.0
@export var hard_landing_speed := 12.0
@export var roll_speed := 4.5

# --- Вода и плавание.
@export var water_level := 0.0
@export var swim_speed := 2.2
@export var swim_sprint_speed := 3.4
## На какой глубине (м от поверхности до ступней) герой начинает плыть.
@export var swim_depth := 1.35
# --- Паркур.
## Ступни ниже края уступа в висе (руки на краю).
@export var hang_drop := 2.2
## Отступ от стены в висе и на стене.
@export var wall_gap := 0.38
@export var shimmy_speed := 0.9
@export var wall_climb_speed := 1.2
@export var wall_side_speed := 0.8
## Ускорение анимаций паркура (оригиналы Mixamo медленные для игры).
const SCRIPTED_SPEED := {"climb_up": 1.8, "vault": 1.3}

## Сколько можно «висеть» над краем, прежде чем начнётся падение (убирает дрожь на склонах).
@export var coyote_time := 0.15

# --- Камера.
@export var mouse_sensitivity := 0.0025
@export var camera_smoothing := 18.0
@export var base_fov := 70.0
@export var sprint_fov := 77.0

## Подключаем напрямую: так скрипт работает даже без обновлённого кэша классов Godot.
const Sensor := preload("res://scripts/player/parkour_sensor.gd")
const Catalog := preload("res://scripts/player/anim_catalog.gd")

const ANIM_SPEEDS := {"idle": 0.0, "walk": 1.5, "run": 3.8, "sprint": 6.0}

@onready var visual: Node3D = $Visual
@onready var model: Node3D = $Visual/Model
@onready var anim_tree: AnimationTree = $AnimationTree
@onready var cam_rig: Node3D = $CameraRig
@onready var cam_pivot: Node3D = $CameraRig/Pivot
@onready var spring_arm: SpringArm3D = $CameraRig/Pivot/SpringArm
@onready var camera: Camera3D = $CameraRig/Pivot/SpringArm/Camera

var state: State = State.GROUND
var state_time := 0.0
var air_time := 0.0
var last_fall_speed := 0.0
var input_enabled := true

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _lock_time := 0.0
var _roll_dir := Vector3.ZERO
var _playback: AnimationNodeStateMachinePlayback
var _anim_state := ""
var _coyote := 0.0
var _parkour_cd := 0.0
var _ledge := {}
var _move_anim := ""
var _move_t := 0.0
var _move_start := Vector3.ZERO
var _move_scale := Vector3.ONE
var _move_basis := Basis()
var _move_end_speed := 0.0
## После зацепа держим вис, пока игрок не отпустит «вперёд» (иначе зажатая W сразу поднимает наверх).
var _hang_lock := false
## Уступы ниже этой высоты игнорируются при лазании (чтобы не цепляться снова за только что отпущенный).
var _ignore_ledge_below := -INF
var _underwater_fx: ColorRect
var _base_fog_density := -1.0


func _ready() -> void:
	_fix_materials(model)
	var mixer := model.find_children("*", "AnimationPlayer", true, false)
	for p: AnimationPlayer in mixer:
		p.active = false
	_build_animation_tree()
	spring_arm.add_excluded_object(get_rid())
	cam_rig.top_level = true
	# Камеру сглаживаем сами в _process, физическая интерполяция ей не нужна.
	cam_rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(50.0)
	floor_constant_speed = true
	_make_underwater_fx()
	cam_rig.global_position = global_position + Vector3.UP * 1.6
	cam_rig.rotation.y = visual.global_rotation.y
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Материал Mixamo приходит полупрозрачным (alpha 0.8) — делаем его непрозрачным.
func _fix_materials(root: Node) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src is StandardMaterial3D:
				var m: StandardMaterial3D = src.duplicate()
				m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				m.albedo_color.a = 1.0
				m.roughness = 0.8
				mi.set_surface_override_material(i, m)


func _build_animation_tree() -> void:
	anim_tree.add_animation_library("", Catalog.build_library())
	anim_tree.root_node = anim_tree.get_path_to(model)

	var sm := AnimationNodeStateMachine.new()

	var loco := AnimationNodeBlendTree.new()
	var bs := AnimationNodeBlendSpace1D.new()
	bs.sync = true
	for n: String in ANIM_SPEEDS:
		var node := AnimationNodeAnimation.new()
		node.animation = n
		bs.add_blend_point(node, ANIM_SPEEDS[n], -1, n)
	bs.min_space = 0.0
	bs.max_space = 6.0
	loco.add_node("bs", bs, Vector2(0, 0))
	loco.add_node("ts", AnimationNodeTimeScale.new(), Vector2(200, 0))
	loco.connect_node("ts", 0, "bs")
	loco.connect_node("output", 0, "ts")
	sm.add_node("loco", loco)

	for n in ["jump_run", "jump_stand", "fall", "land", "land_hard", "roll", "hang", "shimmy_l", "shimmy_r", "climb_up", "wall_climb", "vault"]:
		var node := AnimationNodeAnimation.new()
		node.animation = n
		if SCRIPTED_SPEED.has(n):
			node.use_custom_timeline = true
			node.timeline_length = Catalog.anim_length(n) / SCRIPTED_SPEED[n]
			node.stretch_time_scale = true
			node.loop_mode = Animation.LOOP_NONE
		sm.add_node(n, node)

	var names := ["loco", "jump_run", "jump_stand", "fall", "land", "land_hard", "roll", "hang", "shimmy_l", "shimmy_r", "climb_up", "wall_climb", "vault"]
	for a: String in names:
		for b: String in names:
			if a == b:
				continue
			var tr := AnimationNodeStateMachineTransition.new()
			tr.xfade_time = 0.3 if b == "fall" else 0.15
			if a in ["land", "land_hard", "roll"] and b == "loco":
				tr.xfade_time = 0.3
			sm.add_transition(a, b, tr)
	var start := AnimationNodeStateMachineTransition.new()
	sm.add_transition("Start", "loco", start)

	anim_tree.tree_root = sm
	anim_tree.active = true
	_playback = anim_tree.get("parameters/playback")
	_playback.start("loco")
	_anim_state = "loco"


func _travel(n: String) -> void:
	if _anim_state == n:
		return
	_anim_state = n
	_playback.travel(n)


# ------------------------------------------------------------------ ввод и камера

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam_rig.rotation.y -= event.relative.x * mouse_sensitivity
		cam_pivot.rotation.x = clampf(cam_pivot.rotation.x - event.relative.y * mouse_sensitivity,
			deg_to_rad(-70), deg_to_rad(55))
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	# Камера следует за интерполированной позицией героя — без дрожания на 240 Гц.
	var target := get_global_transform_interpolated().origin + Vector3.UP * 1.6
	cam_rig.global_position = cam_rig.global_position.lerp(target, 1.0 - exp(-camera_smoothing * delta))
	_update_underwater()
	var sprinting := state == State.GROUND and _horizontal_speed() > run_speed + 0.5
	camera.fov = lerpf(camera.fov, sprint_fov if sprinting else base_fov, 1.0 - exp(-4.0 * delta))


func _make_underwater_fx() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	_underwater_fx = ColorRect.new()
	_underwater_fx.color = Color(0.05, 0.22, 0.28, 0.45)
	_underwater_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_underwater_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_underwater_fx.visible = false
	layer.add_child(_underwater_fx)
	add_child(layer)


func _update_underwater() -> void:
	var under := camera.global_position.y < water_level - 0.05
	if _underwater_fx.visible == under:
		return
	_underwater_fx.visible = under
	var env := get_world_3d().environment
	if env == null:
		return
	if _base_fog_density < 0.0:
		_base_fog_density = env.fog_density
	env.fog_density = 0.12 if under else _base_fog_density


func move_input() -> Vector2:
	if not input_enabled:
		return Vector2.ZERO
	return Input.get_vector("move_left", "move_right", "move_forward", "move_back")


# ------------------------------------------------------------------ физика

func _physics_process(delta: float) -> void:
	state_time += delta
	var g := _gravity * gravity_scale
	var input := move_input()
	var wish := Basis(Vector3.UP, cam_rig.global_rotation.y) * Vector3(input.x, 0, input.y)
	wish.y = 0
	var amount := minf(input.length(), 1.0)
	_parkour_cd = maxf(0.0, _parkour_cd - delta)

	if state in [State.HANG, State.CLIMB_UP, State.WALL_CLIMB, State.VAULT]:
		_parkour_physics(input, delta)
		return

	match state:
		State.GROUND:
			_ground_move(wish, amount, delta)
			if input_enabled and amount > 0.5 and Input.is_action_pressed("sprint") and _parkour_cd <= 0.0:
				if _try_parkour(wish.normalized()):
					return
			_coyote = 0.0 if is_on_floor() else _coyote + delta
			if input_enabled and Input.is_action_just_pressed("jump"):
				_jump()
			elif _coyote > coyote_time:
				_enter_air(false)
		State.SWIM:
			var sp := swim_sprint_speed if Input.is_action_pressed("sprint") and input_enabled else swim_speed
			var target_h := wish.normalized() * sp * amount
			velocity.x = move_toward(velocity.x, target_h.x, 6.0 * delta)
			velocity.z = move_toward(velocity.z, target_h.z, 6.0 * delta)
			# Ныряние: C — вниз, Пробел — вверх; без нажатий всплываем к поверхности.
			var want_vy := 0.0
			if input_enabled and Input.is_action_pressed("crouch"):
				want_vy = -2.2
			elif input_enabled and Input.is_action_pressed("jump"):
				want_vy = 2.2
			else:
				var want_y := water_level - swim_depth
				want_vy = clampf((want_y - global_position.y) * 2.0, -1.5, 1.2)
			velocity.y = lerpf(velocity.y, want_vy, 1.0 - exp(-5.0 * delta))
			if global_position.y > water_level - swim_depth + 0.05:
				velocity.y = minf(velocity.y, 0.0)
			_travel("loco")
		State.AIR:
			air_time += delta
			velocity.y -= g * delta
			var target := wish.normalized() * maxf(_horizontal_speed(), run_speed) * amount
			velocity.x = move_toward(velocity.x, target.x, air_control * delta)
			velocity.z = move_toward(velocity.z, target.z, air_control * delta)
			if velocity.y < 0.0:
				last_fall_speed = -velocity.y
			if air_time > 0.35 and velocity.y < -1.0:
				_travel("fall")
			if air_time > 0.08 and _parkour_cd <= 0.0 and velocity.y < 3.0:
				var dir := wish.normalized() if amount > 0.3 else Vector3(velocity.x, 0, velocity.z).normalized()
				if dir.length() > 0.1 and _try_grab_from_air(dir):
					return
		State.LANDING:
			_lock_time -= delta
			velocity.x = move_toward(velocity.x, 0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0, 20.0 * delta)
			if _lock_time <= 0.0:
				_set_state(State.GROUND)
		State.ROLL:
			_lock_time -= delta
			var s := roll_speed * clampf(_lock_time / 0.9, 0.3, 1.0)
			velocity.x = _roll_dir.x * s
			velocity.z = _roll_dir.z * s
			if _lock_time <= 0.0:
				_set_state(State.GROUND)

	if state != State.AIR and state != State.SWIM and not is_on_floor():
		velocity.y -= g * delta
	elif state != State.AIR and state != State.SWIM:
		velocity.y = minf(velocity.y, 0.0)

	var was_air := state == State.AIR
	move_and_slide()
	var depth := water_level - global_position.y
	if state != State.SWIM and depth > swim_depth:
		_set_state(State.SWIM)
		_travel("loco")
	elif state == State.SWIM and depth < swim_depth - 0.25 and is_on_floor():
		_set_state(State.GROUND)
	elif was_air and is_on_floor() and velocity.y <= 0.0:
		_land()

	if state != State.LANDING:
		_face(wish if state != State.ROLL else _roll_dir, delta)
	_update_locomotion_blend()

	if global_position.y < -50.0:
		global_position = Vector3(0, 2, 8)
		velocity = Vector3.ZERO
		_set_state(State.GROUND)


# ------------------------------------------------------------------ паркур

func _try_parkour(dir: Vector3) -> bool:
	var p := Sensor.probe(self, global_position, dir)
	if p.is_empty():
		return false
	if p.has("height"):
		var h: float = p["height"]
		if h > 0.45 and h < 1.4 and p["thin"]:
			_start_vault(p)
			return true
		if h >= 1.4 and h <= hang_drop + 0.6 and p["climbable"]:
			_start_hang(p)
			return true
	if p["climbable"]:
		_start_wall_climb(p)
		return true
	return false


func _try_grab_from_air(dir: Vector3) -> bool:
	var p := Sensor.probe(self, global_position, dir, 0.8)
	if p.is_empty() or not p["climbable"]:
		return false
	if p.has("height"):
		var h: float = p["height"]
		if h > 0.9 and h < hang_drop + 0.5:
			_start_hang(p)
			return true
		return false
	_start_wall_climb(p)
	return true


func _face_wall(n: Vector3) -> void:
	visual.rotation.y = atan2(n.x, n.z)


func _start_hang(p: Dictionary) -> void:
	_ledge = p
	var n: Vector3 = p["normal"]
	var w: Vector3 = p["wall"]
	_face_wall(n)
	global_position = Vector3(w.x, (p["ledge_y"] as float) - hang_drop, w.z) + n * wall_gap
	velocity = Vector3.ZERO
	# С края стены (лезли вверх) — продолжаем подъём без остановки; после прыжка/разбега — висим.
	_hang_lock = state != State.WALL_CLIMB
	_set_state(State.HANG)
	_travel("hang")


func _start_wall_climb(p: Dictionary) -> void:
	_ledge = p
	var n: Vector3 = p["normal"]
	var w: Vector3 = p["wall"]
	_face_wall(n)
	global_position = Vector3(w.x, global_position.y + 0.3, w.z) + n * wall_gap
	velocity = Vector3.ZERO
	_set_state(State.WALL_CLIMB)
	_travel("wall_climb")


## Запускает движение по записанной траектории анимации так, чтобы закончить в точке end.
func _start_scripted(anim_name: String, end: Vector3, new_state: State, end_speed := 0.0) -> void:
	_move_anim = anim_name
	_move_t = 0.0
	_move_start = global_position
	_move_basis = model.global_basis.orthonormalized()
	var total := Catalog.root_offset(anim_name, Catalog.anim_length(anim_name))
	var want := _move_basis.inverse() * (end - global_position)
	_move_scale = Vector3(0.0,
		want.y / total.y if absf(total.y) > 0.05 else 0.0,
		want.z / total.z if absf(total.z) > 0.05 else 0.0)
	_move_end_speed = end_speed
	velocity = Vector3.ZERO
	_set_state(new_state)
	_travel(anim_name)


func _start_vault(p: Dictionary) -> void:
	var n: Vector3 = p["normal"]
	_face_wall(n)
	var w: Vector3 = p["wall"]
	var land := w - n * 1.5
	if p.has("beyond"):
		var b: Vector3 = p["beyond"]
		land = Vector3(b.x, b.y, b.z) - n * 0.3
	land.y = maxf(land.y, global_position.y - 1.0)
	_start_scripted("vault", land, State.VAULT, run_speed)


func _start_climb_up() -> void:
	var n: Vector3 = _ledge["normal"]
	var top: Vector3 = _ledge["top"]
	var end := Vector3(top.x, top.y, top.z) - n * 0.45
	var sy := Sensor.surface_y(self, end)
	if not is_nan(sy):
		end.y = sy
	if Sensor.has_room(self, end):
		_start_scripted("climb_up", end, State.CLIMB_UP)
		return
	# Наверху нет места (например, выступ фундамента под стеной) — лезем по стене выше.
	if _ledge.get("climbable", false):
		_ignore_ledge_below = (_ledge["ledge_y"] as float) + 0.3
		global_position += Vector3.UP * 0.35
		_set_state(State.WALL_CLIMB)
		_travel("wall_climb")


func _drop_from_wall(push := 1.2) -> void:
	var n: Vector3 = _ledge.get("normal", Vector3.ZERO)
	velocity = n * push
	_parkour_cd = 0.5
	_enter_air(false)


func _parkour_physics(input: Vector2, delta: float) -> void:
	var n: Vector3 = _ledge.get("normal", Vector3.FORWARD)
	var right := (-n).cross(Vector3.UP).normalized()
	match state:
		State.HANG:
			if input_enabled and (Input.is_action_just_pressed("crouch") or Input.is_action_just_pressed("move_back")):
				_drop_from_wall()
				return
			if _hang_lock and input.y > -0.3:
				_hang_lock = false
			if input_enabled and ((input.y < -0.5 and not _hang_lock) or Input.is_action_just_pressed("jump")):
				_start_climb_up()
				if state == State.CLIMB_UP:
					return
			if absf(input.x) > 0.3:
				var step := right * signf(input.x) * shimmy_speed * delta
				var feet := global_position + step
				# Ищем продолжение уступа на уровне рук.
				var p := Sensor.probe(self, feet + Vector3(0, hang_drop - 1.9, 0), -n, wall_gap + 0.5, 2.2)
				if not p.is_empty() and p.has("ledge_y") and absf((p["ledge_y"] as float) - (_ledge["ledge_y"] as float)) < 0.4:
					_ledge = p
					var w: Vector3 = p["wall"]
					global_position = Vector3(w.x, (p["ledge_y"] as float) - hang_drop, w.z) + (p["normal"] as Vector3) * wall_gap
					_face_wall(p["normal"])
					_travel("shimmy_r" if input.x > 0 else "shimmy_l")
				else:
					_travel("hang")
			else:
				_travel("hang")
		State.WALL_CLIMB:
			if input_enabled and Input.is_action_just_pressed("crouch"):
				_drop_from_wall()
				return
			if input_enabled and Input.is_action_just_pressed("jump"):
				velocity = n * 4.0 + Vector3.UP * 4.5
				_parkour_cd = 0.6
				_enter_air(true)
				return
			var move := Vector3.UP * (-input.y) * wall_climb_speed + right * input.x * wall_side_speed
			var next := global_position + move * delta
			var p := Sensor.probe(self, next, -n, wall_gap + 0.6, 2.4)
			if p.is_empty():
				# Стена кончилась сбоку или снизу — отпускаем.
				_drop_from_wall(0.5)
				return
			if p.has("ledge_y") and (p["ledge_y"] as float) > _ignore_ledge_below and (p["ledge_y"] as float) - next.y < hang_drop + 0.2:
				_ignore_ledge_below = -INF
				_start_hang(p)
				return
			_ledge = p
			var w: Vector3 = p["wall"]
			global_position = Vector3(w.x, next.y, w.z) + (p["normal"] as Vector3) * wall_gap
			_face_wall(p["normal"])
			if is_on_floor() and input.y > 0.5:
				_set_state(State.GROUND)
		State.CLIMB_UP, State.VAULT:
			_move_t += delta * SCRIPTED_SPEED.get(_move_anim, 1.0)
			var length := Catalog.anim_length(_move_anim)
			var o := Catalog.root_offset(_move_anim, _move_t)
			global_position = _move_start + _move_basis * Vector3(o.x * _move_scale.x, o.y * _move_scale.y, o.z * _move_scale.z)
			if _move_t >= length:
				var fwd := -visual.global_basis.z
				velocity = Vector3(fwd.x, 0, fwd.z) * _move_end_speed
				_parkour_cd = 0.3
				_set_state(State.GROUND)


func _ground_move(wish: Vector3, amount: float, delta: float) -> void:
	var speed := run_speed
	if Input.is_action_pressed("sprint") and input_enabled:
		speed = sprint_speed
	elif Input.is_action_pressed("walk") and input_enabled:
		speed = walk_speed
	speed *= amount
	var target := wish.normalized() * speed if wish.length() > 0.01 else Vector3.ZERO
	var rate := acceleration * (1.6 if target.length() < _horizontal_speed() else 1.0)
	var h := Vector3(velocity.x, 0, velocity.z).move_toward(target, rate * delta)
	velocity.x = h.x
	velocity.z = h.z
	_travel("loco")


func _jump() -> void:
	velocity.y = jump_velocity
	_enter_air(true)


func _enter_air(jumped: bool) -> void:
	_set_state(State.AIR)
	air_time = 0.0
	last_fall_speed = 0.0
	if jumped:
		_travel("jump_run" if _horizontal_speed() > 2.0 else "jump_stand")
	else:
		air_time = 0.2  # сошёл с края — быстрее переходим в падение


func _land() -> void:
	var impact := last_fall_speed
	var moving := _horizontal_speed() > 2.5
	if impact >= soft_landing_speed and moving:
		_roll_dir = Vector3(velocity.x, 0, velocity.z).normalized()
		_lock_time = 0.95
		_set_state(State.ROLL)
		_travel("roll")
	elif impact >= hard_landing_speed:
		_lock_time = 1.1
		_set_state(State.LANDING)
		_travel("land_hard")
	elif impact >= soft_landing_speed or air_time > 0.9:
		_lock_time = 0.3
		_set_state(State.LANDING)
		_travel("land")
	else:
		_set_state(State.GROUND)
		_travel("loco")


func _set_state(s: State) -> void:
	state = s
	state_time = 0.0
	if s == State.GROUND:
		_travel("loco")


func _face(dir: Vector3, delta: float) -> void:
	if dir.length() < 0.01:
		return
	var yaw := atan2(-dir.x, -dir.z)
	var rate := turn_speed * (0.6 if _horizontal_speed() > run_speed + 0.5 else 1.0)
	if state == State.AIR:
		rate *= 0.3
	visual.rotation.y = lerp_angle(visual.rotation.y, yaw, 1.0 - exp(-rate * delta))


func _horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func _update_locomotion_blend() -> void:
	var sp := _horizontal_speed()
	anim_tree.set("parameters/loco/bs/blend_position", minf(sp, 6.0))
	anim_tree.set("parameters/loco/ts/scale", maxf(1.0, sp / sprint_speed))


func state_name() -> String:
	return "%s / %s" % [State.keys()[state], _anim_state]
