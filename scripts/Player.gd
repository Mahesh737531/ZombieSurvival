extends CharacterBody3D

signal health_changed(current: float, maximum: float)
signal damaged(amount: float)
signal ammo_changed(current: int, magazine: int, reloading: bool)
signal died

const WALK_SPEED := 5.0
const SPRINT_SPEED := 8.5
const ACCEL := 14.0
const FRICTION := 18.0
const GRAVITY := 20.0
const KNOCKBACK := 2.0
const KNOCKBACK_MAX := 3.0
const KNOCKBACK_FRICTION := 24.0
const HIT_COOLDOWN := 0.6
const MAG_SIZE := 12
const FIRE_INTERVAL := 0.18
const RELOAD_TIME := 1.2
const SHOT_DAMAGE := 10.0
const SHOT_RANGE := 26.0
const CHAR_HEIGHT := 3.2
const CHAR_RADIUS := 0.6

const MariaScene = preload("res://assets/models/Maria.fbx")
const IdleScene = preload("res://assets/models/animations/Standing_Idle.fbx")
const WalkScene = preload("res://assets/models/animations/Walking.fbx")
const RunScene = preload("res://assets/models/animations/Running.fbx")
const JumpScene = preload("res://assets/models/animations/Jumping.fbx")

var controls: Node
var camera: Camera3D
var cam_yaw := 0.0
var _was_jump := false

var _model: Node3D
var _anim: AnimationPlayer
var _current_anim := ""
var _jump_lock := false
var _move_amount := 0.0
var health: float = 100.0
var max_health: float = 100.0
var _knockback := Vector3.ZERO
var _hit_cooldown := 0.0
var active: bool = true
var ammo: int = MAG_SIZE
var reloading: bool = false
var _fire_timer := 0.0
var _reload_timer := 0.0
var _gun: Node3D
var _muzzle: Node3D
var _flash_mesh: MeshInstance3D
var _flash_timer := 0.0
var _aim_point := Vector3.FORWARD

func _ready() -> void:
	if controls == null:
		controls = get_tree().get_first_node_in_group("virtual_controls")

	var inst := MariaScene.instantiate()
	if inst is Node3D:
		_model = inst as Node3D
		add_child(_model)
		_fit_model()

	_install_animations()
	_build_gun()

	var col := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = CHAR_RADIUS
	shape.height = CHAR_HEIGHT
	col.position.y = CHAR_HEIGHT * 0.5
	col.shape = shape
	add_child(col)

	floor_snap_length = 0.3
	up_direction = Vector3.UP
	collision_layer = 4
	collision_mask = 1

func _build_gun() -> void:
	_gun = Node3D.new()
	_gun.name = "Pistol"
	add_child(_gun)
	_gun.position = Vector3(0.45, 1.35, -0.15)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.13, 0.15)

	var body := MeshInstance3D.new()
	var body_box := BoxMesh.new()
	body_box.size = Vector3(0.12, 0.16, 0.65)
	body.mesh = body_box
	body.position = Vector3(0.0, 0.0, -0.25)
	body.material_override = mat
	_gun.add_child(body)

	var barrel := MeshInstance3D.new()
	var barrel_box := BoxMesh.new()
	barrel_box.size = Vector3(0.06, 0.06, 0.35)
	barrel.mesh = barrel_box
	barrel.position = Vector3(0.0, 0.0, -0.65)
	barrel.material_override = mat
	_gun.add_child(barrel)

	var grip := MeshInstance3D.new()
	var grip_box := BoxMesh.new()
	grip_box.size = Vector3(0.10, 0.24, 0.12)
	grip.mesh = grip_box
	grip.position = Vector3(0.0, -0.17, -0.02)
	grip.material_override = mat
	_gun.add_child(grip)

	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = Vector3(0.0, 0.0, -0.85)
	_gun.add_child(_muzzle)

	_flash_mesh = MeshInstance3D.new()
	var flash_sphere := SphereMesh.new()
	flash_sphere.radius = 0.13
	_flash_mesh.mesh = flash_sphere
	var flash_mat := StandardMaterial3D.new()
	flash_mat.albedo_color = Color(1.0, 0.78, 0.20)
	_flash_mesh.material_override = flash_mat
	_flash_mesh.position = Vector3(0.0, 0.0, -0.06)
	_flash_mesh.visible = false
	_muzzle.add_child(_flash_mesh)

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
	_put_clip(lib, "jump", _first_anim(JumpScene), false, false) # supplied Jumping.fbx, unmodified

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

func _put_clip(lib: AnimationLibrary, name: String, anim: Animation, loop: bool, strip_root: bool = true) -> void:
	if lib == null or anim == null:
		return
	if strip_root:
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

