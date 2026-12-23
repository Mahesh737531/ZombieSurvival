class_name Player
extends CharacterBody3D
## Player: joystick movement, auto-aim, and a small weapon system (Resource stats).

signal health_changed(current: float, max_health: float)
signal weapon_changed(display_name: String, ammo: int, infinite: bool)
signal died

const MAX_HEALTH := 100.0
const SPEED := 6.0
# PUBG-like footing: the character ramps up and stops quickly instead of sliding on ice.
const ACCEL := 42.0
const DECEL := 65.0
const AIM_RANGE := 34.0
# Light aim assist only: a zombie must be within this angle of the crosshair line (and this
# range) to snap the shot onto it. Everything else is straight crosshair aiming.
const AIM_ASSIST_DEG := 3.0
# Free Fire style: while the fire button is held the assist grabs anything close to the
# crosshair, not just what is exactly under it.
const AIM_ASSIST_FIRING_DEG := 12.0
const AIM_ASSIST_RANGE := 40.0
const ARENA := 25.0

const W_PISTOL := preload("res://data/pistol.tres")
const W_SHOTGUN := preload("res://data/shotgun.tres")
const W_MACHINEGUN := preload("res://data/machinegun.tres")
const ALL_WEAPONS := [W_PISTOL, W_SHOTGUN, W_MACHINEGUN]

var health := MAX_HEALTH
var alive := true
var move_input := Vector2.ZERO
var touch_fire := false
var cam_yaw := 0.0
var sfx: Sfx = null
var effects_root: Node3D = null

var weapons: Array[Weapon] = []
var weapon_index := 0
var ammo_pools := {}
var ammo := 0
var shots_fired := 0

var _fire_cd := 0.0
var _step_t := 0.0
var _is_touch_device := false
var _model: Node3D
var _muzzle: Node3D
var _flash: OmniLight3D
var _flash_mesh: MeshInstance3D
var _flash_mesh_mat: StandardMaterial3D
var _flash_mesh_t := 0.0
var _anim: AnimationPlayer = null
var _hand: Node3D = null
var _weapon_meshes := {}
var _weapon_tips := {}
var _muzzles := {}
var _strafe_yaw := 0.0
## Set by Main: used to pick stone footsteps on the roads and sand ones on the grass.
var village: Node = null
var _tracer_warm: MeshInstance3D = null
var _anim_state := ""
var _hit_react_t := 0.0


func _ready() -> void:
	add_to_group("player")
	_is_touch_device = DisplayServer.is_touchscreen_available()
	collision_layer = 1
	collision_mask = 3  # layer 1 (world) + layer 2 (low props)

	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0.0, 0.9, 0.0)
	add_child(cs)

	_build_model()

	weapons = [W_PISTOL]
	for w in ALL_WEAPONS:
		ammo_pools[w.id] = w.start_ammo
	weapon_index = 0
	_sync_weapon()
	health_changed.emit(health, MAX_HEALTH)


