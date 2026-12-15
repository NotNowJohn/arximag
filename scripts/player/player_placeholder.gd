extends CharacterBody3D
## Временный герой для этапа 0: бег, спринт, прыжок и камера от третьего лица.
## На этапе 1 заменим на модель с анимациями.

@export var walk_speed := 3.2
@export var run_speed := 6.0
@export var sprint_speed := 9.5
@export var jump_velocity := 5.2
@export var turn_speed := 12.0
@export var mouse_sensitivity := 0.0025

@onready var pivot: Node3D = $CameraPivot
@onready var body_mesh: Node3D = $Body

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	($CameraPivot/SpringArm as SpringArm3D).add_excluded_object(get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		pivot.rotation.y -= event.relative.x * mouse_sensitivity
		pivot.rotation.x = clampf(pivot.rotation.x - event.relative.y * mouse_sensitivity, deg_to_rad(-70), deg_to_rad(50))
	elif event.is_action_pressed("pause"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (Basis(Vector3.UP, pivot.global_rotation.y) * Vector3(input.x, 0, input.y))
	dir.y = 0
	var speed := sprint_speed if Input.is_action_pressed("sprint") else run_speed
	if input.length() < 0.5:
		speed = lerpf(walk_speed, speed, input.length() * 2.0)

	var target := dir.normalized() * speed if dir.length() > 0.01 else Vector3.ZERO
	var accel := 14.0 if is_on_floor() else 3.0
	velocity.x = move_toward(velocity.x, target.x, accel * speed * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * speed * delta)

	if dir.length() > 0.01:
		var yaw := atan2(-dir.x, -dir.z)
		body_mesh.rotation.y = lerp_angle(body_mesh.rotation.y, yaw, turn_speed * delta)

	move_and_slide()

	if global_position.y < -50.0:
		global_position = Vector3(0, 2, 0)
		velocity = Vector3.ZERO
