class_name Zombie
extends CharacterBody3D
## One base zombie. Every variant (walker / runner / tank) is the same scene and the same
## code - only the exported `type` resource changes speed, health, damage, size and colour.

signal died(pos: Vector3, points: int)

@export var type: ZombieType = null

var max_health := 60.0
var health := 60.0
var speed := 2.4
var damage := 8.0
var attack_interval := 1.0
var body_scale := 1.0
var body_color := Color(0.36, 0.55, 0.28)
var score_value := 10
var wave := 1

var target: Node3D = null
var alive := true
var sfx: Sfx = null
var effects_root: Node3D = null

@onready var _cs: CollisionShape3D = $CollisionShape3D
@onready var _agent: NavigationAgent3D = $NavigationAgent3D

var _model: Node3D = null
var _attack_cd := 0.0
var _offset := Vector3.ZERO
var _flash_t := 0.0
var _repath_t := 0.0
var _growl_t := 0.0
var _anim: AnimationPlayer = null
var _anim_state := ""
var _hit_react_t := 0.0
var _mats: Array[StandardMaterial3D] = []
var _last_pos := Vector3.ZERO
var _stuck_t := 0.0


func _ready() -> void:
	add_to_group("zombies")
	if type != null:
		speed = type.speed
		max_health = type.max_health + type.health_per_wave * float(maxi(0, wave - 1))
		damage = type.damage
		attack_interval = type.attack_interval
		body_scale = type.body_scale
		body_color = type.body_color
		score_value = type.score_value
	health = max_health
	_offset = Vector3(randf_range(-1.4, 1.4), 0.0, randf_range(-1.4, 1.4))
	_growl_t = randf_range(1.0, 6.0)
	_apply_look()


