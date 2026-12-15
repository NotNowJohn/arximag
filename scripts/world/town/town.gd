class_name Town
extends Node3D
## Квартал восточной архитектуры на плато: улицы, дома из модулей, пагода на площади.
## Всё твёрдое — на слое 2 (по нему можно лазать). Детерминированно (seed).

const MATS := {
	"roof": "res://materials/town/roof.tres",
	"plaster": "res://materials/town/plaster.tres",
	"wood": "res://materials/town/wood.tres",
	"planks": "res://materials/town/planks.tres",
	"stone": "res://materials/town/stone.tres",
	"street": "res://materials/town/street.tres",
	"paper": "res://materials/town/paper.tres",
}
const FLOOR_H := 3.0
const STREET_HALF := 3.5

@export var terrain: Node3D
@export var center := Vector2(-40, -30)
@export var radius := 80.0
@export var seed_value := 77

## Прямоугольники домов и улиц (в плоскости XZ) — чтобы трава не росла сквозь них.
var footprints: Array[Rect2] = []
var streets: Array[Rect2] = []
var house_count := 0
## Важные точки (для обзорных точек этапа 3.3).
var landmarks := {}

var _st := {}
var _body: StaticBody3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	if terrain == null:
		return
	_rng.seed = seed_value
	_body = StaticBody3D.new()
	_body.name = "TownBody"
	_body.collision_layer = 3  # 1 — обычная физика, 2 — можно лазать
	add_child(_body)
	for m in MATS:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[m] = st
	_layout()
	_commit()


