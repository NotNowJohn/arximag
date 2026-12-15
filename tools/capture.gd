extends SceneTree
## Делает снимок сцены без участия человека (для проверки графики в CI/облаке).
## Пример:
##   godot --path . -s res://tools/capture.gd -- --scene res://scenes/tests/playground.tscn \
##         --out shots/main.png --frames 90 --time 0.4 --cam "x,y,z,yaw,pitch"

var _args := {}


func _initialize() -> void:
	var raw := OS.get_cmdline_user_args()
	var i := 0
	while i < raw.size():
		var key: String = raw[i].trim_prefix("--")
		var val: String = raw[i + 1] if i + 1 < raw.size() else ""
		_args[key] = val
		i += 2
	_run.call_deferred()


func _run() -> void:
	var scene_path: String = _args.get("scene", "res://scenes/world/world.tscn")
	var out: String = _args.get("out", "shots/capture.png")
	var frames := int(_args.get("frames", "90"))
	var packed: PackedScene = load(scene_path)
	var scene := packed.instantiate()
	root.add_child(scene)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if _args.has("noglow"):
		for we: WorldEnvironment in scene.find_children("*", "WorldEnvironment", true, false):
			we.environment.glow_enabled = false
	if _args.has("hide"):
		for path in String(_args["hide"]).split(","):
			var n := scene.get_node_or_null(path)
			if n:
				n.visible = false
				n.process_mode = Node.PROCESS_MODE_DISABLED

	var dn := scene.get_node_or_null("DayNight")
	if dn and _args.has("time"):
		dn.time_of_day = float(_args["time"])
		dn.paused = true

	if _args.has("cam"):
		var c: PackedFloat64Array = PackedFloat64Array(Array(_args["cam"].split(",")).map(func(s): return float(s)))
		var cam := Camera3D.new()
		scene.add_child(cam)
		cam.global_position = Vector3(c[0], c[1], c[2])
		cam.rotation = Vector3(deg_to_rad(c[4]), deg_to_rad(c[3]), 0)
		cam.fov = 70
		cam.make_current()

	for f in frames:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join(out.get_base_dir()))
	var err := img.save_png(ProjectSettings.globalize_path("res://").path_join(out))
	print("capture: ", out, " err=", err, " size=", img.get_size())
	quit(0 if err == OK else 1)
