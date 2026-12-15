extends SceneTree
## Генерирует карту высот мира и сохраняет в assets/world/heightmap.res (float, метры).
## Мир 1024×1024 м, центр в (0,0). Запуск: godot --headless --path . -s res://tools/gen_terrain.gd
##
## Устройство мира: долина в центре (место под город), озеро к юго-востоку,
## холмы вокруг и кольцо гор по краю карты (естественная граница).

const SIZE := 1025          # вершин по стороне (1 м между вершинами)
const HALF := 512.0
const OUT := "res://assets/world/heightmap.res"

const LAKE := Vector2(140, 110)
const LAKE_R := 85.0
const LAKE_DEPTH := 9.0
const TOWN := Vector2(-40, -30)
const TOWN_R := 110.0
const TOWN_H := 14.0


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var hills := FastNoiseLite.new()
	hills.seed = 7
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.frequency = 0.0028
	hills.fractal_octaves = 6
	hills.domain_warp_enabled = true
	hills.domain_warp_amplitude = 40.0
	hills.domain_warp_frequency = 0.004

	var ridges := FastNoiseLite.new()
	ridges.seed = 21
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.frequency = 0.0032
	ridges.fractal_octaves = 5
	ridges.fractal_gain = 0.45

	var detail := FastNoiseLite.new()
	detail.seed = 99
	detail.frequency = 0.03
	detail.fractal_octaves = 3

	var img := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RF)
	var lo := INF
	var hi := -INF
	for j in SIZE:
		var z := j - HALF
		for i in SIZE:
			var x := i - HALF
			var p := Vector2(x, z)
			var d := p.length()
			# Холмы: 0..~45 м
			var h := (hills.get_noise_2d(x, z) * 0.5 + 0.5) * 45.0
			# Горное кольцо по краю: гребни до ~170 м
			var edge := smoothstep(280.0, 480.0, d)
			var r := ridges.get_noise_2d(x, z) * 0.5 + 0.5
			h += smoothstep(0.15, 1.0, r) * 150.0 * edge + edge * 35.0
			h += detail.get_noise_2d(x, z) * (0.6 + 2.5 * edge)
			# Долина под город: мягкое плато
			var tw := 1.0 - smoothstep(TOWN_R * 0.6, TOWN_R, p.distance_to(TOWN))
			h = lerpf(h, TOWN_H + detail.get_noise_2d(x * 0.3, z * 0.3) * 1.5, tw * 0.85)
			# Озеро: чаша ниже уровня воды
			var ld := p.distance_to(LAKE) / LAKE_R
			if ld < 1.6:
				var bowl := 1.0 - smoothstep(0.0, 1.6, ld)
				h = lerpf(h, minf(h, 2.0) - LAKE_DEPTH * (1.0 - ld * ld * 0.4), bowl)
			img.set_pixel(i, j, Color(h, 0, 0))
			lo = minf(lo, h)
			hi = maxf(hi, h)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/world"))
	var err := ResourceSaver.save(img, OUT, ResourceSaver.FLAG_COMPRESS)
	print("heightmap: %s err=%d min=%.1f max=%.1f time=%d ms" % [OUT, err, lo, hi, Time.get_ticks_msec() - t0])
	quit(err)