func _apply_look() -> void:
	# One model per kind from the Quaternius kit (CC0); all three share this one script.
	var model_name := "zombie_walker"
	var kind_name := "walker"
	if type != null:
		kind_name = String(type.kind)
	model_name = _model_for_kind(kind_name)

	_model = ModelKit.spawn(model_name, self)
	if _model != null:
		_model.name = "Model"
		# The kit's characters are 1.06-1.64 m tall; fit each one to the type's size.
		ModelKit.fit_to_height(_model, ModelKit.ZOMBIE_HEIGHT * body_scale)
		_anim = ModelKit.find_anim_player(_model)
		_mats = ModelKit.duplicate_materials(_model)
		ModelKit.play(_anim, ["Idle"])

	# Own copy of the capsule, sized to match the model.
	var cap := (_cs.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
	cap.radius = 0.45 * body_scale
	cap.height = 1.8 * body_scale
	_cs.shape = cap
	_cs.position = Vector3(0.0, 0.9 * body_scale, 0.0)


func _model_for_kind(kind_name: String) -> String:
	match kind_name:
		"runner":
			return "zombie_runner"
		"tank":
			return "zombie_tank"
		_:
			return "zombie_walker"


func _play_anim(state: String, speed: float = 1.0) -> void:
	if _anim == null or _anim_state == state:
		return
	_anim_state = state
	match state:
		"idle":
			ModelKit.play(_anim, ["Idle"], speed)
		"walk":
			ModelKit.play(_anim, ["Walk", "Run"], speed)
		"run":
			ModelKit.play(_anim, ["Run", "Walk"], speed)
		"attack":
			ModelKit.play(_anim, ["Run_Attack", "Idle_Attack", "Punch"], 1.0, false)
		"hit":
			ModelKit.play(_anim, ["HitReact"], 1.0, false)
		"death":
			ModelKit.play(_anim, ["Death"], 1.0, false)


func _flash_materials(amount: float) -> void:
	for m in _mats:
		m.emission_enabled = amount > 0.0
		m.emission = Color(1.0, 0.55, 0.55) * amount
		m.emission_energy_multiplier = 1.0 + amount


func _physics_process(delta: float) -> void:
	_update_flash(delta)
	if not alive:
		return
	_update_growl(delta)
	_update_anim(delta)
	_watch_stuck(delta)

	velocity.x = 0.0
	velocity.z = 0.0

	var can_chase := target != null and is_instance_valid(target)
	if can_chase and target is Player and not target.alive:
		can_chase = false

	if can_chase:
		var flat := target.global_position - global_position
		flat.y = 0.0
		var dist := flat.length()
		var reach := 1.5 * body_scale
		if dist > reach:
			# Walk the navigation path around houses, walls and crates instead of
			# straight at the player. Re-pathing is staggered so 30 zombies don't all
			# query the navigation server on the same frame.
			var dir := Vector3.ZERO
			if _agent != null:
				_repath_t -= delta
				if _repath_t <= 0.0:
					_repath_t = 0.3 + randf() * 0.25
					_agent.target_position = target.global_position
				var next := _agent.get_next_path_position()
				var to_next := next - global_position
				to_next.y = 0.0
				if to_next.length() > 0.05:
					dir = to_next.normalized()
			if dir == Vector3.ZERO and flat.length() > 0.01:
				# No path available (agent still starting up): head straight for the player.
				dir = flat.normalized()
			velocity.x = dir.x * speed
			velocity.z = dir.z * speed
			_model.rotation.y = lerp_angle(
				_model.rotation.y, atan2(dir.x, dir.z), clampf(delta * 8.0, 0.0, 1.0)
			)
		else:
			_attack(delta)

	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 24.0 * delta
	move_and_slide()


## Safety net for geometry edge cases: if a zombie has not moved for 1.5 s while it should be
## walking, snap it back onto the navigation mesh and force a fresh path.
func _watch_stuck(delta: float) -> void:
	if global_position.distance_to(_last_pos) > 0.12:
		_last_pos = global_position
		_stuck_t = 0.0
		return
	_stuck_t += delta
	if _stuck_t < 1.5:
		return
	_stuck_t = 0.0
	var map := get_world_3d().navigation_map
	var snapped := NavigationServer3D.map_get_closest_point(map, global_position)
	if snapped.distance_to(global_position) > 0.05:
		global_position = Vector3(snapped.x, global_position.y + 0.1, snapped.z)
	# Wedged in a corner: step a couple of metres towards the player, onto the mesh.
	if target != null and is_instance_valid(target):
		var towards := target.global_position - global_position
		towards.y = 0.0
		if towards.length() > 0.1:
			var ahead := NavigationServer3D.map_get_closest_point(map,
				global_position + towards.normalized() * 2.5)
			if ahead.distance_to(global_position) > 0.5:
				global_position = Vector3(ahead.x, global_position.y + 0.1, ahead.z)
		if _agent != null:
			_agent.target_position = target.global_position
	_repath_t = 0.0


func _update_anim(delta: float) -> void:
	if _hit_react_t > 0.0:
		_hit_react_t -= delta
		if _hit_react_t <= 0.0:
			_anim_state = ""
			_flash_materials(0.0)
		else:
			return
	if _attack_cd > 0.0 and _attack_cd > attack_interval * 0.45:
		_play_anim("attack")
	elif velocity.length() > 0.6:
		_play_anim("run", clampf(speed / 3.0, 0.7, 1.6))
	else:
		_play_anim("idle")


func _update_growl(delta: float) -> void:
	_growl_t -= delta
	if _growl_t > 0.0:
		return
	_growl_t = randf_range(4.0, 9.0)
	if sfx == null or target == null or not is_instance_valid(target):
		return
	if global_position.distance_to(target.global_position) > 26.0:
		return
	sfx.play("growl", -16.0, randf_range(0.85, 1.15))


func _attack(delta: float) -> void:
	_attack_cd -= delta
	if _attack_cd > 0.0:
		return
	_attack_cd = attack_interval
	_anim_state = "attack"
	ModelKit.play(_anim, ["Run_Attack", "Idle_Attack", "Punch"], 1.0, false)
	if target != null and is_instance_valid(target) and target.has_method("take_damage"):
		target.take_damage(damage)
		if sfx:
			sfx.play_3d("zomb_attack", global_position + Vector3(0.0, 1.2, 0.0), -5.0,
				randf_range(0.9, 1.1))


func take_damage(amount: float) -> void:
	if not alive:
		return
	health -= amount
	if sfx != null:
		sfx.play_3d("zomb_damage", global_position + Vector3(0.0, 1.2, 0.0), -4.0,
			randf_range(0.95, 1.1))
	_start_flash()
	_hit_react_t = 0.18
	_anim_state = "hit"
	ModelKit.play(_anim, ["HitReact"], 1.0, false)
	if health <= 0.0:
		_die()


func _start_flash() -> void:
	_flash_t = 0.09
	_flash_materials(1.0)


func _update_flash(delta: float) -> void:
	if _flash_t <= 0.0:
		return
	_flash_t -= delta
	if _flash_t <= 0.0:
		_flash_materials(0.0)


func _die() -> void:
	alive = false
	remove_from_group("zombies")
	if sfx:
		sfx.play_3d("zomb_death", global_position + Vector3(0.0, 1.0, 0.0), -2.0,
			randf_range(0.9, 1.1))
	_play_anim("death")
	DeathBurst.spawn(effects_root, global_position + Vector3(0.0, 1.0 * body_scale, 0.0),
		body_color, body_scale)
	died.emit(global_position, score_value)
	# Stop blocking the living, then let the death animation play out.
	_cs.disabled = true
	collision_layer = 0
	collision_mask = 0
	set_physics_process(false)
	var tw := create_tween()
	tw.tween_interval(1.4)
	tw.tween_callback(queue_free)
