extends SceneTree
## Автотест паркура на полигоне: перепрыгивание, зацеп и подъём, движение вдоль уступа,
## отпускание, лазание на башню. Запуск: godot --headless --path . -s res://tests/test_parkour.gd

var hero: Hero
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	print(("  OK   " if cond else "  FAIL ") + msg)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func place(p: Vector3) -> void:
	hero.global_position = p
	hero.velocity = Vector3.ZERO
	hero.cam_rig.rotation.y = 0.0  # вперёд = -Z
	hero._set_state(Hero.State.GROUND)
	await frames(15)


func release_all() -> void:
	for a in ["move_forward", "move_back", "move_left", "move_right", "sprint", "crouch", "jump"]:
		Input.action_release(a)


## Держит действия, пока не наступит состояние st (или таймаут). Возвращает, наступило ли.
func hold_until(actions: Array, st: Hero.State, max_frames := 240) -> bool:
	for a in actions: Input.action_press(a)
	var ok := false
	for i in max_frames:
		await physics_frame
		if hero.state == st:
			ok = true
			break
	return ok


func tap(action: String) -> void:
	Input.action_press(action)
	await frames(2)
	Input.action_release(action)


func _run() -> void:
	var scene: Node = (load("res://scenes/tests/playground.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	hero = scene.get_node("Hero")
	await frames(20)
	print("Тест паркура")

	# 1. Перепрыгивание низкой стены (1.2 м, z = -6)
	await place(Vector3(-6, 0.1, -1))
	var vaulted := await hold_until(["move_forward", "sprint"], Hero.State.VAULT, 150)
	check(vaulted, "низкая стена: перепрыгивание")
	await frames(90)
	release_all()
	check(hero.global_position.z < -6.6, "после прыжка — за стеной (z=%.2f)" % hero.global_position.z)

	# 2. Зацеп за стену 2.5 м (z = -10), движение вдоль, подъём
	await place(Vector3(0, 0.1, -5))
	var hung := await hold_until(["move_forward", "sprint"], Hero.State.HANG, 150)
	release_all()
	check(hung, "стена 2.5 м: зацеп за край")
	await frames(10)
	var x0 := hero.global_position.x
	Input.action_press("move_right")
	await frames(60)
	Input.action_release("move_right")
	check(hero.global_position.x > x0 + 0.5, "движение вдоль уступа (сдвиг %.2f м)" % (hero.global_position.x - x0))
	check(hero.state == Hero.State.HANG, "всё ещё в висе")
	var up := await hold_until(["move_forward"], Hero.State.CLIMB_UP, 30)
	release_all()
	check(up, "подъём наверх начался")
	await frames(150)
	check(hero.state == Hero.State.GROUND and absf(hero.global_position.y - 2.5) < 0.25,
		"стоит на стене (y=%.2f, состояние %s)" % [hero.global_position.y, Hero.State.keys()[hero.state]])

	# 3. Отпустить уступ
	await place(Vector3(0, 0.1, -5))
	var hung2 := await hold_until(["move_forward", "sprint"], Hero.State.HANG, 150)
	release_all()
	await frames(5)
	await tap("crouch")
	await frames(3)
	check(hung2 and hero.state != Hero.State.HANG, "C — отпустил уступ (состояние %s)" % Hero.State.keys()[hero.state])
	await frames(60)

	# 3б. Зацеп с зажатой W: герой должен висеть, а не сразу подниматься
	await place(Vector3(0, 0.1, -5))
	var hung3 := await hold_until(["move_forward", "sprint"], Hero.State.HANG, 150)
	Input.action_release("sprint")
	await frames(40)  # W всё ещё зажата
	check(hung3 and hero.state == Hero.State.HANG, "с зажатой W после зацепа — висит (состояние %s)" % Hero.State.keys()[hero.state])
	Input.action_release("move_forward")
	await frames(5)
	var up2 := await hold_until(["move_forward"], Hero.State.CLIMB_UP, 30)
	release_all()
	check(up2, "отпустил и снова нажал W — поднимается")
	await frames(150)
	# S — отпустить уступ
	await place(Vector3(0, 0.1, -5))
	await hold_until(["move_forward", "sprint"], Hero.State.HANG, 150)
	release_all()
	await frames(5)
	await tap("move_back")
	await frames(3)
	check(hero.state != Hero.State.HANG, "S — отпустил уступ")
	await frames(60)

	# 4. Башня 12 м (южная грань z = -17.5): по стене вверх до края и наверх
	await place(Vector3(-14, 0.1, -13))
	var on_wall := await hold_until(["move_forward", "sprint"], Hero.State.WALL_CLIMB, 150)
	Input.action_release("sprint")
	check(on_wall, "башня: лазание по стене")
	var topped := await hold_until(["move_forward"], Hero.State.CLIMB_UP, 900)
	check(topped, "долез до края башни (y=%.2f)" % hero.global_position.y)
	await frames(150)
	release_all()
	check(hero.state == Hero.State.GROUND and absf(hero.global_position.y - 12.0) < 0.3,
		"стоит на башне (y=%.2f)" % hero.global_position.y)

	print("Итог: %s" % ("ВСЁ ХОРОШО" if failures == 0 else "%d ошибок" % failures))
	quit(failures)
