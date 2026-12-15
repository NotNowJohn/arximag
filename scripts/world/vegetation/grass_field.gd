class_name GrassField
extends Node3D
## Трава вокруг игрока: плитки 16×16 м в радиусе ~56 м, подгружаются по мере движения.

const TILE := 16.0
const RANGE := 3          # плиток в каждую сторону от игрока (7×7)
const PER_TILE := 1400

@export var terrain: WorldTerrain
@export var target: Node3D
@export var material: Material
@export var water_level := 0.0
## Квартал: трава не растёт сквозь дома и мостовую.
@export var town: Node3D

var _mesh: ArrayMesh
var _tiles := {}          # Vector2i -> MultiMeshInstance3D
var _center := Vector2i(999999, 999999)
var _density := FastNoiseLite.new()


func _ready() -> void:
	_mesh = _build_clump()
	_mesh.surface_set_material(0, material)
	_density.seed = 5
	_density.frequency = 0.03


func _process(_delta: float) -> void:
	if terrain == null or target == null:
		return
	var p := target.global_position
	var c := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if c == _center:
		return
	_center = c
	var keep := {}
	for dj in range(-RANGE, RANGE + 1):
		for di in range(-RANGE, RANGE + 1):
			var k := c + Vector2i(di, dj)
			keep[k] = true
			if not _tiles.has(k):
				_tiles[k] = _make_tile(k)
	for k: Vector2i in _tiles.keys():
		if not keep.has(k):
			if _tiles[k]:
				_tiles[k].queue_free()
			_tiles.erase(k)


func _make_tile(k: Vector2i) -> MultiMeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(k)
	var origin := Vector3(k.x * TILE, 0, k.y * TILE)
	var xfs: Array[Transform3D] = []
	for i in PER_TILE:
		var x := origin.x + rng.randf() * TILE
		var z := origin.z + rng.randf() * TILE
		if absf(x) > terrain.world_extent() - 2.0 or absf(z) > terrain.world_extent() - 2.0:
			continue
		if town and town.is_blocked(x, z):
			continue
		var h := terrain.height_at(x, z)
		if h < water_level + 1.0:
			continue
		var n := terrain.normal_at(x, z)
		if n.y < 0.72:
			continue
		if _density.get_noise_2d(x, z) * 0.5 + 0.5 < rng.randf() * 0.7:
			continue
		var s := rng.randf_range(0.7, 1.3)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		xfs.append(Transform3D(b, Vector3(x, h - 0.02, z) - origin))
	if xfs.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	mmi.global_position = origin
	return mmi


## Пучок из 7 травинок по 2 сегмента. COLOR.r — высота вдоль травинки, COLOR.a — ветер.
func _build_clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for b in 7:
		var a := rng.randf() * TAU
		var root := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.0, 0.16)
		var face := Vector3(cos(a + PI * 0.5), 0, sin(a + PI * 0.5))
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.05, 0.22)
		var height := rng.randf_range(0.22, 0.5)
		var width := rng.randf_range(0.012, 0.024)
		var segs := 2
		var prev_l := root - face * width
		var prev_r := root + face * width
		for s in range(1, segs + 1):
			var t := float(s) / segs
			var c := root + Vector3(0, height * t, 0) + lean * t * t
			var w := width * (1.0 - t * 0.85)
			var l := c - face * w
			var r := c + face * w
			var t0 := float(s - 1) / segs
			var nrm := face.cross(Vector3.UP).normalized()
			for v in [[prev_l, t0], [prev_r, t0], [r, t], [prev_l, t0], [r, t], [l, t]]:
				st.set_normal(nrm)
				st.set_color(Color(v[1], 1, 1, v[1]))
				st.add_vertex(v[0])
			prev_l = l
			prev_r = r
	return st.commit()
