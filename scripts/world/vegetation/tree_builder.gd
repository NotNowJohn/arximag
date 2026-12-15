class_name TreeBuilder
extends RefCounted
## Процедурные игровые деревья: ствол и ветви с корой + карточки листвы/хвои.
## Меш: поверхность 0 — кора, поверхность 1 — листва.
## COLOR.a вершин — сила качания на ветру (0 у корней, 1 на концах веток).

enum Kind { BROADLEAF, CONIFER }

var _rnd := RandomNumberGenerator.new()


func build(kind: Kind, seed_value: int, simplified: bool = false) -> ArrayMesh:
	_rnd.seed = seed_value
	var bark := SurfaceTool.new()
	var leaves := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	if kind == Kind.BROADLEAF:
		_broadleaf(bark, leaves, simplified)
	else:
		_conifer(bark, leaves, simplified)
	bark.generate_tangents()
	var mesh := bark.commit()
	leaves.commit(mesh)
	return mesh


# ------------------------------------------------------------------ виды

func _broadleaf(bark: SurfaceTool, leaves: SurfaceTool, simple: bool) -> void:
	var height := _rnd.randf_range(7.0, 10.5)
	var r0 := _rnd.randf_range(0.22, 0.32)
	var lean := Vector3(_rnd.randf_range(-0.4, 0.4), 0, _rnd.randf_range(-0.4, 0.4))
	var trunk := [Vector3.ZERO, Vector3(0, height * 0.35, 0) + lean * 0.3, Vector3(0, height * 0.7, 0) + lean * 0.8, Vector3(0, height, 0) + lean]
	_tube(bark, trunk, r0, r0 * 0.35, 5 if simple else 9, 0.0, 0.6)
	var crown := Vector3(0, height * 0.72, 0) + lean * 0.8
	var crown_r := Vector3(_rnd.randf_range(2.6, 3.6), _rnd.randf_range(2.4, 3.2), _rnd.randf_range(2.6, 3.6))
	var branch_n := 3 if simple else 6
	var tips: Array[Vector3] = []
	for b in branch_n:
		var t := _rnd.randf_range(0.42, 0.8)
		var start := _on_path(trunk, t)
		var a := TAU * b / branch_n + _rnd.randf_range(-0.4, 0.4)
		var dir := Vector3(cos(a), _rnd.randf_range(0.5, 0.9), sin(a)).normalized()
		var length := _rnd.randf_range(2.2, 3.4)
		var mid := start + dir * length * 0.5 + Vector3(0, 0.2, 0)
		var end := start + dir * length + Vector3(0, _rnd.randf_range(-0.2, 0.4), 0)
		if not simple:
			_tube(bark, [start, mid, end], r0 * 0.35, r0 * 0.08, 5, 0.3, 1.0)
		tips.append(end)
	tips.append(trunk[3])
	# Карточки листвы: облако вокруг концов веток и центра кроны.
	var cards := 34 if simple else 95
	for c in cards:
		var anchor: Vector3 = tips[_rnd.randi() % tips.size()] if _rnd.randf() < 0.6 else crown
		var off := Vector3(_rnd.randf_range(-1, 1), _rnd.randf_range(-0.6, 1), _rnd.randf_range(-1, 1)).normalized()
		var p := anchor + off * _rnd.randf_range(0.2, 1.4)
		p = crown + ((p - crown) / crown_r).limit_length(1.0) * crown_r
		var size := _rnd.randf_range(2.0, 2.9) * (1.3 if simple else 1.0)
		_card(leaves, p, size, crown, crown_r)


func _conifer(bark: SurfaceTool, leaves: SurfaceTool, simple: bool) -> void:
	var height := _rnd.randf_range(9.0, 15.0)
	var r0 := _rnd.randf_range(0.2, 0.3)
	var trunk := [Vector3.ZERO, Vector3(0, height * 0.5, 0), Vector3(0, height, 0)]
	_tube(bark, trunk, r0, 0.03, 5 if simple else 8, 0.0, 0.5)
	var base := height * _rnd.randf_range(0.18, 0.28)
	var whorls := int((height - base) / (0.7 if simple else 0.36))
	for w in whorls:
		var t := float(w) / maxi(1, whorls - 1)
		var y := lerpf(base, height - 0.3, t)
		var reach := lerpf(3.2, 0.5, pow(t, 0.85)) * _rnd.randf_range(0.85, 1.1)
		var per := 6 if simple else 10
		var rot := _rnd.randf() * TAU
		for k in per:
			var a := rot + TAU * k / per + _rnd.randf_range(-0.2, 0.2)
			_frond(leaves, Vector3(0, y, 0), a, reach, height)


# ------------------------------------------------------------------ геометрия

func _on_path(path: Array, t: float) -> Vector3:
	var f := t * (path.size() - 1)
	var i := mini(int(f), path.size() - 2)
	return (path[i] as Vector3).lerp(path[i + 1], f - i)