func take_damage(amount: float, from_position: Vector3) -> void:
	if health <= 0.0 or _hit_cooldown > 0.0:
		return
	_hit_cooldown = HIT_COOLDOWN
	health = maxf(health - amount, 0.0)
	health_changed.emit(health, max_health)
	damaged.emit(amount)
	if health <= 0.0:
		active = false
		died.emit()
		return
	var away := global_position - from_position
	away.y = 0.0
	if away.length() > 0.01:
		_knockback += away.normalized() * KNOCKBACK
		_knockback = _knockback.limit_length(KNOCKBACK_MAX)

func _process(delta: float) -> void:
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if _gun == null or _muzzle == null or camera == null:
		return

	var screen_center: Vector2 = get_viewport().size * 0.5
	var ray_from := camera.project_ray_origin(screen_center)
	var ray_dir := camera.project_ray_normal(screen_center)
	var ray_to := ray_from + ray_dir * SHOT_RANGE
	var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to)
	query.collision_mask = 3
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_aim_point = ray_to
	if not hit.is_empty():
		_aim_point = hit.get("position", ray_to)
	_gun.look_at(_aim_point, Vector3.UP)

	if _flash_timer > 0.0:
		_flash_timer = maxf(_flash_timer - delta, 0.0)
		if _flash_timer <= 0.0 and _flash_mesh != null:
			_flash_mesh.visible = false

func notify_ammo() -> void:
	ammo_changed.emit(ammo, MAG_SIZE, reloading)

func _start_reload() -> void:
	if reloading or ammo >= MAG_SIZE:
		return
	reloading = true
	_reload_timer = RELOAD_TIME
	notify_ammo()

func _fire() -> void:
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if camera == null:
		return

	var muzzle := _muzzle.global_position if _muzzle != null else global_position + Vector3(0.0, 1.35, 0.0)
	var screen_center: Vector2 = get_viewport().size * 0.5
	var ray_from := camera.project_ray_origin(screen_center)
	var ray_dir := camera.project_ray_normal(screen_center)
	var ray_to := ray_from + ray_dir * SHOT_RANGE

	var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to)
	query.collision_mask = 3 # world (1) + zombies (2); player is layer 4
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end = ray_to
	if not hit.is_empty():
		end = hit.get("position", ray_to)
		var collider = hit.get("collider")
		if collider != null and collider.has_method("take_damage"):
			collider.call("take_damage", SHOT_DAMAGE)
	if _flash_mesh != null:
		_flash_mesh.visible = true
		_flash_timer = 0.05
	_draw_tracer(muzzle, end)

func _draw_tracer(from: Vector3, to: Vector3) -> void:
	var tracer := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.05, 0.05, from.distance_to(to))
	tracer.mesh = box
	tracer.position = (from + to) * 0.5
	tracer.look_at(to, Vector3.UP)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.25)
	tracer.material_override = mat
	var parent: Node = get_parent()
	if parent == null:
		parent = get_tree().current_scene
	if parent != null:
		parent.add_child(tracer)
	await get_tree().create_timer(0.07).timeout
	if is_instance_valid(tracer):
		tracer.queue_free()

func _physics_process(delta: float) -> void:
	if not active:
		return
	_hit_cooldown = maxf(_hit_cooldown - delta, 0.0)
	var input := Vector2.ZERO
	var sprinting := false
	var jump := false
	var fire := false
	if controls != null:
		input = controls.get("move_vector")
		sprinting = bool(controls.get("sprint_held"))
		jump = bool(controls.get("jump_pressed"))
		fire = bool(controls.get("fire_held"))
	if typeof(input) != TYPE_VECTOR2:
		input = Vector2.ZERO

	_fire_timer = maxf(_fire_timer - delta, 0.0)
	if reloading:
		_reload_timer = maxf(_reload_timer - delta, 0.0)
		if _reload_timer <= 0.0:
			reloading = false
			ammo = MAG_SIZE
			notify_ammo()
	elif fire and _fire_timer <= 0.0:
		if ammo <= 0:
			_start_reload()
		else:
			ammo -= 1
			_fire_timer = FIRE_INTERVAL
			_fire()
			notify_ammo()
			if ammo <= 0:
				_start_reload()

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
	velocity.x = horiz.x + _knockback.x
	velocity.z = horiz.z + _knockback.z
	_knockback = _knockback.move_toward(Vector3.ZERO, KNOCKBACK_FRICTION * delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	# The supplied Jumping.fbx drives the whole jump visual. No physics launch
	# is added, so its original hip motion is used exactly as provided.
	if jump and not _was_jump and not _jump_lock:
		_jump_lock = true
		_set_anim("jump")
	_was_jump = jump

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

	move_and_slide()
