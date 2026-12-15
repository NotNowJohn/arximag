extends SceneTree
## Замер времени кадра GPU в мире. Аргументы: --frames N, --sky static (убрать TIME из неба: замер влияния пересчёта неба)
var _args := {}
func _initialize():
	var raw := OS.get_cmdline_user_args()
	var i := 0
	while i < raw.size():
		_args[raw[i].trim_prefix("--")] = raw[i + 1] if i + 1 < raw.size() else ""
		i += 2
	_go.call_deferred()
func _go():
	var s: Node = (load("res://scenes/world/world.tscn") as PackedScene).instantiate()
	root.add_child(s)
	var env: Environment = s.get_node("WorldEnvironment").environment
	if _args.get("sky", "") == "plain":
		var m := ProceduralSkyMaterial.new()
		env.sky.sky_material = m
	for path in String(_args.get("hide", "")).split(",", false):
		var n := s.get_node_or_null(path)
		if n:
			n.visible = false
	if _args.has("nossao"): env.ssao_enabled = false
	if _args.has("novfog"): env.volumetric_fog_enabled = false
	if _args.has("notaa"): root.get_viewport().use_taa = false
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for f in 30: await process_frame
	var n := int(_args.get("frames", "20"))
	var gpu := 0.0
	var t0 := Time.get_ticks_usec()
	for f in n:
		await process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	print("bench %s: GPU %.1f мс/кадр, wall %.1f мс/кадр" % [" ".join(OS.get_cmdline_user_args()), gpu / n, (Time.get_ticks_usec() - t0) / 1000.0 / n])
	quit()
