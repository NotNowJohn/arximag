extends Node3D
## Тестовая сцена: персонаж в ключевых позах каждой анимации (для проверки на скриншотах).

const POSES := [
	["idle", 0.5], ["walk", 0.3], ["run", 0.2], ["sprint", 0.15], ["jump_run", 0.3],
	["jump_stand", 0.3], ["fall", 0.3], ["land", 0.15], ["land_hard", 0.3], ["roll", 0.45],
]


func _ready() -> void:
	var lib := AnimCatalog.build_library()
	var model_scene: PackedScene = load("res://assets/mixamo/Idle.fbx")
	for i in POSES.size():
		var m: Node3D = model_scene.instantiate()
		add_child(m)
		m.position = Vector3((i - (POSES.size() - 1) / 2.0) * 1.5, 0, 0)
		for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			var mat: StandardMaterial3D = mi.mesh.surface_get_material(0).duplicate()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.albedo_color.a = 1.0
			mi.set_surface_override_material(0, mat)
		var ap: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
		ap.add_animation_library("hero", lib)
		ap.play("hero/" + POSES[i][0])
		ap.seek(POSES[i][1], true)
		ap.pause()
		var label := Label3D.new()
		label.text = POSES[i][0]
		label.position = m.position + Vector3(0, 2.15, 0)
		label.font_size = 40
		label.outline_size = 8
		add_child(label)