func _build_model() -> void:
	# Quaternius character (CC0): skinned, animated, and it carries all ten kit weapons on
	# its hand bone, so switching guns is a visibility toggle - no separate gun models.
	_model = ModelKit.spawn("player", self)
	if _model == null:
		push_error("Player model missing: assets/models/Characters_Sam.gltf")
		return
	_model.name = "Model"
	ModelKit.fit_to_height(_model, ModelKit.PLAYER_HEIGHT)
	_anim = ModelKit.find_anim_player(_model)

	# Hide every weapon the character carries; _sync_weapon() shows the one in hand.
	for m in ModelKit.meshes_in(_model):
		var n := String(m.name)
		if n in ["Pistol", "Shotgun", "SMG", "Rifle", "Knife", "Axe", "Spear", "Guitar",
				"WoodenBat_Barbed", "WoodenBat_Saw"]:
			_weapon_meshes[n] = m
			m.visible = false

	# The kit skins its own guns onto the LEFT hand; that is the hand we use (as it ships).
	_hand = ModelKit.find_node_named(_model, "Middle1_L")
	if _hand == null:
		_hand = _model

	# One Marker3D at the barrel tip of every gun, parented to the hand bone so it follows the
	# hand animation. The tip is found from the gun's own vertices (see _barrel_tip).
	_weapon_tips.clear()
	_muzzles.clear()
	for gun_name in _weapon_meshes:
		var gun_mesh: MeshInstance3D = _weapon_meshes[gun_name]
		var tip := _barrel_tip(gun_mesh)
		_weapon_tips[gun_name] = tip
		var marker := Marker3D.new()
		marker.name = "Muzzle_%s" % gun_name
		marker.position = tip
		_hand.add_child(marker)
		_muzzles[gun_name] = marker
	_muzzle = _muzzles.get("Pistol", null)
	if _muzzle == null:
		_muzzle = Marker3D.new()
		_muzzle.name = "Muzzle"
		_hand.add_child(_muzzle)

	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.85, 0.45)
	_flash.omni_range = 6.0
	_flash.light_energy = 0.0
	_muzzle.add_child(_flash)

	_flash_mesh = MeshInstance3D.new()
	_flash_mesh.name = "MuzzleFlash"
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	_flash_mesh.mesh = sm
	_flash_mesh_mat = StandardMaterial3D.new()
	_flash_mesh_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mesh_mat.albedo_color = Color(1.0, 0.9, 0.5)
	_flash_mesh.material_override = _flash_mesh_mat
	_flash_mesh.visible = false
	_muzzle.add_child(_flash_mesh)

	ModelKit.play(_anim, ["Idle_Gun", "Idle"])
	_warm_shot_resources()


## Barrel tip of a gun, in hand-bone space, taken from the gun's own vertices: the barrel runs
## along the gun's longest axis and the muzzle is the THIN end of it (the grip/stock end is
## bulky). Using the mesh AABB instead put the flash beside the gun.
func _barrel_tip(gun: MeshInstance3D, parent_xform: Transform3D = Transform3D()) -> Vector3:
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var verts := PackedVector3Array()
	if gun.mesh == null:
		return Vector3(0.0, -0.4, 0.0)
	for s in gun.mesh.get_surface_count():
		var arr := gun.mesh.surface_get_arrays(s)
		if arr.is_empty():
			continue
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for v in vs:
			var w: Vector3 = parent_xform * gun.transform * v
			verts.append(w)
			lo = Vector3(minf(lo.x, w.x), minf(lo.y, w.y), minf(lo.z, w.z))
			hi = Vector3(maxf(hi.x, w.x), maxf(hi.y, w.y), maxf(hi.z, w.z))
	if verts.is_empty():
		return Vector3(0.0, -0.4, 0.0)

	var size := hi - lo
	var axis := 0
	if size.y > size[axis]:
		axis = 1
	if size.z > size[axis]:
		axis = 2
	var o1 := (axis + 1) % 3
	var o2 := (axis + 2) % 3
	var slab := size[axis] * 0.2
	var lo_ext := 0.0
	var hi_ext := 0.0
	for v in verts:
		var ext := Vector2(v[o1], v[o2]).length()
		if v[axis] <= lo[axis] + slab:
			lo_ext = maxf(lo_ext, ext)
		if v[axis] >= hi[axis] - slab:
			hi_ext = maxf(hi_ext, ext)
	var muzzle_at_low := lo_ext <= hi_ext
	var tip := (lo + hi) * 0.5
	tip[axis] = lo[axis] - 0.03 if muzzle_at_low else hi[axis] + 0.03
	return tip


## Keeps the flash mesh and its light on whichever gun is in hand.
func _attach_flash_to_muzzle() -> void:
	if _muzzle == null:
		return
	if _flash != null and _flash.get_parent() != _muzzle:
		_flash.reparent(_muzzle, false)
		_flash.position = Vector3.ZERO
	if _flash_mesh != null and _flash_mesh.get_parent() != _muzzle:
		_flash_mesh.reparent(_muzzle, false)
		_flash_mesh.position = Vector3.ZERO