## Трубка вдоль ломаной: кора с UV (u — вокруг, v — вдоль).
func _tube(st: SurfaceTool, path: Array, r_start: float, r_end: float, sides: int, sway0: float, sway1: float) -> void:
	var rings := path.size()
	var length := 0.0
	var prev_ring := PackedVector3Array()
	var prev_v := 0.0
	for i in rings:
		var p: Vector3 = path[i]
		if i > 0:
			length += p.distance_to(path[i - 1])
		var dir: Vector3 = ((path[mini(i + 1, rings - 1)] as Vector3) - (path[maxi(i - 1, 0)] as Vector3)).normalized()
		var side := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(dir).normalized()
		var t := float(i) / (rings - 1)
		var r := lerpf(r_start, r_end, t)
		var ring := PackedVector3Array()
		for s in sides + 1:
			var a := TAU * s / sides
			ring.append(p + (side * cos(a) + up * sin(a)) * r)
		var v := length * 0.5
		if i > 0:
			for s in sides:
				var c0 := (prev_ring[s] + prev_ring[(s + sides / 2) % sides]) * 0.5
				var sway_a := lerpf(sway0, sway1, float(i - 1) / (rings - 1))
				var sway_b := lerpf(sway0, sway1, t)
				_bark_quad(st, prev_ring[s], prev_ring[s + 1], ring[s + 1], ring[s],
					float(s) / sides, float(s + 1) / sides, prev_v, v, path[i - 1], p, sway_a, sway_b)
		prev_ring = ring
		prev_v = v


func _bark_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		u0: float, u1: float, v0: float, v1: float, axis0: Vector3, axis1: Vector3, sw0: float, sw1: float) -> void:
	var verts := [a, b, c, a, c, d]
	var uvs := [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1)]
	var axes := [axis0, axis0, axis1, axis0, axis1, axis1]
	var sw := [sw0, sw0, sw1, sw0, sw1, sw1]
	for k in 6:
		st.set_normal(((verts[k] as Vector3) - (axes[k] as Vector3)).normalized())
		st.set_uv(uvs[k])
		st.set_color(Color(1, 1, 1, sw[k]))
		st.add_vertex(verts[k])


## Карточка листвы: случайно повёрнутый квадрат, нормаль — от центра кроны (мягкий объём).
func _card(st: SurfaceTool, center: Vector3, size: float, crown: Vector3, crown_r: Vector3) -> void:
	var basis := Basis.from_euler(Vector3(_rnd.randf_range(-1.2, 1.2), _rnd.randf() * TAU, _rnd.randf_range(-1.2, 1.2)))
	var hx := basis.x * size * 0.5
	var hy := basis.y * size * 0.5
	var corners := [center - hx - hy, center + hx - hy, center + hx + hy, center - hx + hy]
	var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var depth := clampf(((center - crown) / crown_r).length(), 0.0, 1.0)
	for k in [0, 1, 2, 0, 2, 3]:
		var p: Vector3 = corners[k]
		st.set_normal(((p - crown) / crown_r + Vector3(0, 0.25, 0)).normalized())
		st.set_uv(uvs[k])
		# r — затенение внутри кроны, a — сила ветра
		st.set_color(Color(lerpf(0.55, 1.0, depth), 1, 1, 0.6 + 0.4 * depth))
		st.add_vertex(p)


## Еловая лапа: карточка от ствола наружу с провисанием.
func _frond(st: SurfaceTool, root: Vector3, angle: float, reach: float, height: float) -> void:
	var out := Vector3(cos(angle), 0, sin(angle))
	var side := out.cross(Vector3.UP).normalized()
	var droop := _rnd.randf_range(0.25, 0.55)
	var width := reach * 1.05
	var tip := root + out * reach + Vector3(0, -reach * droop, 0)
	var mid := root + out * reach * 0.5 + Vector3(0, -reach * droop * 0.2, 0)
	# Две секции (у ствола и к кончику), UV: v=0 у ствола (верх текстуры), v=1 на кончике
	var rows := [[root, 0.0, 0.25], [mid, 0.5, 0.75], [tip, 1.0, 1.0]]
	for r in 2:
		var p0: Vector3 = rows[r][0]
		var p1: Vector3 = rows[r + 1][0]
		var w0: float = width * (0.35 if r == 0 else 0.5)
		var w1: float = width * (0.5 if r == 0 else 0.2)
		var v0: float = rows[r][1]
		var v1: float = rows[r + 1][1]
		var quad := [p0 - side * w0, p0 + side * w0, p1 + side * w1, p1 - side * w1]
		var uvs := [Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1)]
		var sway := [rows[r][2], rows[r][2], rows[r + 1][2], rows[r + 1][2]]
		for k in [0, 1, 2, 0, 2, 3]:
			var p: Vector3 = quad[k]
			st.set_normal((Vector3(p.x, 0, p.z).normalized() + Vector3(0, 0.8, 0)).normalized())
			st.set_uv(uvs[k])
			st.set_color(Color(lerpf(0.6, 1.0, p.y / height), 1, 1, sway[k]))
			st.add_vertex(p)
