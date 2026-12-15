extends SceneTree
## Автотест мира: плавание, коллизии растительности, бег по склону без «дрожи».
## Запуск: godot --headless --path . -s res://tests/test_world.gd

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


func _run() -> void:
	var world: Node = (load("res://scenes/world/world.tscn") as PackedScene).instantiate()
	root.add_child(world)
	var hero: Hero = world.get_node("Hero")
	var terrain: WorldTerrain = world.get_node("Terrain")
	var veg: Node = world.get_node("Vegetation")
	await frames(20)
	print("Тест мира")

	# Коллизии растительности
	var shapes: Array[Node] = veg.find_children("*", "CollisionShape3D", true, false)
	check(shapes.size() > 1000, "коллизий у деревьев и камней: %d" % shapes.size())

	# Бег на ствол дерева
	var target: CollisionShape3D = null
	for cs: CollisionShape3D in shapes:
		if cs.shape is CylinderShape3D:
			var p := cs.global_position
			if terrain.normal_at(p.x, p.z).y > 0.95:
				target = cs
				break
	if target:
		var tp := target.global_position
		var start := Vector3(tp.x - 4.0, terrain.height_at(tp.x - 4.0, tp.z) + 0.3, tp.z)
		hero.global_position = start
		hero.velocity = Vector3.ZERO
		hero.cam_rig.rotation.y = -PI / 2.0  # смотрим на +X
		await frames(10)
		Input.action_press("move_forward")
		var hits := 0
		var min_d := INF
		for i in 120:
			await physics_frame
			min_d = minf(min_d, Vector2(hero.global_position.x - tp.x, hero.global_position.z - tp.z).length())
			for c in hero.get_slide_collision_count():
				if hero.get_slide_collision(c).get_collider() is StaticBody3D and hero.get_slide_collision(c).get_collider().get_parent() == veg:
					hits += 1
		Input.action_release("move_forward")
		var r := (target.shape as CylinderShape3D).radius
		check(hits > 0, "герой упёрся в ствол (касаний: %d)" % hits)
		check(min_d >= r + 0.25, "не прошёл сквозь ствол (мин. расстояние до оси %.2f м, радиус ствола %.2f)" % [min_d, r])
	else:
		check(false, "нашлось дерево на ровном месте")

	# Плавание: бросаем героя в центр озера
	hero.global_position = Vector3(140, 3, 110)
	hero.velocity = Vector3.ZERO
	await frames(240)
	check(hero.state == Hero.State.SWIM, "в озере — плавание (состояние %s)" % Hero.State.keys()[hero.state])
	var depth := hero.water_level - hero.global_position.y
	check(absf(depth - hero.swim_depth) < 0.3, "держится у поверхности (ступни на %.2f м под водой)" % depth)
	check(terrain.height_at(140, 110) < hero.global_position.y - 2.0, "не лежит на дне")

	# Склон: бег вниз без перехода в падение
	var best := Vector3.ZERO
	var best_slope := 0.0
	for i in 400:
		var x := -300.0 + (i % 20) * 30.0
		var z := -300.0 + (i / 20) * 30.0
		var n := terrain.normal_at(x, z)
		var slope := 1.0 - n.y
		if slope > best_slope and slope < 0.25 and terrain.height_at(x, z) > 5.0:
			best_slope = slope
			best = Vector3(x, terrain.height_at(x, z) + 0.2, z)
	var n2 := terrain.normal_at(best.x, best.z)
	hero.global_position = best
	hero.velocity = Vector3.ZERO
	hero.cam_rig.rotation.y = atan2(-n2.x, -n2.z) + PI  # вперёд = вниз по склону
	await frames(20)
	var air_frames := 0
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for i in 120:
		await physics_frame
		if hero.state == Hero.State.AIR:
			air_frames += 1
	Input.action_release("sprint")
	Input.action_release("move_forward")
	check(air_frames == 0, "спринт вниз по склону %.0f° без «отрывов» (кадров в воздухе: %d)" % [rad_to_deg(acos(n2.y)), air_frames])

	# Квартал: залезть на дом
	var town: Node = world.get_node("Town")
	check(town.house_count > 40, "в квартале домов: %d" % town.house_count)
	var climbed_any := false
	for idx in range(1, 6):
		var r: Rect2 = town.footprints[idx]
		var c := r.get_center()
		var sx := r.position.x - 3.0
		hero.global_position = Vector3(sx, terrain.height_at(sx, c.y) + 0.3, c.y)
		hero.velocity = Vector3.ZERO
		hero._set_state(Hero.State.GROUND)
		hero.cam_rig.rotation.y = -PI / 2.0  # вперёд = +X, на дом
		await frames(10)
		var y0 := hero.global_position.y
		Input.action_press("move_forward")
		Input.action_press("sprint")
		var started := false
		for i in 120:
			await physics_frame
			if hero.state in [Hero.State.WALL_CLIMB, Hero.State.HANG]:
				started = true
				break
		Input.action_release("sprint")
		if not started:
			Input.action_release("move_forward")
			continue
		# лезем вверх: на висе — отпустить и снова нажать W
		for i in 900:
			await physics_frame
			if hero.state == Hero.State.HANG and i % 40 == 0:
				Input.action_release("move_forward")
				await physics_frame
				Input.action_press("move_forward")
			if hero.state == Hero.State.GROUND and hero.global_position.y > y0 + 2.5:
				climbed_any = true
				break
		Input.action_release("move_forward")
		print("    дом %d: подъём с %.1f до %.1f м, состояние %s" % [idx, y0, hero.global_position.y, Hero.State.keys()[hero.state]])
		if climbed_any:
			break
	check(climbed_any, "залез на крышу дома")

	print("Итог: %s" % ("ВСЁ ХОРОШО" if failures == 0 else "%d ошибок" % failures))
	quit(failures)