## Builds one tracer at startup (hidden) so its mesh and unshaded material - and therefore its
## shader - exist before the first shot, which is what made that shot hitch.
func _warm_shot_resources() -> void:
	if effects_root == null or not is_instance_valid(effects_root):
		return
	_tracer_warm = MeshInstance3D.new()
	_tracer_warm.name = "TracerWarm"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, 1.0)
	_tracer_warm.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 1, 1)
	m.emission_enabled = true
	m.emission = Color(1, 1, 1)
	_tracer_warm.material_override = m
	_tracer_warm.visible = false
	effects_root.add_child(_tracer_warm)


func _play_anim(state: String, speed: float = 1.0) -> void:
	if _anim == null:
		return
	if _anim_state == state:
		_anim.speed_scale = speed  # same clip, but follow the real speed
		return
	_anim_state = state
	match state:
		"idle":
			ModelKit.play(_anim, ["Idle_Gun", "Idle"], speed)
		"walk":
			ModelKit.play(_anim, ["Walk_Gun", "Walk"], speed)
		"run":
			ModelKit.play(_anim, ["Run_Gun", "Run"], speed)
		"strafe":
			ModelKit.play(_anim, ["Walk_Gun", "Walk"], speed)
		"back":
			ModelKit.play(_anim, ["Walk_Gun", "Walk"], -speed)
		"hit":
			ModelKit.play(_anim, ["HitReact", "Idle_Gun"], 1.0, false)
		"death":
			ModelKit.play(_anim, ["Death"], 1.0, false)


func _show_weapon_model(weapon_id: String) -> void:
	var wanted := {"pistol": "Pistol", "shotgun": "Shotgun", "machinegun": "SMG"}
	var target: String = wanted.get(weapon_id, "Pistol")
	for n in _weapon_meshes:
		(_weapon_meshes[n] as MeshInstance3D).visible = (n == target)
	_attach_flash_to_muzzle()
	if sfx:
		sfx.play("gun_reload", -10.0)  # fresh magazine click on every switch


func current_weapon() -> Weapon:
	if weapons.is_empty():
		return W_PISTOL
	return weapons[clampi(weapon_index, 0, weapons.size() - 1)]


func _sync_weapon() -> void:
	var w := current_weapon()
	ammo = 0 if w.infinite_ammo else int(ammo_pools.get(w.id, 0))
	_show_weapon_model(w.id)
	weapon_changed.emit(w.display_name, ammo, w.infinite_ammo)


func cycle_weapon() -> void:
	if weapons.size() <= 1:
		return
	weapon_index = (weapon_index + 1) % weapons.size()
	_sync_weapon()
	if sfx:
		sfx.play("pickup", -12.0, 1.35)


## Adds every weapon whose unlock_wave has been reached. Returns the newest name, or "".
func unlock_for_wave(wave_number: int) -> String:
	var unlocked := ""
	for w in ALL_WEAPONS:
		if w.unlock_wave <= wave_number and not weapons.has(w):
			weapons.append(w)
			unlocked = w.display_name
			if sfx:
				sfx.play("pickup", -6.0, 0.8)
	if unlocked != "":
		_sync_weapon()
	return unlocked


## Fills every limited gun at once. Returns how much ammo was added in total.
func add_ammo_pickup() -> int:
	var gained := 0
	for w in weapons:
		if w.infinite_ammo:
			continue
		var current: int = int(ammo_pools.get(w.id, 0))
		var target := mini(w.max_ammo, current + w.ammo_per_pickup)
		gained += target - current
		ammo_pools[w.id] = target
	_sync_weapon()
	return gained


# ---------------------------------------------------------------- movement

