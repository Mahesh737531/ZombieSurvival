extends CharacterBody3D

signal died(zombie: Node)

const GRAVITY := 20.0
const SPEED := 2.4
const TURN_SPEED := 6.0
const ATTACK_RANGE := 1.7
const ATTACK_INTERVAL := 1.0
const DAMAGE := 12.0
const MAX_HEALTH := 30.0

var target: Node3D
var health: float = MAX_HEALTH
var active: bool = true
var _attack_timer := 0.0

func _ready() -> void:
	add_to_group("zombies")
	collision_layer = 2
	collision_mask = 1 # world only; player is layer 4, damage is handled by distance
	floor_snap_length = 0.3
	up_direction = Vector3.UP
	_build_body()

func _build_body() -> void:
	var torso := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.42
	capsule.height = 1.5
	torso.mesh = capsule
	torso.position.y = 0.85
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.20, 0.30, 0.18)
	torso.material_override = skin
	add_child(torso)

	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.28
	head.mesh = sphere
	head.position.y = 1.82
	var head_skin := StandardMaterial3D.new()
	head_skin.albedo_color = Color(0.42, 0.52, 0.32)
	head.material_override = head_skin
	add_child(head)

	var eyes := MeshInstance3D.new()
	var eye_box := BoxMesh.new()
	eye_box.size = Vector3(0.34, 0.07, 0.05)
	eyes.mesh = eye_box
	eyes.position = Vector3(0.0, 1.86, -0.26)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.albedo_color = Color(1.0, 0.15, 0.10)
	eyes.material_override = eye_mat
	add_child(eyes)

	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.42
	shape.height = 1.9
	col.position.y = 0.95
	col.shape = shape
	add_child(col)

func take_damage(amount: float) -> void:
	if not active:
		return
	health = maxf(health - amount, 0.0)
	if health <= 0.0:
		active = false
		died.emit(self)
		queue_free()

func _physics_process(delta: float) -> void:
	if not active:
		return
	_attack_timer = maxf(_attack_timer - delta, 0.0)

	if target == null or not is_instance_valid(target):
		target = get_tree().get_first_node_in_group("player") as Node3D

	if target != null:
		var to := target.global_position - global_position
		to.y = 0.0
		if to.length() > ATTACK_RANGE:
			var dir := to.normalized()
			var horiz := Vector3(velocity.x, 0.0, velocity.z)
			horiz = horiz.lerp(dir * SPEED, clampf(delta * 5.0, 0.0, 1.0))
			velocity.x = horiz.x
			velocity.z = horiz.z
			rotation.y = lerp_angle(rotation.y, atan2(dir.x, dir.z), clampf(delta * TURN_SPEED, 0.0, 1.0))
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			if _attack_timer <= 0.0 and target.has_method("take_damage"):
				_attack_timer = ATTACK_INTERVAL
				target.call("take_damage", DAMAGE, global_position)

	velocity.y -= GRAVITY * delta
	move_and_slide()
