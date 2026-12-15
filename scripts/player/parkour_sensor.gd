class_name ParkourSensor
extends RefCounted
## Лучевые проверки для паркура: стена перед героем, верхний край уступа, толщина препятствия,
## свободное место наверху. Слой 2 (CLIMB_LAYER) — поверхности, по которым можно лазать.

const SOLID_MASK := 1 | 2
const CLIMB_LAYER := 2


## Ищет препятствие перед точкой feet в направлении forward.
## Возвращает {} или словарь: wall (точка на стене), normal (горизонтальная нормаль стены),
## climbable, и если найден верх: top (точка), ledge_y, height (над feet), thin (можно перепрыгнуть).
static func probe(body: CollisionObject3D, feet: Vector3, forward: Vector3, reach := 0.9, max_up := 3.2) -> Dictionary:
	var space := body.get_world_3d().direct_space_state
	var ex := [body.get_rid()]
	var hit := {}
	for h in [0.45, 1.1, 1.8]:
		var from: Vector3 = feet + Vector3(0, h, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + forward * reach, SOLID_MASK, ex)
		var r := space.intersect_ray(q)
		if not r.is_empty() and absf((r["normal"] as Vector3).y) < 0.4:
			hit = r
			break
	if hit.is_empty():
		return {}
	var n := Vector3(hit["normal"].x, 0, hit["normal"].z).normalized()
	var wall: Vector3 = hit["position"]
	var collider: Object = hit["collider"]
	var res := {
		"wall": wall,
		"normal": n,
		"climbable": _layer_of(collider) & CLIMB_LAYER != 0,
	}
	# Верх препятствия: луч сверху вниз чуть за плоскостью стены.
	var top_from := Vector3(wall.x, feet.y + max_up, wall.z) - n * 0.3
	var q2 := PhysicsRayQueryParameters3D.create(top_from, Vector3(top_from.x, feet.y + 0.2, top_from.z), SOLID_MASK, ex)
	var top := space.intersect_ray(q2)
	if not top.is_empty() and (top["normal"] as Vector3).y > 0.7:
		var ty: float = top["position"].y
		res["top"] = top["position"]
		res["ledge_y"] = ty
		res["height"] = ty - feet.y
		# Толщина: за препятствием поверхность заметно ниже верха?
		var far_from := top_from - n * 1.3
		var q3 := PhysicsRayQueryParameters3D.create(far_from, Vector3(far_from.x, feet.y - 1.5, far_from.z), SOLID_MASK, ex)
		var far := space.intersect_ray(q3)
		res["thin"] = far.is_empty() or (far["position"] as Vector3).y < ty - 0.4
		if not far.is_empty():
			res["beyond"] = far["position"]
	return res


## Слой столкновений объекта (у физических тел и у CSG-фигур есть свойство collision_layer).
static func _layer_of(o: Object) -> int:
	if o != null and "collision_layer" in o:
		return int(o.get("collision_layer"))
	return 0


## Свободно ли место для стоящего героя (капсула 1.8×0.32) с ногами в точке feet.
static func has_room(body: CollisionObject3D, feet: Vector3) -> bool:
	var space := body.get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	# Капсула от 0.35 до 1.85 м над ступнями: на скате крыши нижний край не цепляет черепицу.
	q.transform = Transform3D(Basis.IDENTITY, feet + Vector3(0, 1.1, 0))
	q.collision_mask = SOLID_MASK
	q.exclude = [body.get_rid()]
	return space.intersect_shape(q, 1).is_empty()


## Высота поверхности под точкой p (луч сверху вниз), или NAN.
static func surface_y(body: CollisionObject3D, p: Vector3, above := 1.5, below := 2.0) -> float:
	var space := body.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, above, 0), p - Vector3(0, below, 0), SOLID_MASK, [body.get_rid()])
	var r := space.intersect_ray(q)
	return NAN if r.is_empty() else (r["position"] as Vector3).y
