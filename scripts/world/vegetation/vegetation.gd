class_name Vegetation
extends Node3D
## Расстановка деревьев, кустов, папоротника и камней по ландшафту.
## Детерминированно (seed), участками по 64 м; каждый вид на участке — один MultiMesh.

const CHUNK := 64.0
const MODELS := "res://assets/external/models/%s/%s_1k.gltf"

@export var terrain: WorldTerrain
@export var seed_value := 1234
@export var town_center := Vector2(-40, -30)
@export var town_radius := 100.0
@export var water_level := 0.0
## Дальность прорисовки: деревья (полные/упрощённые), мелочь, камни.
@export var tree_near := 200.0
@export var tree_far := 900.0
@export var small_far := 140.0
@export var rock_far := 400.0

var tree_count := 0
var prop_count := 0

var _forest := FastNoiseLite.new()
var _types := {}  # имя -> {mesh, materials}


func _ready() -> void:
	if terrain == null:
		return
	_forest.seed = seed_value
	_forest.frequency = 0.006
	_forest.fractal_octaves = 3
	_prepare_types()
	var n := int(terrain.world_extent() * 2.0 / CHUNK)
	for cj in n:
		for ci in n:
			_populate_chunk(ci, cj, n)


func _prepare_types() -> void:
	var tb := TreeBuilder.new()
	var bark: Material = load("res://materials/bark.tres")
	var leaf: Material = load("res://materials/foliage_leaf.tres")
	var needle: Material = load("res://materials/foliage_needle.tres")
	for v in 3:
		_types["broad%d" % v] = {"mesh": tb.build(TreeBuilder.Kind.BROADLEAF, 100 + v), "mats": [bark, leaf]}
		_types["broad%d_far" % v] = {"mesh": tb.build(TreeBuilder.Kind.BROADLEAF, 100 + v, true), "mats": [bark, leaf]}
		_types["conifer%d" % v] = {"mesh": tb.build(TreeBuilder.Kind.CONIFER, 200 + v), "mats": [bark, needle]}
		_types["conifer%d_far" % v] = {"mesh": tb.build(TreeBuilder.Kind.CONIFER, 200 + v, true), "mats": [bark, needle]}
	for id: String in _types:
		var t: Dictionary = _types[id]
		for k in (t["mats"] as Array).size():
			(t["mesh"] as ArrayMesh).surface_set_material(k, t["mats"][k])
	for id in ["shrub_02", "fern_02", "rock_moss_set_01", "boulder_01", "namaqualand_boulder_02", "dead_tree_trunk"]:
		var im := _import_scene(MODELS % [id, id])
		if im == null:
			continue
		# Сканы Poly Haven очень детальные (куст — 27 тыс. треугольников). MultiMesh выбирает
		# детализацию на весь участок сразу, поэтому готовим облегчённые версии заранее.
		_types[id] = {"mesh": _lod_variant(im, 0.15), "mats": []}
		_types[id + "_far"] = {"mesh": _lod_variant(im, 0.03), "mats": []}


## Загружает glTF-сцену и сливает её меши в один ImporterMesh с уровнями детализации.
func _import_scene(path: String) -> ImporterMesh:
	var packed: PackedScene = load(path)
	if packed == null:
		push_warning("Vegetation: нет модели %s (запустите tools/fetch_assets.py)" % path)
		return null
	var scene: Node3D = packed.instantiate()
	var im := ImporterMesh.new()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var xf := _rel_xform(mi, scene)
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for k in v.size(): v[k] = xf * v[k]
			arr[Mesh.ARRAY_VERTEX] = v
			if arr[Mesh.ARRAY_NORMAL] != null:
				var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for k in nn.size(): nn[k] = (xf.basis * nn[k]).normalized()
				arr[Mesh.ARRAY_NORMAL] = nn
			if arr[Mesh.ARRAY_TANGENT] != null:
				var tg: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
				for k in range(0, tg.size(), 4):
					var t := (xf.basis * Vector3(tg[k], tg[k + 1], tg[k + 2])).normalized()
					tg[k] = t.x; tg[k + 1] = t.y; tg[k + 2] = t.z
				arr[Mesh.ARRAY_TANGENT] = tg
			im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mi.mesh.surface_get_material(s))
	scene.free()
	im.generate_lods(25.0, 60.0, [])
	return im


