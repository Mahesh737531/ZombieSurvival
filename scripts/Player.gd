extends CharacterBody3D

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.5
const ACCEL := 14.0
const FRICTION := 18.0
const GRAVITY := 22.0
const JUMP_SPEED := 7.5
const CHAR_HEIGHT := 2.4
const CHAR_RADIUS := 0.45
const MariaScene = preload("res://assets/models/Maria.fbx")

var controls: Node
var cam_yaw := 0.0
var _was_jump := false

var _model: Node3D
var _anim: AnimationPlayer
var _idle_anim := ""
var _walk_anim := ""
var _current_anim := ""

func _ready() -> void:
	if controls == null:
		controls = get_tree().get_first_node_in_group("virtual_controls")

	var inst := MariaScene.instantiate()
	if inst is Node3D:
		_model = inst as Node3D
		add_child(_model)
		_fit_model()

	var players: Array = []
	if _model != null:
		players = _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		var names := _anim.get_animation_list()
		for n in names:
			var low := String(n).to_lower()
			if _idle_anim == "" and (low.contains("idle") or low.contains("stand")):
				_idle_anim = String(n)
			if _walk_anim == "" and (low.contains("walk") or low.contains("run")):
				_walk_anim = String(n)
		if _idle_anim == "":
			_idle_anim = String(names[0]) if names.size() > 0 else ""
		_set_anim(_idle_anim)

	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = CHAR_RADIUS
	shape.height = CHAR_HEIGHT
	col.position.y = CHAR_HEIGHT * 0.5
	col.shape = shape
	add_child(col)

	floor_snap_length = 0.3
	up_direction = Vector3.UP

func _fit_model() -> void:
	var box := AABB()
	var found := false
	var meshes := _model.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		var mi: MeshInstance3D = m as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var b: AABB = mi.mesh.get_aabb()
		b = _relative_transform(mi) * b
		if not found:
			box = b
			found = true
		else:
			box = box.merge(b)
	if not found or box.size.y <= 0.001:
		return
	var scale_factor := CHAR_HEIGHT / box.size.y
	_model.scale = Vector3.ONE * scale_factor
	_model.position = Vector3(
		-box.get_center().x * scale_factor,
		-box.position.y * scale_factor,
		-box.get_center().z * scale_factor
	)

func _relative_transform(node: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null:
		if n is Node3D:
			t = (n as Node3D).transform * t
		if n == _model:
			break
		n = n.get_parent()
	return t

func _set_anim(name: String) -> void:
	if _anim == null or name == "" or name == _current_anim:
		return
	if _anim.has_animation(name):
		_anim.play(name)
		_current_anim = name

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
		if _walk_anim != "":
			_set_anim(_walk_anim)
	elif _idle_anim != "":
		_set_anim(_idle_anim)

	move_and_slide()