func is_blocked(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	for r in footprints:
		if r.has_point(p):
			return true
	for r in streets:
		if r.has_point(p):
			return true
	return false


# ================================================================== планировка

func _layout() -> void:
	var c := center
	var ext := radius
	# Улицы: главная крестом + две параллельные в каждую сторону.
	var lines := [
		{"axis": "x", "at": c.y}, {"axis": "z", "at": c.x},
		{"axis": "x", "at": c.y - 34.0}, {"axis": "x", "at": c.y + 34.0},
		{"axis": "z", "at": c.x - 34.0}, {"axis": "z", "at": c.x + 34.0},
	]
	for l in lines:
		_street(l["axis"], l["at"], -ext, ext)
	# Площадь с пагодой
	_plaza(c, 15.0)
	footprints.append(Rect2(c - Vector2(15, 15), Vector2(30, 30)))
	_pagoda(Vector3(c.x, _ground_max(c, 5.0, 5.0) + 0.6, c.y))
	# Дома вдоль улиц, фасадом к улице
	for l in lines:
		for side in [-1, 1]:
			var t := -ext + 4.0
			while t < ext - 6.0:
				var w := _rng.randf_range(6.5, 10.0)
				var d := _rng.randf_range(5.5, 8.0)
				var gap := _rng.randf_range(1.6, 3.2)
				var along := t + w * 0.5
				var off: float = l["at"] + side * (STREET_HALF + 0.8 + d * 0.5)
				var pos2 := Vector2(c.x + along, off) if l["axis"] == "x" else Vector2(off, c.y + along)
				var yaw: float
				if l["axis"] == "x":
					yaw = 0.0 if side < 0 else PI    # фасад (+Z локально) смотрит на улицу
				else:
					yaw = PI * 0.5 if side < 0 else -PI * 0.5
				var size := Vector2(w, d) if l["axis"] == "x" else Vector2(d, w)
				if _can_place(pos2, size):
					var floors := 2 if _rng.randf() < 0.45 else 1
					_house(pos2, w, d, floors, yaw, floors == 2 and _rng.randf() < 0.7)
					footprints.append(Rect2(pos2 - size * 0.5 - Vector2(0.5, 0.5), size + Vector2(1, 1)))
					house_count += 1
				t += w + gap


func _can_place(p: Vector2, size: Vector2) -> bool:
	if p.distance_to(center) > radius - 4.0:
		return false
	var r := Rect2(p - size * 0.5, size).grow(0.8)
	for f in footprints:
		if f.intersects(r):
			return false
	for s in streets:
		if s.intersects(r.grow(-0.6)):
			return false
	# не строим на крутом склоне
	var lo := _ground_min(p, size.x * 0.5, size.y * 0.5)
	var hi := _ground_max(p, size.x * 0.5, size.y * 0.5)
	return hi - lo < 2.5


# ================================================================== постройки

func _house(p: Vector2, w: float, d: float, floors: int, yaw: float, balcony: bool) -> void:
	var b := Basis(Vector3.UP, yaw)
	var lo := _ground_min(p, w * 0.5 + 0.3, d * 0.5 + 0.3)
	var hi := _ground_max(p, w * 0.5 + 0.3, d * 0.5 + 0.3)
	var floor_y := hi + 0.45
	var o := Vector3(p.x, floor_y, p.y)
	var L := func(x: float, y: float, z: float) -> Vector3: return o + b * Vector3(x, y, z)
	var wall_h := FLOOR_H * floors
	# Фундамент
	var fh := floor_y - lo + 0.6
	_box("stone", L.call(0, -fh * 0.5, 0), Vector3(w + 0.3, fh, d + 0.3), b, true)
	# Стены (сплошной объём)
	_box("plaster", L.call(0, wall_h * 0.5, 0), Vector3(w, wall_h, d), b, true)
	# Деревянный каркас: угловые и промежуточные столбы, пояса по этажам
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_box("wood", L.call(sx * (w * 0.5 - 0.1), wall_h * 0.5, sz * (d * 0.5 - 0.1)), Vector3(0.28, wall_h, 0.28), b, false)
	var n_mid := int(w / 2.6)
	for i in range(1, n_mid):
		var x := -w * 0.5 + w * i / n_mid
		for sz in [-1, 1]:
			_box("wood", L.call(x, wall_h * 0.5, sz * (d * 0.5 + 0.03)), Vector3(0.18, wall_h, 0.08), b, false)
	for f in range(floors + 1):
		var y := clampf(f * FLOOR_H, 0.1, wall_h - 0.1)
		_box("wood", L.call(0, y, 0), Vector3(w + 0.08, 0.2, d + 0.08), b, false)
	# Дверь и окна на фасаде (+Z), окна на остальных сторонах
	_box("wood", L.call(0, 1.05, d * 0.5 + 0.04), Vector3(1.3, 2.1, 0.08), b, false)
	for f in floors:
		var wy := f * FLOOR_H + 1.6
		for x in [-w * 0.3, w * 0.3]:
			if f == 0 and absf(x) < 1.2:
				continue
			_window(L.call(x, wy, d * 0.5 + 0.04), b, Vector3(0, 0, 1))
			_window(L.call(x, wy, -d * 0.5 - 0.04), b, Vector3(0, 0, -1))
		_window(L.call(w * 0.5 + 0.04, wy, 0), b, Vector3(1, 0, 0))
		_window(L.call(-w * 0.5 - 0.04, wy, 0), b, Vector3(-1, 0, 0))
	# Балкон второго этажа
	if balcony:
		var by := FLOOR_H
		_box("planks", L.call(0, by, d * 0.5 + 0.6), Vector3(w - 0.6, 0.16, 1.2), b, true)
		_box("wood", L.call(0, by + 0.95, d * 0.5 + 1.15), Vector3(w - 0.6, 0.08, 0.08), b, true)
		var posts := int((w - 0.6) / 1.2)
		for i in posts + 1:
			var x := -(w - 0.6) * 0.5 + (w - 0.6) * i / posts
			_box("wood", L.call(x, by + 0.5, d * 0.5 + 1.15), Vector3(0.08, 0.9, 0.08), b, false)
		for sx in [-1, 1]:
			_box("wood", L.call(sx * (w * 0.5 - 0.45), by * 0.5, d * 0.5 + 1.1), Vector3(0.16, by, 0.16), b, false)
	# Крыша
	_roof(L.call(0, wall_h, 0), w, d, b, 0.65, 0.62, true)


func _window(c: Vector3, b: Basis, n_local: Vector3) -> void:
	var size := Vector3(1.0, 0.95, 0.06) if absf(n_local.z) > 0.5 else Vector3(0.06, 0.95, 1.0)
	_box("paper", c, size, b, false)
	# рама и решётка
	var vert := absf(n_local.z) > 0.5
	for k in [-1, 0, 1]:
		var off := Vector3(k * 0.5, 0, 0) if vert else Vector3(0, 0, k * 0.5)
		_box("wood", c + b * (off + n_local * 0.02), Vector3(0.06, 1.0, 0.04) if vert else Vector3(0.04, 1.0, 0.06), b, false)
	for k in [-1, 0, 1]:
		_box("wood", c + b * (Vector3(0, k * 0.47, 0) + n_local * 0.02), Vector3(1.06, 0.06, 0.04) if vert else Vector3(0.04, 0.06, 1.06), b, false)


## Вальмовая крыша с вогнутыми скатами и приподнятыми углами.
## base — центр верха стен, w×d — размер стен, ov — свес, pitch — уклон (высота/полупролёт).
func _roof(base: Vector3, w: float, d: float, b: Basis, ov: float, pitch: float, ridge := true) -> float:
	var hw := w * 0.5 + ov
	var hd := d * 0.5 + ov
	var rise := minf(w, d) * 0.5 * pitch
	var ridge_half := maxf(0.0, (w - d) * 0.5) if w >= d else 0.0
	var ridge_half_z := maxf(0.0, (d - w) * 0.5) if d > w else 0.0
	var top := base + b * Vector3(0, rise, 0)
	var rows := 5
	var cols := 8
	# Точка на скате: u ∈ [-1,1] вдоль карниза, t ∈ [0,1] от карниза к коньку
	var eave_pt := func(side: int, u: float) -> Vector3:
		match side:
			0: return Vector3(u * hw, 0, hd)
			1: return Vector3(-u * hw, 0, -hd)
			2: return Vector3(hw, 0, -u * hd)
			_: return Vector3(-hw, 0, u * hd)
	var ridge_pt := func(side: int, u: float) -> Vector3:
		match side:
			0: return Vector3(u * ridge_half, 0, ridge_half_z)
			1: return Vector3(-u * ridge_half, 0, -ridge_half_z)
			2: return Vector3(ridge_half, 0, -u * ridge_half_z)
			_: return Vector3(-ridge_half, 0, u * ridge_half_z)
	var h_total := rise + ov * pitch
	for side in 4:
		var grid := []
		for r in rows + 1:
			var t := float(r) / rows
			var row := []
			for cidx in cols + 1:
				var u := -1.0 + 2.0 * cidx / cols
				var e: Vector3 = eave_pt.call(side, u)
				var rp: Vector3 = ridge_pt.call(side, u)
				var p := e.lerp(rp, t)
				# вогнутый скат + приподнятые углы у карниза
				var y := h_total * t - 0.35 * sin(PI * t) * (1.0 - t * 0.3)
				y += (0.3 + ov * 0.35) * pow(absf(u), 4.0) * (1.0 - t) * (1.0 - t)
				p.y = y - ov * pitch
				row.append(base + b * p)
			grid.append(row)
		for r in rows:
			for cidx in cols:
				var a: Vector3 = grid[r][cidx]
				var bb: Vector3 = grid[r][cidx + 1]
				var cc: Vector3 = grid[r + 1][cidx + 1]
				var dd: Vector3 = grid[r + 1][cidx]
				var n := (bb - a).cross(dd - a).normalized()
				if n.y < 0:
					n = -n
				_quad("roof", a, bb, cc, dd, n, true)
	if ridge and (ridge_half > 0.0 or ridge_half_z > 0.0):
		var ridge_len := 2.0 * maxf(ridge_half, ridge_half_z) + 0.6
		var rs := Vector3(ridge_len, 0.22, 0.32) if ridge_half > 0.0 else Vector3(0.32, 0.22, ridge_len)
		_box("wood", top + Vector3(0, -0.02, 0), rs, b, false)
	# Коллизия ската: выпуклая оболочка по линии стен (без свеса), чтобы за карниз можно было уцепиться.
	var pts := PackedVector3Array()
	var rise_at_wall := rise
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			pts.append(base + b * Vector3(sx * w * 0.5, 0, sz * d * 0.5))
	pts.append(base + b * Vector3(-ridge_half, rise_at_wall, -ridge_half_z))
	pts.append(base + b * Vector3(ridge_half, rise_at_wall, ridge_half_z))
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	var cs := CollisionShape3D.new()
	cs.shape = shape
	_body.add_child(cs)
	return rise


func _pagoda(base: Vector3) -> void:
	var y := base.y
	var size := 8.0
	var tiers := 5
	for i in tiers:
		var h := 4.0 if i == 0 else 3.0
		var o := Vector3(base.x, y, base.z)
		if i == 0:
			var lo := _ground_min(Vector2(base.x, base.z), 5.0, 5.0)
			_box("stone", Vector3(base.x, (lo + y) * 0.5 - 0.3, base.z), Vector3(size + 1.2, y - lo + 0.6, size + 1.2), Basis.IDENTITY, true)
		_box("plaster", o + Vector3(0, h * 0.5, 0), Vector3(size, h, size), Basis.IDENTITY, true)
		for sx in [-1, 1]:
			for sz in [-1, 1]:
				_box("wood", o + Vector3(sx * (size * 0.5 - 0.1), h * 0.5, sz * (size * 0.5 - 0.1)), Vector3(0.35, h, 0.35), Basis.IDENTITY, false)
		_box("wood", o + Vector3(0, h - 0.1, 0), Vector3(size + 0.1, 0.25, size + 0.1), Basis.IDENTITY, false)
		for side in 4:
			var n := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI * 0.5)
			_window(o + Vector3(0, h * 0.55, 0) + n * (size * 0.5 + 0.04), Basis(Vector3.UP, side * PI * 0.5), Vector3(0, 0, 1))
		var next := size - 1.4
		# Крыша яруса: от стен до основания следующего яруса
		var pitch := 0.55
		_roof(o + Vector3(0, h, 0), size, size, Basis.IDENTITY, 2.1, pitch, false)
		y += h + (size - next) * 0.5 * pitch
		size = next
	# Шпиль и «насест» на вершине — будущая обзорная точка
	var top := Vector3(base.x, y, base.z)
	for k in 6:
		_box("wood", top + Vector3(0, 0.5 + k * 0.7, 0), Vector3(0.5 - k * 0.06, 0.6, 0.5 - k * 0.06), Basis.IDENTITY, k == 0)
	_box("wood", top + Vector3(0, 0.4, 2.2), Vector3(0.25, 0.25, 4.4), Basis.IDENTITY, true)
	landmarks["pagoda_top"] = top
	landmarks["pagoda_perch"] = top + Vector3(0, 0.55, 4.2)


