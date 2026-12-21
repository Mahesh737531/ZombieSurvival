extends CharacterBody3D

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.5
const ACCEL := 14.0
const FRICTION := 18.0
const GRAVITY := 22.0
const JUMP_SPEED := 7.5

var controls: Node
var cam_yaw := 0.0
var _was_jump := false

func _ready() -> void:
	if controls == null:
		controls = get_tree().get_first_node_in_group("virtual_controls")

	var mesh := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	mesh.mesh = capsule
	mesh.position.y = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.65, 0.95)
	mesh.material_override = mat
	add_child(mesh)

	var nose := MeshInstance3D.new()
	var nose_box := BoxMesh.new()
	nose_box.size = Vector3(0.18, 0.18, 0.35)
	nose.mesh = nose_box
	nose.position = Vector3(0.0, 1.35, -0.42)
	var nose_mat := StandardMaterial3D.new()
	nose_mat.albedo_color = Color(1.0, 0.85, 0.2)
	nose.material_override = nose_mat
	add_child(nose)

	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.8
	col.position.y = 0.9
	col.shape = shape
	add_child(col)

	floor_snap_length = 0.3
	up_direction = Vector3.UP

func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	var sprinting := false
	var jump := false
	if controls != null:
		input = controls.get("move_vector")
		sprinting = controls.get("sprint_held")
		jump = controls.get("jump_pressed")
	if typeof(input) != TYPE_VECTOR2:
		input = Vector2.ZERO

	var forward := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	var dir := right * input.x + forward * (-input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()

	var speed := SPRINT_SPEED if sprinting else WALK_SPEED
	var target := dir * speed
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	var step := (ACCEL if dir.length() > 0.01 else FRICTION) * delta
	horiz = horiz.move_toward(target, step)
	velocity.x = horiz.x
	velocity.z = horiz.z

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	if jump and not _was_jump and is_on_floor():
		velocity.y = JUMP_SPEED
	_was_jump = jump

	if dir.length() > 0.05:
		var want_yaw := atan2(-dir.x, -dir.z)
		rotation.y = lerp_angle(rotation.y, want_yaw, clampf(delta * 10.0, 0.0, 1.0))

	move_and_slide()
