class_name AnimCatalog
extends RefCounted
## Собирает библиотеку анимаций героя из файлов Mixamo (assets/mixamo/*.fbx).
## Каждая запись: файл, цикл, начало и конец фрагмента (сек, -1 = до конца),
## и нужно ли «прижать» таз по высоте (для прыжков — высоту даёт физика).
## Горизонтальное смещение таза убирается всегда: двигает героя код, а не анимация.

const DIR := "res://assets/mixamo/"
const HIPS := "Skeleton3D:mixamorig1_Hips"
## Высота таза в воздушных анимациях после «прижатия».
const AIR_HIPS_Y := 0.95

const ENTRIES := {
	"idle":       {"file": "Idle.fbx",               "loop": true},
	"walk":       {"file": "Walking.fbx",            "loop": true},
	"run":        {"file": "Running.fbx",            "loop": true},
	"sprint":     {"file": "Sprint.fbx",             "loop": true},
	"jump_run":   {"file": "running_jump.fbx",       "start": 0.0,  "end": 0.62, "flatten_y": true},
	"jump_stand": {"file": "jump.fbx",               "start": 0.5,  "end": 1.3,  "flatten_y": true},
	"fall":       {"file": "falling_idle.fbx",       "loop": true},
	"land":       {"file": "falling_to_landing.fbx", "start": 0.3},
	"land_hard":  {"file": "hard_landing.fbx",       "start": 0.65},
	"roll":       {"file": "falling_to_roll.fbx",    "start": 0.5},
	# --- паркур
	"hang":       {"file": "hanging_idle.fbx",           "loop": true},
	"shimmy_l":   {"file": "braced_hang_shimmy.fbx",     "loop": true},
	"shimmy_r":   {"file": "braced_hang_shimmy_right.fbx", "loop": true},
	"climb_up":   {"file": "freehang_climb.fbx",         "root_motion": true},
	"wall_climb": {"file": "climbing_up_wall.fbx",       "loop": true},
	"vault":      {"file": "vault.fbx",                  "end": 1.9, "root_motion": true},
}

## Записанное перемещение корня для анимаций с root_motion: имя -> PackedVector3Array
## смещений таза от начала (в осях модели), с шагом ROOT_DT.
const ROOT_DT := 1.0 / 30.0
static var root_motion := {}


static func build_library() -> AnimationLibrary:
	var lib := AnimationLibrary.new()
	for anim_name: String in ENTRIES:
		var e: Dictionary = ENTRIES[anim_name]
		var src := _load_source(e["file"])
		if src == null:
			push_error("AnimCatalog: не удалось загрузить %s" % e["file"])
			continue
		var a := _trim(src, e.get("start", 0.0), e.get("end", -1.0))
		if e.get("root_motion", false):
			root_motion[anim_name] = _record_root(a)
		_strip_root_motion(a, e.get("flatten_y", false) or e.get("root_motion", false), e.get("root_motion", false))
		a.loop_mode = Animation.LOOP_LINEAR if e.get("loop", false) else Animation.LOOP_NONE
		lib.add_animation(anim_name, a)
	return lib


static func _load_source(file: String) -> Animation:
	var packed: PackedScene = load(DIR + file)
	if packed == null:
		return null
	var scene := packed.instantiate()
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	var anim: Animation = null
	if players.size() > 0:
		var ap: AnimationPlayer = players[0]
		if ap.has_animation("mixamo_com"):
			anim = ap.get_animation("mixamo_com").duplicate(true)
	scene.free()
	return anim


## Вырезает фрагмент [start, end] и сдвигает его к нулю.
static func _trim(src: Animation, start: float, end: float) -> Animation:
	if end < 0.0:
		end = src.length
	if start <= 0.0 and end >= src.length:
		return src
	var a := Animation.new()
	a.length = end - start
	for t in src.get_track_count():
		var type := src.track_get_type(t)
		if type != Animation.TYPE_POSITION_3D and type != Animation.TYPE_ROTATION_3D and type != Animation.TYPE_SCALE_3D:
			continue
		var nt := a.add_track(type)
		a.track_set_path(nt, src.track_get_path(t))
		a.track_set_interpolation_type(nt, src.track_get_interpolation_type(t))
		_insert(a, nt, type, 0.0, _sample(src, t, type, start))
		for k in src.track_get_key_count(t):
			var kt := src.track_get_key_time(t, k)
			if kt > start and kt < end:
				_insert(a, nt, type, kt - start, src.track_get_key_value(t, k))
		_insert(a, nt, type, end - start, _sample(src, t, type, end))
	return a


static func _sample(a: Animation, t: int, type: int, time: float) -> Variant:
	match type:
		Animation.TYPE_POSITION_3D: return a.position_track_interpolate(t, time)
		Animation.TYPE_ROTATION_3D: return a.rotation_track_interpolate(t, time)
		_: return a.scale_track_interpolate(t, time)


static func _insert(a: Animation, t: int, type: int, time: float, v: Variant) -> void:
	match type:
		Animation.TYPE_POSITION_3D: a.position_track_insert_key(t, time, v)
		Animation.TYPE_ROTATION_3D: a.rotation_track_insert_key(t, time, v)
		_: a.scale_track_insert_key(t, time, v)


static func _record_root(a: Animation) -> PackedVector3Array:
	var out := PackedVector3Array()
	var t := a.find_track(NodePath(HIPS), Animation.TYPE_POSITION_3D)
	if t < 0:
		return out
	var p0: Vector3 = a.position_track_interpolate(t, 0.0)
	var time := 0.0
	while time <= a.length + 0.0001:
		out.append(a.position_track_interpolate(t, time) - p0)
		time += ROOT_DT
	return out


## Смещение корня анимации name в момент time (в осях модели).
static func root_offset(anim_name: String, time: float) -> Vector3:
	var arr: PackedVector3Array = root_motion.get(anim_name, PackedVector3Array())
	if arr.is_empty():
		return Vector3.ZERO
	var f := clampf(time / ROOT_DT, 0.0, arr.size() - 1.0)
	var i := mini(int(f), arr.size() - 2)
	if i < 0:
		return arr[0]
	return arr[i].lerp(arr[i + 1], f - i)


static func anim_length(anim_name: String) -> float:
	var arr: PackedVector3Array = root_motion.get(anim_name, PackedVector3Array())
	return maxf(0.0, (arr.size() - 1) * ROOT_DT)


static func _strip_root_motion(a: Animation, flatten_y: bool, keep_start_y: bool = false) -> void:
	var t := a.find_track(NodePath(HIPS), Animation.TYPE_POSITION_3D)
	if t < 0:
		return
	var first: Vector3 = a.track_get_key_value(t, 0)
	for k in a.track_get_key_count(t):
		var v: Vector3 = a.track_get_key_value(t, k)
		v.x = first.x
		v.z = first.z
		if keep_start_y:
			v.y = first.y
		elif flatten_y:
			v.y = AIR_HIPS_Y
		a.track_set_key_value(t, k, v)
