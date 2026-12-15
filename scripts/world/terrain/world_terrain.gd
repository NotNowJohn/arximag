class_name WorldTerrain
extends Node3D
## Ландшафт из карты высот (assets/world/heightmap.res, 1 м на пиксель, центр мира в (0,0)).
## Делится на участки 64×64 м с тремя уровнями детализации и плавными переходами.

const CHUNK := 64
## Шаг сетки (м) и дальность для каждого уровня детализации.
const LODS := [
	{"step": 1, "begin": 0.0, "end": 170.0},
	{"step": 2, "begin": 170.0, "end": 460.0},
	{"step": 8, "begin": 460.0, "end": 0.0},
]
## Шаг самой грубой сетки: по нему считаются высоты на краях участков (совпадают у всех уровней).
const EDGE_STEP := 8
const FADE := 25.0

@export var heightmap: Image
@export var material: Material
@export var build_collision := true

var size := 0
var half := 0.0
var _h := PackedFloat32Array()


func _ready() -> void:
	if heightmap == null:
		heightmap = load("res://assets/world/heightmap.res")
	_read_heights()
	_build_chunks()
	if build_collision:
		_build_collision()


func _read_heights() -> void:
	size = heightmap.get_width()
	half = (size - 1) * 0.5
	var raw := heightmap.get_data()  # FORMAT_RF: float32 на пиксель
	_h = raw.to_float32_array()


func h_at_index(i: int, j: int) -> float:
	i = clampi(i, 0, size - 1)
	j = clampi(j, 0, size - 1)
	return _h[j * size + i]


## Высота поверхности в мировой точке (билинейно).
func height_at(x: float, z: float) -> float:
	var gx := clampf(x + half, 0.0, size - 1.001)
	var gz := clampf(z + half, 0.0, size - 1.001)
	var i := int(gx)
	var j := int(gz)
	var fx := gx - i
	var fz := gz - j
	var a := lerpf(h_at_index(i, j), h_at_index(i + 1, j), fx)
	var b := lerpf(h_at_index(i, j + 1), h_at_index(i + 1, j + 1), fx)
	return lerpf(a, b, fz)


func normal_at(x: float, z: float) -> Vector3:
	var hx := height_at(x + 1.0, z) - height_at(x - 1.0, z)
	var hz := height_at(x, z + 1.0) - height_at(x, z - 1.0)
	return Vector3(-hx, 2.0, -hz).normalized()


func world_extent() -> float:
	return half


# ------------------------------------------------------------------ меши

func _build_chunks() -> void:
	var chunks := (size - 1) / CHUNK
	for cj in chunks:
		for ci in chunks:
			for lod in LODS:
				var mi := MeshInstance3D.new()
				mi.mesh = _chunk_mesh(ci * CHUNK, cj * CHUNK, lod["step"])
				mi.material_override = material
				mi.visibility_range_begin = lod["begin"]
				mi.visibility_range_end = lod["end"]
				mi.visibility_range_begin_margin = 0.0
				mi.visibility_range_end_margin = 0.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod["step"] <= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)


func _chunk_mesh(i0: int, j0: int, step: int) -> ArrayMesh:
	var n := CHUNK / step + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.resize(n * n)
	norms.resize(n * n)
	for b in n:
		for a in n:
			var i := i0 + a * step
			var j := j0 + b * step
			var k := b * n + a
			verts[k] = Vector3(i - half, _edge_aware_h(i, j, i0, j0), j - half)
			var hx := h_at_index(i + step, j) - h_at_index(i - step, j)
			var hz := h_at_index(i, j + step) - h_at_index(i, j - step)
			norms[k] = Vector3(-hx, 2.0 * step, -hz).normalized()
	for b in n - 1:
		for a in n - 1:
			var k := b * n + a
			idx.append_array([k, k + 1, k + n, k + 1, k + n + 1, k + n])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## На краю участка высота линейно интерполируется по грубой сетке EDGE_STEP,
## внутри — точная. Благодаря этому соседние участки любой детализации стыкуются без щелей.
func _edge_aware_h(i: int, j: int, i0: int, j0: int) -> float:
	var on_x := i == i0 or i == i0 + CHUNK
	var on_z := j == j0 or j == j0 + CHUNK
	if on_x and not on_z:
		var a := (j / EDGE_STEP) * EDGE_STEP
		return lerpf(h_at_index(i, a), h_at_index(i, a + EDGE_STEP), float(j - a) / EDGE_STEP)
	if on_z and not on_x:
		var a := (i / EDGE_STEP) * EDGE_STEP
		return lerpf(h_at_index(a, j), h_at_index(a + EDGE_STEP, j), float(i - a) / EDGE_STEP)
	return h_at_index(i, j)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var shape := HeightMapShape3D.new()
	shape.map_width = size
	shape.map_depth = size
	shape.map_data = _h
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
