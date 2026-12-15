extends Node3D
## Корень игрового мира: ставит героя на землю в точке появления.

@export var spawn := Vector2(-40, -10)
@export var terrain: WorldTerrain
@export var hero: Node3D


func _ready() -> void:
	if terrain and hero:
		var y := terrain.height_at(spawn.x, spawn.y)
		hero.global_position = Vector3(spawn.x, y + 0.5, spawn.y)
