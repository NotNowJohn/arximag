extends SceneTree
## Автотест героя без окна: нажимает клавиши и проверяет движение и состояния.
## Запуск: godot --headless --path . -s res://tests/test_hero.gd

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


func hspeed() -> float:
	return Vector2(hero.velocity.x, hero.velocity.z).length()


func _run() -> void:
	var scene: Node = (load("res://scenes/tests/playground.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	hero = scene.get_node("Hero")
	await frames(30)
	print("Тест героя")
	check(hero.is_on_floor() and hero.state == Hero.State.GROUND, "стоит на земле")
	check(hero.anim_tree.active, "анимационный граф активен")
	var lib := hero.anim_tree.get_animation_library("")
	check(lib.get_animation_list().size() == AnimCatalog.ENTRIES.size(), "все анимации загружены (%d)" % lib.get_animation_list().size())

	# Бегаем в сторону открытого поля (+Z): на -Z стоят стены полигона, за которые герой теперь цепляется.
	hero.cam_rig.rotation.y = PI
	var start := hero.global_position
	Input.action_press("move_forward")
	await frames(90)
	check(absf(hspeed() - hero.run_speed) < 0.2, "бег ~%.1f м/с (сейчас %.2f)" % [hero.run_speed, hspeed()])
	check(hero.global_position.distance_to(start) > 3.0, "герой сдвинулся")
	var bp: float = hero.anim_tree.get("parameters/loco/bs/blend_position")
	check(absf(bp - hero.run_speed) < 0.3, "анимация бега в смеси (%.2f)" % bp)

	Input.action_press("sprint")
	await frames(90)
	check(absf(hspeed() - hero.sprint_speed) < 0.3, "спринт ~%.1f м/с (сейчас %.2f)" % [hero.sprint_speed, hspeed()])
	Input.action_release("sprint")

	Input.action_press("jump")
	await frames(2)
	Input.action_release("jump")
	await frames(3)
	check(hero.state == Hero.State.AIR, "прыжок: в воздухе")
	var max_y := hero.global_position.y
	for i in 120:
		await physics_frame
		max_y = maxf(max_y, hero.global_position.y)
		if hero.state != Hero.State.AIR:
			break
	check(max_y > 0.6 and max_y < 1.6, "высота прыжка %.2f м" % max_y)
	check(hero.state != Hero.State.AIR, "приземлился после прыжка")
	Input.action_release("move_forward")
	await frames(90)
	check(hspeed() < 0.1, "остановился")

	# Падение с высоты 8 м стоя — жёсткое приземление
	hero.global_position = Vector3(0, 8, 14)
	hero.velocity = Vector3.ZERO
	hero._set_state(Hero.State.AIR)
	await frames(120)
	check(hero.state == Hero.State.LANDING or hero.state == Hero.State.GROUND, "после падения на земле")
	check(hero.last_fall_speed >= hero.hard_landing_speed, "скорость падения %.1f м/с → жёсткое приземление" % hero.last_fall_speed)

	# Падение с разбега — кувырок
	await frames(90)
	hero.global_position = Vector3(0, 5, 14)
	hero.velocity = Vector3(0, 0, 5)
	hero._set_state(Hero.State.AIR)
	Input.action_press("move_forward")
	var rolled := false
	for i in 150:
		await physics_frame
		if hero.state == Hero.State.ROLL:
			rolled = true
	Input.action_release("move_forward")
	check(rolled, "падение на бегу → кувырок")

	print("Итог: %s" % ("ВСЁ ХОРОШО" if failures == 0 else "%d ошибок" % failures))
	quit(failures)