func _physics_process(delta: float) -> void:
	if not alive:
		return

	var mi := move_input
	var kb := Input.get_vector("ui_left", "ui_right", "ui_down", "ui_up")
	if kb.length() > 0.05:
		mi = kb
	if mi.length() > 1.0:
		mi = mi.normalized()

	# Movement is relative to where the camera looks: joystick up walks away from the
	# camera, joystick right walks to the right of the screen.
	var fwd := Vector3(sin(cam_yaw), 0.0, cos(cam_yaw))
	var right := Vector3(-cos(cam_yaw), 0.0, sin(cam_yaw))
	var dir := fwd * (-mi.y) + right * mi.x
	if dir.length() > 1.0:
		dir = dir.normalized()
	var target_vel := dir * SPEED
	var rate := ACCEL if dir.length() > 0.05 else DECEL
	var flat := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_vel, rate * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 24.0 * delta
	move_and_slide()

	# Keep the player inside the arena without touching the transform every frame:
	# writing global_position on a CharacterBody3D invalidates the motion state that
	# move_and_slide() uses, which makes the body jump onto distant colliders.
	var pos := global_position
	if absf(pos.x) > ARENA or absf(pos.z) > ARENA:
		global_position = Vector3(clampf(pos.x, -ARENA, ARENA), pos.y, clampf(pos.z, -ARENA, ARENA))

	_update_flash(delta)
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	_update_footsteps(delta, ground_speed / SPEED)
	_update_anim(ground_speed, delta)
	_fire_cd -= delta
	# On a touchscreen, Android turns every touch into an emulated mouse button press,
	# so the mouse/keyboard fallback must only apply on a machine without a touchscreen.
	# On a phone the only thing that fires is the on-screen FIRE button.
	var firing := touch_fire
	if not _is_touch_device:
		firing = firing or Input.is_key_pressed(KEY_SPACE) \
			or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if firing and _fire_cd <= 0.0:
		_shoot()

	_update_aim(delta)


func _update_anim(speed: float, delta: float) -> void:
	if _hit_react_t > 0.0:
		_hit_react_t -= delta
		if _hit_react_t <= 0.0:
			_anim_state = ""
		else:
			return
	# The legs run in step with how fast the character is actually moving, so it never looks
	# like it is skating across the ground.
	var ratio := clampf(speed / SPEED, 0.0, 1.4)
	if speed > 0.35:
		# The kit has no strafe or backward clips, so those reuse the walk cycle: strafing
		# plays it forward, backing up plays it reversed.
		var forward := Vector3(sin(cam_yaw), 0.0, cos(cam_yaw))
		var v := Vector3(velocity.x, 0.0, velocity.z)
		var dot := v.normalized().dot(forward) if v.length() > 0.1 else 1.0
		var clip_speed := clampf(ratio, 0.45, 1.35)
		if dot < -0.35:
			_play_anim("back", -clip_speed)
		elif absf(dot) < 0.55:
			_play_anim("strafe", clip_speed)
		else:
			_play_anim("run", clip_speed)
	else:
		_play_anim("idle")


func _update_footsteps(delta: float, moving: float) -> void:
	if sfx == null:
		return
	if moving > 0.15 and is_on_floor():
		_step_t -= delta
		if _step_t <= 0.0:
			_step_t = 0.42
			var on_road: bool = village != null and bool(village.call("is_on_road", global_position))
			var bank := "foot_stone_%d" if on_road else "foot_sand_%d"
			sfx.play(bank % randi_range(1, 6), -10.0, randf_range(0.94, 1.06))
	else:
		_step_t = 0.0


## PUBG-style: the body always faces where the camera looks. It never turns towards a zombie,
## so strafing and backing up keep the character facing forward.
func _update_aim(_delta: float) -> void:
	if _model == null:
		return
	# Strafing turns the legs towards the movement direction (up to 40 degrees) instead of
	# playing a forward walk while sliding sideways, which is what made it look like ice.
	var lateral := 0.0
	var v := Vector3(velocity.x, 0.0, velocity.z)
	if v.length() > 0.4:
		var right := Vector3(-cos(cam_yaw), 0.0, sin(cam_yaw))
		lateral = clampf(v.normalized().dot(right), -1.0, 1.0)
	_strafe_yaw = lerpf(_strafe_yaw, -lateral * 0.70, 0.25)
	_model.rotation.y = wrapf(cam_yaw + _strafe_yaw, -PI, PI)