func _plaza(c: Vector2, half: float) -> void:
	_drape("street", c, Vector2(half, half), 2.0)


func _street(axis: String, at: float, a: float, b: float) -> void:
	var c := center
	var mid := Vector2(c.x + (a + b) * 0.5, at) if axis == "x" else Vector2(at, c.y + (a + b) * 0.5)
	var half := Vector2((b - a) * 0.5, STREET_HALF) if axis == "x" else Vector2(STREET_HALF, (b - a) * 0.5)
	_drape("street", mid, half, 2.0)
	streets.append(Rect2(mid - half, half * 2.0))


## Мостовая, повторяющая рельеф (сетка с шагом step над землёй).
func _drape(mat: String, c: Vector2, half: Vector2, step: float) -> void:
	var nx := int(ceil(half.x * 2.0 / step))
	var nz := int(ceil(half.y * 2.0 / step))
	for j in nz:
		for i in nx:
			var x0 := c.x - half.x + i * step
			var z0 := c.y - half.y + j * step
			var x1 := minf(x0 + step, c.x + half.x)
			var z1 := minf(z0 + step, c.y + half.y)
			if Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5).distance_to(center) > radius + 2.0:
				continue
			var p00 := Vector3(x0, _h(x0, z0) + 0.04, z0)
			var p10 := Vector3(x1, _h(x1, z0) + 0.04, z0)
			var p11 := Vector3(x1, _h(x1, z1) + 0.04, z1)
			var p01 := Vector3(x0, _h(x0, z1) + 0.04, z1)
			_quad(mat, p00, p10, p11, p01, Vector3.UP, true)


