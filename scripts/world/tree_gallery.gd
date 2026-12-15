extends Node3D
## Тестовая сцена: варианты процедурных деревьев (полные и упрощённые).

func _ready() -> void:
	var tb := TreeBuilder.new()
	var bark: Material = load("res://materials/bark.tres")
	var leaf: Material = load("res://materials/foliage_leaf.tres")
	var needle: Material = load("res://materials/foliage_needle.tres")
	var x := -16.0
	for kind in [TreeBuilder.Kind.BROADLEAF, TreeBuilder.Kind.CONIFER]:
		for v in 3:
			for simple in [false, true]:
				var mi := MeshInstance3D.new()
				mi.mesh = tb.build(kind, 100 + v, simple)
				mi.set_surface_override_material(0, bark)
				mi.set_surface_override_material(1, leaf if kind == TreeBuilder.Kind.BROADLEAF else needle)
				mi.position = Vector3(x, 0, -6.0 if simple else 0.0)
				add_child(mi)
			x += 6.5