func nearest_zombie() -> Node3D:
	var best: Node3D = null
	var best_d := AIM_RANGE * AIM_RANGE
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == null or not is_instance_valid(z):
			continue
		if z is Zombie and not z.alive:
			continue
		var d: float = global_position.distance_squared_to(z.global_position)
		if d < best_d:
			best_d = d
			best = z
	return best


# ---------------------------------------------------------------- aiming

## Where the crosshair at the centre of the screen points: a ray from the camera through the
## screen centre, plus a light aim assist for a zombie very close to that line.
func crosshair_point() -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	var fallback := _muzzle.global_position + Vector3(sin(cam_yaw), 0.0, cos(cam_yaw)) * 40.0
	if cam == null:
		return {"point": fallback, "zombie": null}

	var from := cam.global_position
	var dir := -cam.global_transform.basis.z.normalized()
	var space := get_world_3d().direct_space_state
	var point := from + dir * 200.0
	var zombie: Node3D = null
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0)
		q.exclude = [get_rid()]
		q.collide_with_bodies = true
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			point = hit.position
			zombie = _zombie_from_collider(hit.collider)

	if zombie == null:
		# nothing under the crosshair: a light assist may snap onto a zombie right next to it
		var assisted := _aim_assist(from, dir)
		if assisted != null:
			zombie = assisted
			point = assisted.global_position + Vector3(0.0, 1.0, 0.0)
	return {"point": point, "zombie": zombie}


## A zombie counts for the aim assist only when it is within AIM_ASSIST_DEG of the crosshair
## line, i.e. right under the reticle.
func is_firing() -> bool:
	if touch_fire:
		return true
	if _is_touch_device:
		return false
	return Input.is_key_pressed(KEY_SPACE) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _aim_assist(from: Vector3, dir: Vector3) -> Node3D:
	var best: Node3D = null
	# a held trigger widens the cone, like Free Fire's automatic aim
	var cone := AIM_ASSIST_FIRING_DEG if is_firing() else AIM_ASSIST_DEG
	var best_angle := deg_to_rad(cone)
	for z in get_tree().get_nodes_in_group("zombies"):
		if z == null or not is_instance_valid(z):
			continue
		if z is Zombie and not z.alive:
			continue
		var to: Vector3 = (z as Node3D).global_position + Vector3(0.0, 1.0, 0.0) - from
		var dist := to.length()
		if dist < 0.5 or dist > AIM_ASSIST_RANGE:
			continue
		var angle := dir.angle_to(to.normalized())
		if angle < best_angle:
			best_angle = angle
			best = z
	return best


func _zombie_from_collider(collider: Object) -> Node3D:
	var node := collider as Node
	while node != null:
		if node.is_in_group("zombies"):
			return node as Node3D
		node = node.get_parent()
	return null


# ---------------------------------------------------------------- shooting

func _shoot() -> void:
	var w := current_weapon()
	_fire_cd = w.fire_rate

	if not w.infinite_ammo:
		if int(ammo_pools.get(w.id, 0)) <= 0:
			if sfx:
				sfx.play("empty", -6.0)
				sfx.play("gun_reload", -9.0)
			return
		ammo_pools[w.id] = int(ammo_pools[w.id]) - 1

	shots_fired += 1
	_sync_weapon()
	if sfx:
		sfx.play(w.sound, -3.0, randf_range(0.95, 1.05))
	_show_muzzle_flash(w)

	var aim := crosshair_point()
	var from: Vector3 = _muzzle.global_position
	var aim_point: Vector3 = aim["point"]
	var assisted: Node3D = aim["zombie"]
	for i in w.pellets:
		var dir := _pellet_dir(w, from, aim_point, i)
		_fire_pellet(w, from, dir)