# ================================================================== геометрия

func _h(x: float, z: float) -> float:
	return terrain.height_at(x, z)


func _ground_min(p: Vector2, hx: float, hz: float) -> float:
	var m := INF
	for sx in [-1.0, 0.0, 1.0]:
		for sz in [-1.0, 0.0, 1.0]:
			m = minf(m, _h(p.x + sx * hx, p.y + sz * hz))
	return m


func _ground_max(p: Vector2, hx: float, hz: float) -> float:
	var m := -INF
	for sx in [-1.0, 0.0, 1.0]:
		for sz in [-1.0, 0.0, 1.0]:
			m = maxf(m, _h(p.x + sx * hx, p.y + sz * hz))
	return m


## Параллелепипед: центр c, размер s, поворот b. UV — в метрах по граням.
func _box(mat: String, c: Vector3, s: Vector3, b: Basis, collide: bool) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var cn := n * h
		var eu := u * h
		var ev := v * h
		var corners := [cn - eu - ev, cn + eu - ev, cn + eu + ev, cn - eu + ev]
		var su := absf(u.dot(s))
		var sv := absf(v.dot(s))
		var uvs := [Vector2(0, sv), Vector2(su, sv), Vector2(su, 0), Vector2(0, 0)]
		var w := []
		for k in 4:
			w.append(c + b * (corners[k] as Vector3))
		_emit_quad(mat, w, uvs, (b * n).normalized())
	if collide:
		var bs := BoxShape3D.new()
		bs.size = s
		var cs := CollisionShape3D.new()
		cs.shape = bs
		cs.transform = Transform3D(b, c)
		_body.add_child(cs)


