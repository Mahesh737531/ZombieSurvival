extends CharacterBody3D

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.5
const ACCEL := 14.0
const FRICTION := 18.0
const GRAVITY := 20.0
const JUMP_SPEED := 9.0
const EXTRA_GRAVITY := 30.0
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.12
const CHAR_HEIGHT := 3.2
const CHAR_RADIUS := 0.6

const MariaScene = preload("res://assets/models/Maria.fbx")
const IdleScene = preload("res://assets/models/animations/Standing_Idle.fbx")
const WalkScene = preload("res://assets/models/animations/Walking.fbx")
const RunScene = preload("res://assets/models/animations/Running.fbx")
const JumpScene = preload("res://assets/models/animations/Jumping.fbx")

var controls: Node
var cam_yaw := 0.0
var _was_jump := false

var _model: Node3D
var _anim: AnimationPlayer
var _current_anim := ""
var _jump_lock := false
var _move_amount := 0.0
var _coyote := 0.0
var _jump_buffer := 0.0

func _ready() -> void:
	if controls == null:
		controls = get_tree().get_first_node_in_group("virtual_controls")

	var inst := MariaScene.instantiate()
	if inst is Node3D:
		_model = inst as Node3D
		add_child(_model)
		_fit_model()

	_install_animations()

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

func _install_animations() -> void:
	if _model == null:
		return
	var players := _model.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
	else:
		_anim = AnimationPlayer.new()
		_anim.name = "AnimationPlayer"
		_model.add_child(_anim)

	var lib := AnimationLibrary.new()
	_put_clip(lib, "idle", _first_anim(IdleScene), true)
	_put_clip(lib, "walk", _first_anim(WalkScene), true)
	_put_clip(lib, "run", _first_anim(RunScene), true)
	_put_clip(lib, "jump", _first_anim(JumpScene), false)

	if not lib.has_animation("idle") and _anim.get_animation_list().size() > 0:
		_put_clip(lib, "idle", _anim.get_animation(String(_anim.get_animation_list()[0])).duplicate() as Animation, true)

	if _anim.has_animation_library("clips"):
		_anim.remove_animation_library("clips")
	_anim.add_animation_library("clips", lib)

	_anim.animation_finished.connect(_on_anim_finished)
	_set_anim("idle")

func _first_anim(scene) -> Animation:
	var inst = scene.instantiate()
	var result: Animation = null
	var ps: Array = inst.find_children("*", "AnimationPlayer", true, false)
	if not ps.is_empty():
		var src: AnimationPlayer = ps[0] as AnimationPlayer
		var names := src.get_animation_list()
		if names.size() > 0:
			var a := src.get_animation(String(names[0]))
			if a != null:
				result = a.duplicate() as Animation
	inst.free()
	return result

func _put_clip(lib: AnimationLibrary, name: String, anim: Animation, loop: bool) -> void:
	if lib == null or anim == null:
		return
	_strip_root_motion(anim)
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	lib.add_animation(name, anim)

func _strip_root_motion(anim: Animation) -> void:
	for i in range(anim.get_track_count()):
		var path := String(anim.track_get_path(i))
		if not path.ends_with("mixamorig_Hips"):
			continue
		for k in range(anim.track_get_key_count(i)):
			var value = anim.track_get_key_value(i, k)
			if typeof(value) != TYPE_VECTOR3:
				continue
			var vec: Vector3 = value
			vec.x = 0.0
			vec.z = 0.0
			anim.track_set_key_value(i, k, vec)

func _on_anim_finished(_name) -> void:
	if _anim != null:
		_anim.playback_speed = 1.0
	if _jump_lock:
		_jump_lock = false
		_set_anim("idle")

func _set_anim(name: String) -> void:
	if _anim == null or name == "" or name == _current_anim:
		return
	var full := "clips/" + name
	if not _anim.has_animation(full) and _anim.has_animation(name):
		full = name
	if _anim.has_animation(full):
		_anim.play(full)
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

	if is_on_floor():
		_coyote = COYOTE_TIME
	else:
		_coyote = maxf(_coyote - delta, 0.0)

	if jump and not _was_jump:
		_jump_buffer = JUMP_BUFFER
	_was_jump = jump
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)

	if _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = JUMP_SPEED
		_jump_buffer = 0.0
		_coyote = 0.0
		_jump_lock = true
		if _anim != null:
			_anim.playback_speed = 1.8
		_set_anim("jump")

	if not jump and velocity.y > 0.0:
		velocity.y -= EXTRA_GRAVITY * delta

	_move_amount = lerp(_move_amount, dir.length(), clampf(delta * 10.0, 0.0, 1.0))
	if not _jump_lock:
		if _move_amount > 0.25 and sprinting:
			_set_anim("run")
		elif _move_amount > 0.15:
			_set_anim("walk")
		else:
			_set_anim("idle")

	if dir.length() > 0.05:
		var want_yaw := atan2(dir.x, dir.z)
		rotation.y = lerp_angle(rotation.y, want_yaw, clampf(delta * 10.0, 0.0, 1.0))

	if _jump_lock and is_on_floor() and velocity.y <= 0.0:
		_jump_lock = false
	if not _jump_lock and _anim != null and _anim.playback_speed != 1.0:
		_anim.playback_speed = 1.0

	move_and_slide()