## The first pellet always flies exactly at the crosshair; extra pellets spread around it.
func _pellet_dir(w: Weapon, from: Vector3, aim_point: Vector3, index: int = 0) -> Vector3:
	var base := aim_point - from
	if base.length() < 0.01:
		base = Vector3(sin(cam_yaw), 0.0, cos(cam_yaw))
	base = base.normalized()
	if index == 0 or w.spread_deg <= 0.0 or w.pellets <= 1:
		return base
	var up := Vector3.UP
	var right := base.cross(up)
	if right.length() < 0.01:
		right = Vector3.RIGHT
	right = right.normalized()
	var real_up := right.cross(base).normalized()
	var cone := deg_to_rad(w.spread_deg) * 0.5
	var ang := randf() * TAU
	var radius := sqrt(randf()) * cone
	return (base + right * cos(ang) * radius + real_up * sin(ang) * radius).normalized()


func _fire_pellet(w: Weapon, from: Vector3, dir: Vector3, forced: Node3D = null) -> void:
	var to := from + dir * w.weapon_range
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	q.collide_with_areas = false
	q.collide_with_bodies = true
	var hit := space.intersect_ray(q)
	var victim: Node3D = null
	if not hit.is_empty():
		to = hit.position
		victim = _zombie_from_collider(hit.collider)
	# Light aim assist only when the ray did NOT already hit the zombie: a real hit keeps its
	# own point, so aiming at the head hits the head instead of being pulled to the chest.
	if victim == null and forced != null and is_instance_valid(forced):
		var chest: Vector3 = forced.global_position + Vector3(0.0, 1.0, 0.0)
		if from.distance_to(chest) <= from.distance_to(to) + 0.6:
			to = chest
			victim = forced
	if victim != null and victim.has_method("take_damage"):
		var damage := w.damage
		if w.falloff_end > w.falloff_start:
			var dist := from.distance_to(to)
			if dist > w.falloff_start:
				var t := clampf((dist - w.falloff_start) / (w.falloff_end - w.falloff_start), 0.0, 1.0)
				damage = lerpf(w.damage, w.damage * w.falloff_min, t)
		victim.take_damage(damage)
	_spawn_tracer(from, to, w.muzzle_color)


func _show_muzzle_flash(w: Weapon) -> void:
	if _flash != null:
		_flash.light_color = w.muzzle_color
		_flash.light_energy = w.muzzle_energy
	if _flash_mesh != null:
		_flash_mesh.visible = true
		_flash_mesh.scale = Vector3.ONE * w.muzzle_size
		_flash_mesh_mat.albedo_color = w.muzzle_color
	_flash_mesh_t = 0.05


func _update_flash(delta: float) -> void:
	if _flash_mesh_t <= 0.0:
		return
	_flash_mesh_t -= delta
	if _flash_mesh_t <= 0.0:
		if _flash != null:
			_flash.light_energy = 0.0
		if _flash_mesh != null:
			_flash_mesh.visible = false


func _spawn_tracer(from: Vector3, to: Vector3, color: Color) -> void:
	if effects_root == null or not is_instance_valid(effects_root):
		return
	var dist := from.distance_to(to)
	if dist < 0.2:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Tracer"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.05, dist)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	mi.material_override = m
	effects_root.add_child(mi)
	mi.global_position = from.lerp(to, 0.5)
	mi.look_at(to, Vector3.UP)
	get_tree().create_timer(0.1).timeout.connect(mi.queue_free)


# ---------------------------------------------------------------- health

func take_damage(amount: float) -> void:
	if not alive:
		return
	health = maxf(0.0, health - amount)
	health_changed.emit(health, MAX_HEALTH)
	if sfx:
		sfx.play("hurt", -4.0, randf_range(0.95, 1.05))
	if health <= 0.0:
		alive = false
		velocity = Vector3.ZERO
		_play_anim("death")
		died.emit()
	else:
		_hit_react_t = 0.35
		_anim_state = "hit"
		ModelKit.play(_anim, ["HitReact"], 1.0, false)


func add_health(amount: float) -> void:
	health = minf(MAX_HEALTH, health + amount)
	health_changed.emit(health, MAX_HEALTH)