## Четырёхугольник по 4 точкам с UV по мировым координатам (в метрах).
func _quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, world_uv: bool) -> void:
	var t1 := (b - a).normalized()
	var t2 := n.cross(t1).normalized()
	var uvs := []
	for p in [a, b, c, d]:
		uvs.append(Vector2((p - a).dot(t1), (p - a).dot(t2)))
	_emit_quad(mat, [a, b, c, d], uvs, n)


func _emit_quad(mat: String, p: Array, uv: Array, n: Vector3) -> void:
	var st: SurfaceTool = _st[mat]
	# Godot: лицевая сторона — обход по часовой стрелке, если смотреть снаружи.
	var order := [0, 1, 2, 0, 2, 3]
	var cr := ((p[1] as Vector3) - (p[0] as Vector3)).cross((p[2] as Vector3) - (p[0] as Vector3))
	if cr.dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for k in order:
		st.set_normal(n)
		st.set_uv(uv[k])
		st.add_vertex(p[k])


func _commit() -> void:
	for m in MATS:
		var st: SurfaceTool = _st[m]
		st.generate_tangents()
		var mesh := st.commit()
		if mesh.get_surface_count() == 0:
			continue
		mesh.surface_set_material(0, load(MATS[m]))
		var mi := MeshInstance3D.new()
		mi.name = "Town_" + m
		mi.mesh = mesh
		add_child(mi)