## Меш из того уровня детализации, где треугольников ≈ ratio от исходного.
func _lod_variant(im: ImporterMesh, ratio: float) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in im.get_surface_count():
		var arr := im.get_surface_arrays(s)
		var full: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var best := full
		for l in im.get_surface_lod_count(s):
			var idx := im.get_surface_lod_indices(s, l)
			best = idx
			if idx.size() <= full.size() * ratio:
				break
		arr[Mesh.ARRAY_INDEX] = best
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, im.get_surface_material(s))
	return out


func _rel_xform(node: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


# ------------------------------------------------------------------ правила расстановки

func _populate_chunk(ci: int, cj: int, n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(ci, cj, seed_value))
	var x0 := -terrain.world_extent() + ci * CHUNK
	var z0 := -terrain.world_extent() + cj * CHUNK
	var center := Vector3(x0 + CHUNK * 0.5, 0, z0 + CHUNK * 0.5)
	var buckets := {}

	for k in 70:  # деревья
		var p := Vector2(x0 + rng.randf() * CHUNK, z0 + rng.randf() * CHUNK)
		var info := _site(p)
		if info.is_empty() or info["slope"] > 0.42:
			continue
		var forest := _forest.get_noise_2d(p.x, p.y) * 0.5 + 0.5
		var density := smoothstep(0.42, 0.62, forest) * 0.55 + 0.02
		if info["h"] > 150.0:
			density *= 0.2
		if rng.randf() > density:
			continue
		var conifer_p := smoothstep(20.0, 70.0, info["h"]) * 0.8 + 0.15
		var kind := "conifer" if rng.randf() < conifer_p else "broad"
		var v := rng.randi() % 3
		var xf := _xform(p, info["h"] - 0.15, rng.randf_range(0.8, 1.25), rng, Vector3.UP)
		_add(buckets, "%s%d" % [kind, v], xf)
		_add(buckets, "%s%d_far" % [kind, v], xf)
		tree_count += 1

	for k in 90:  # подлесок
		var p := Vector2(x0 + rng.randf() * CHUNK, z0 + rng.randf() * CHUNK)
		var info := _site(p)
		if info.is_empty() or info["slope"] > 0.5:
			continue
		var forest := _forest.get_noise_2d(p.x, p.y) * 0.5 + 0.5
		if rng.randf() > smoothstep(0.35, 0.6, forest) * 0.7 + 0.05:
			continue
		var id := "fern_02" if rng.randf() < 0.6 else "shrub_02"
		var xf := _xform(p, info["h"] - 0.05, rng.randf_range(0.7, 1.4), rng, info["n"])
		_add(buckets, id, xf)
		_add(buckets, id + "_far", xf)
		prop_count += 1

	for k in 8:  # камни на склонах
		var p := Vector2(x0 + rng.randf() * CHUNK, z0 + rng.randf() * CHUNK)
		var info := _site(p, true)
		if info.is_empty() or rng.randf() > 0.25 + info["slope"]:
			continue
		var r := rng.randf()
		var id := "rock_moss_set_01" if r < 0.45 else ("boulder_01" if r < 0.75 else "namaqualand_boulder_02")
		var xf := _xform(p, info["h"] - 0.3, rng.randf_range(0.8, 2.2), rng, info["n"])
		_add(buckets, id, xf)
		_add(buckets, id + "_far", xf)
		prop_count += 1

	if rng.randf() < 0.35:  # упавшее бревно
		var p := Vector2(x0 + rng.randf() * CHUNK, z0 + rng.randf() * CHUNK)
		var info := _site(p)
		if not info.is_empty() and info["slope"] < 0.25:
			var xf := _xform(p, info["h"] + 0.05, rng.randf_range(0.9, 1.3), rng, info["n"])
			_add(buckets, "dead_tree_trunk", xf)
			_add(buckets, "dead_tree_trunk_far", xf)
			prop_count += 1

	for id: String in buckets:
		_emit(id, buckets[id], center)
	_build_colliders(buckets, center)


## Коллизии участка: стволы — цилиндры, камни и брёвна — коробки по габаритам модели.
const SOLID := ["rock_moss_set_01", "boulder_01", "namaqualand_boulder_02", "dead_tree_trunk"]

func _build_colliders(buckets: Dictionary, center: Vector3) -> void:
	var body := StaticBody3D.new()
	var count := 0
	for id: String in buckets:
		var is_tree := (id.begins_with("broad") or id.begins_with("conifer")) and not id.ends_with("_far")
		if not is_tree and not id in SOLID:
			continue
		var aabb: AABB = (_types[id]["mesh"] as Mesh).get_aabb()
		for xf: Transform3D in buckets[id]:
			var s := xf.basis.get_scale().x
			var cs := CollisionShape3D.new()
			if is_tree:
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.28 * s
				cyl.height = 5.0 * s
				cs.shape = cyl
				cs.position = xf.origin - center + Vector3(0, cyl.height * 0.5, 0)
			else:
				var box := BoxShape3D.new()
				box.size = aabb.size * s * 0.85
				cs.shape = box
				var b := xf.basis.orthonormalized()
				cs.transform = Transform3D(b, xf.origin - center + b * (aabb.get_center() * s))
			body.add_child(cs)
			count += 1
	if count == 0:
		body.free()
		return
	body.position = center
	add_child(body)


## Пригодна ли точка: возвращает высоту, уклон и нормаль, либо {} если нельзя.
func _site(p: Vector2, allow_town := false) -> Dictionary:
	var h := terrain.height_at(p.x, p.y)
	if h < water_level + 1.5:
		return {}
	if not allow_town and p.distance_to(town_center) < town_radius:
		return {}
	if absf(p.x) > terrain.world_extent() - 4.0 or absf(p.y) > terrain.world_extent() - 4.0:
		return {}
	var nrm := terrain.normal_at(p.x, p.y)
	return {"h": h, "slope": 1.0 - nrm.y, "n": nrm}


func _xform(p: Vector2, y: float, s: float, rng: RandomNumberGenerator, up: Vector3) -> Transform3D:
	var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s)
	if up != Vector3.UP:
		var tilt := Quaternion(Vector3.UP, up.lerp(Vector3.UP, 0.4).normalized())
		b = Basis(tilt) * b
	return Transform3D(b, Vector3(p.x, y, p.y))


func _add(buckets: Dictionary, id: String, xf: Transform3D) -> void:
	if not _types.has(id):
		return
	if not buckets.has(id):
		buckets[id] = []
	buckets[id].append(xf)


func _emit(id: String, xfs: Array, center: Vector3) -> void:
	var t: Dictionary = _types[id]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = t["mesh"]
	mm.instance_count = xfs.size()
	for k in xfs.size():
		mm.set_instance_transform(k, Transform3D(xfs[k].basis, xfs[k].origin - center))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = center
	if id.begins_with("broad") or id.begins_with("conifer"):
		var far := id.ends_with("_far")
		mmi.visibility_range_begin = tree_near if far else 0.0
		mmi.visibility_range_end = tree_far if far else tree_near
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if far else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	elif id.begins_with("fern_02") or id.begins_with("shrub_02"):
		var far := id.ends_with("_far")
		mmi.visibility_range_begin = 50.0 if far else 0.0
		mmi.visibility_range_end = small_far if far else 50.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var far := id.ends_with("_far")
		mmi.visibility_range_begin = 90.0 if far else 0.0
		mmi.visibility_range_end = rock_far if far else 90.0
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if far else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)
