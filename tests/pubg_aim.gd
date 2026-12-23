extends SceneTree
## PUBG-style aiming and muzzle points.
##   * the character always faces the camera, even when strafing or backing up, and never turns
##     towards a zombie on its own
##   * shots go where the crosshair at the screen centre points
##   * only a light aim assist: a zombie within 3 degrees of the crosshair is hit
##   * every gun has a Marker3D at its barrel tip, on the hand bone, and the flash, light and
##     tracer all start there; the tracer ends at the crosshair point
##   * all three guns are exercised while idle, walking and turning
## Run with:
##   godot --headless --path . --script res://tests/pubg_aim.gd --fixed-fps 60

const TOL := 0.18

var _main: Node = null
var _player: Node = null
var _zombies: Node = null
var _frames := 0
var _fails := 0
var _steps: Array = []
var _step := 0
var _wait := 0
var _target_zombie: Node = null
var _health_before := 0.0
var _gun_order: Array = []
var _gun_index := 0
var _state_index := 0
var _aim_at_fire := Vector3.ZERO
var _muzzle_at_fire := Vector3.ZERO
var _tracer_node: Node3D = null


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[aim] ok   - %s" % message)
	else:
		print("[aim] FAIL - %s" % message)
		_fails += 1


func _cam() -> Camera3D:
	return root.get_camera_3d()


func _spawn_zombie(pos: Vector3) -> Node:
	var z = load("res://scenes/Zombie.tscn").instantiate()
	z.type = load("res://data/walker.tres")
	z.wave = 1
	z.target = _player
	z.position = pos
	_zombies.add_child(z)
	return z


func _clear_zombies() -> void:
	for z in _zombies.get_children():
		z.queue_free()


func _fire() -> void:
	_player.call("_shoot")


func _last_tracer() -> Node3D:
	var found: Node3D = null
	for c in (_player.get("effects_root") as Node).get_children():
		if String(c.name).begins_with("Tracer"):
			found = c as Node3D
	return found


## Start/end of a tracer, recovered from its box mesh and transform.
func _tracer_ends(t: Node3D) -> Array:
	var length: float = (t.mesh as BoxMesh).size.z
	var dir := -t.global_transform.basis.z.normalized()
	var centre := t.global_position
	return [centre - dir * length * 0.5, centre + dir * length * 0.5]


func _aim_pitch_for(chest_y: float, distance: float) -> float:
	# in this camera rig a positive cam_pitch_angle tilts the view down
	var cam := _cam()
	if cam == null:
		return 0.0
	var drop: float = cam.global_position.y - chest_y
	return atan2(drop, maxf(distance, 1.0))


func _build_steps() -> void:
	# ---------------- facing ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		_main.set("cam_yaw", 0.0)
		_player.set("move_input", Vector2(0.0, -1.0))  # forward
		_clear_zombies()
		# a zombie right beside the player: the old code turned towards it
		_spawn_zombie((_player as Node3D).global_position + Vector3(6.0, 0.0, 0.0))})
	_steps.append({"wait": 30, "fn": func() -> void:
		var yaw: float = (_player.get("_model") as Node3D).rotation.y
		print("[aim] walking forward: model yaw=%.3f (camera 0.000)" % yaw)
		_check(absf(wrapf(yaw, -PI, PI)) < TOL, "faces the camera while walking forward")
		_check(absf(wrapf(yaw - 0.0, -PI, PI)) < 1.2, "does not turn towards the zombie beside it")})
	_steps.append({"wait": 24, "fn": func() -> void:
		_player.set("move_input", Vector2(1.0, 0.0))})  # strafe right
	_steps.append({"wait": 2, "fn": func() -> void:
		var yaw: float = (_player.get("_model") as Node3D).rotation.y
		print("[aim] strafing right: model yaw=%.3f (camera 0.000)" % yaw)
		_check(absf(wrapf(yaw, -PI, PI)) > 0.15 and absf(wrapf(yaw, -PI, PI)) < 0.95,
			"strafing turns the legs into the movement direction (yaw %.2f)" % yaw)})
	_steps.append({"wait": 30, "fn": func() -> void:
		_player.set("move_input", Vector2(0.0, 1.0))})  # backwards
	_steps.append({"wait": 2, "fn": func() -> void:
		var yaw: float = (_player.get("_model") as Node3D).rotation.y
		print("[aim] walking backwards: model yaw=%.3f (camera 0.000)" % yaw)
		_check(absf(wrapf(yaw, -PI, PI)) < TOL, "faces the camera while walking backwards")})
	_steps.append({"wait": 1, "fn": func() -> void:
		_player.set("move_input", Vector2.ZERO)
		_main.set("cam_yaw", 1.2)})  # turn the camera
	_steps.append({"wait": 6, "fn": func() -> void:
		var yaw: float = (_player.get("_model") as Node3D).rotation.y
		print("[aim] after turning the camera to 1.200: model yaw=%.3f" % yaw)
		_check(absf(wrapf(yaw - 1.2, -PI, PI)) < TOL, "turns with the camera")})

	# ---------------- the model is not rotated 180 degrees ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		var model: Node3D = _player.get("_model")
		var muzzle: Node3D = _player.get("_muzzle")
		var fwd: Vector3 = model.global_transform.basis.z.normalized()
		var ahead: float = (muzzle.global_position - (_player as Node3D).global_position).dot(fwd)
		print("[aim] muzzle is %.2f m along the model's +Z" % ahead)
		_check(ahead > 0.2, "the model faces its own +Z (not rotated 180 degrees)")})

	# ---------------- crosshair aiming ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch_angle", 0.0)
		_clear_zombies()})
	_steps.append({"wait": 25, "fn": func() -> void:
		# stand on the clear middle road so no prop can block the shot
		(_player as Node3D).global_position = Vector3(0.0, 0.2, -8.0)
		_main.set("cam_yaw", 0.0)
		# aim the camera down so the crosshair lands on a chest about 12 m ahead
		_main.set("cam_pitch_angle", _aim_pitch_for(1.0, 12.0))})
	_steps.append({"wait": 8, "fn": func() -> void:
		# the camera transform only updates on the next frame, so place the zombie after it
		var cam := _cam()
		var dir := -cam.global_transform.basis.z.normalized()
		var p: Vector3 = cam.global_position + dir * (cam.global_position.distance_to(
			(_player as Node3D).global_position) + 12.0)
		_target_zombie = _spawn_zombie(Vector3(p.x, 0.05, p.z))
		print("[aim] centre zombie at %s" % str((_target_zombie as Node3D).global_position.snapped(Vector3.ONE * 0.1)))})
	_steps.append({"wait": 20, "fn": func() -> void:
		var aim: Dictionary = _player.call("crosshair_point")
		var point: Vector3 = aim["point"]
		var zp: Vector3 = (_target_zombie as Node3D).global_position
		print("[aim] crosshair point=%s, zombie=%s, distance=%.2f" % [
			str(point.snapped(Vector3.ONE * 0.1)), str(zp.snapped(Vector3.ONE * 0.1)),
			Vector2(point.x - zp.x, point.z - zp.z).length()])
		_check(Vector2(point.x - zp.x, point.z - zp.z).length() < 1.2,
			"the crosshair ray lands on the zombie in front")
		_health_before = float(_target_zombie.get("health"))
		_fire()})
	_steps.append({"wait": 4, "fn": func() -> void:
		var health := float(_target_zombie.get("health"))
		print("[aim] zombie health %.0f -> %.0f after firing at the crosshair" % [
			_health_before, health])
		_check(health < _health_before, "firing at the crosshair damages the zombie")})

	# ---------------- aiming at the head hits the head, not the chest ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		_clear_zombies()
		(_player as Node3D).global_position = Vector3(0.0, 0.2, -8.0)
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch_angle", _aim_pitch_for(1.55, 11.0))})
	_steps.append({"wait": 8, "fn": func() -> void:
		var cam := _cam()
		var dir := -cam.global_transform.basis.z.normalized()
		var p: Vector3 = cam.global_position + dir * (cam.global_position.distance_to(
			(_player as Node3D).global_position) + 11.0)
		_target_zombie = _spawn_zombie(Vector3(p.x, 0.05, p.z))
		_health_before = float(_target_zombie.get("health"))
		var aim: Dictionary = _player.call("crosshair_point")
		print("[aim] head aim: crosshair point y=%.2f (zombie at %s)" % [
			(aim["point"] as Vector3).y,
			str((_target_zombie as Node3D).global_position.snapped(Vector3.ONE * 0.1))])
	})
	_steps.append({"wait": 4, "fn": func() -> void:
		var before := {}
		for c in (_player.get("effects_root") as Node).get_children():
			if String(c.name).begins_with("Tracer"):
				before[c.get_instance_id()] = true
		_fire()
		_tracer_node = null
		for c in (_player.get("effects_root") as Node).get_children():
			if String(c.name).begins_with("Tracer") and not before.has(c.get_instance_id()):
				_tracer_node = c as Node3D
				break})
	_steps.append({"wait": 2, "fn": func() -> void:
		var health := float(_target_zombie.get("health"))
		_check(health < _health_before, "the head shot damages the zombie")
		if _tracer_node != null:
			var ends := _tracer_ends(_tracer_node)
			var end: Vector3 = ends[1]
			print("[aim] head shot tracer ends at y=%.2f (chest would be about 1.00)" % end.y)
			_check(end.y > 1.3, "the shot lands on the head, not the chest (y=%.2f)" % end.y)})

	# ---------------- a zombie far from the crosshair is not hit ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		_clear_zombies()
		# stand on the clear middle road, facing +Z, so nothing blocks the shots
		(_player as Node3D).global_position = Vector3(0.0, 0.2, -4.0)
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch_angle", 0.0)})
	_steps.append({"wait": 4, "fn": func() -> void:
		var cam := _cam()
		var dir := -cam.global_transform.basis.z.normalized()
		var flat := Vector3(dir.x, 0.0, dir.z).normalized()
		var p: Vector3 = (_player as Node3D).global_position + flat.rotated(Vector3.UP,
			deg_to_rad(30.0)) * 12.0
		_target_zombie = _spawn_zombie(Vector3(p.x, 0.05, p.z))
		_health_before = float(_target_zombie.get("health"))
		_fire()})
	_steps.append({"wait": 4, "fn": func() -> void:
		var health := float(_target_zombie.get("health"))
		print("[aim] zombie 30 deg off the crosshair: health %.0f -> %.0f" % [_health_before, health])
		_check(is_equal_approx(health, _health_before),
			"a zombie 30 degrees off the crosshair is not hit")})

	# ---------------- Free Fire style automatic aim ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		_clear_zombies()
		(_player as Node3D).global_position = Vector3(0.0, 0.2, -8.0)
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch_angle", 0.0)})
	_steps.append({"wait": 12, "fn": func() -> void:
		# a zombie straight down the road, slightly off the crosshair
		var p: Vector3 = (_player as Node3D).global_position + Vector3(0.6, 0.0, 8.0)
		_target_zombie = _spawn_zombie(Vector3(p.x, 0.05, p.z))})
	_steps.append({"wait": 10, "fn": func() -> void:
		var wide := float(_player.get("AIM_ASSIST_FIRING_DEG"))
		var narrow := float(_player.get("AIM_ASSIST_DEG"))
		var in_group: int = (_main.get("zombies_root") as Node).get_child_count()
		print("[aim] assist cones: idle %.1f deg, firing %.1f deg, zombies spawned %d" % [
			narrow, wide, in_group])
		_check(wide > narrow, "holding the trigger widens the automatic aim cone")
		_health_before = float(_target_zombie.get("health"))
		_main.call("_on_fire_changed", true)})
	_steps.append({"wait": 60, "fn": func() -> void:
		var health := float(_target_zombie.get("health"))
		var yaw := float(_main.get("cam_yaw"))
		print("[aim] auto aim: health %.0f -> %.0f, camera yaw %.3f" % [
			_health_before, health, yaw])
		_check(health < _health_before, "the automatic aim hits the zombie it locked onto")
		_check(yaw > 0.02, "the camera is pulled towards the target while firing")
		_main.call("_on_fire_changed", false)})

	# ---------------- every gun: muzzle marker + tracer, idle / walking / turning ----------------
	_gun_order = ["pistol", "shotgun", "machinegun"]
	for gun_id in _gun_order:
		for state in ["idle", "walking", "turning"]:
			_steps.append({"wait": 1, "fn": func() -> void:
				_select_gun(gun_id)
				_clear_zombies()
				_main.set("cam_yaw", 0.0)
				_main.set("cam_pitch_angle", 0.0)
				_player.set("move_input", Vector2.ZERO)
				_state_index = ["idle", "walking", "turning"].find(state)})
			_steps.append({"wait": 12, "fn": func() -> void:
				if state == "walking":
					_player.set("move_input", Vector2(1.0, 0.0))
				elif state == "turning":
					_main.set("cam_yaw", 0.5)
			})
			_steps.append({"wait": 1, "fn": func() -> void:
				# remember the crosshair and muzzle at the moment of the shot: while turning
				# both move, so the tracer can only be compared against these
				var aim: Dictionary = _player.call("crosshair_point")
				_aim_at_fire = aim["point"]
				_muzzle_at_fire = (_player.get("_muzzle") as Node3D).global_position
				var before := {}
				for c in (_player.get("effects_root") as Node).get_children():
					if String(c.name).begins_with("Tracer"):
						before[c.get_instance_id()] = true
				_fire()
				_tracer_node = null
				for c in (_player.get("effects_root") as Node).get_children():
					if String(c.name).begins_with("Tracer") and not before.has(c.get_instance_id()):
						_tracer_node = c as Node3D
						break  # first new tracer = the centre pellet
			})
			_steps.append({"wait": 2, "fn": func() -> void:
				var muzzle: Node3D = _player.get("_muzzle")
				var aim: Dictionary = _player.call("crosshair_point")
				var aim_point: Vector3 = aim["point"]
				var tracer := _tracer_node
				_check(muzzle is Marker3D,
					"%s/%s the active muzzle is a Marker3D" % [gun_id, state])
				if tracer == null:
					_check(false, "%s/%s a tracer was spawned" % [gun_id, state])
					return
				var ends := _tracer_ends(tracer)
				var start: Vector3 = ends[0]
				var end: Vector3 = ends[1]
				var d_start := start.distance_to(_muzzle_at_fire)
				var d_end := end.distance_to(_aim_at_fire)
				var dir_tracer := (end - start).normalized()
				var dir_aim := (_aim_at_fire - start).normalized()
				var angle := rad_to_deg(dir_tracer.angle_to(dir_aim))
				var len_tracer := start.distance_to(end)
				var len_aim := start.distance_to(_aim_at_fire)
				print("[aim] %s/%s tracer start %.2f m from the muzzle, end %.2f m from the crosshair point" % [
					gun_id, state, d_start, d_end])
				print("[aim]   muzzle=%s end=%s crosshair=%s" % [
					str(_muzzle_at_fire.snapped(Vector3.ONE * 0.1)),
					str(end.snapped(Vector3.ONE * 0.1)),
					str(_aim_at_fire.snapped(Vector3.ONE * 0.1))])
				_check(d_start < 0.35, "%s/%s the tracer starts at the muzzle" % [gun_id, state])
				# the tracer must fly at the crosshair and stop at it, or at an obstacle
				# in front of it - never carry on past it
				_check(angle < 3.0,
					"%s/%s the tracer flies at the crosshair (%.1f deg off)" % [gun_id, state, angle])
				_check(len_tracer <= len_aim + 0.6,
					"%s/%s the tracer ends at the crosshair point or before it (%.1f m of %.1f m)" % [
						gun_id, state, len_tracer, len_aim])
				var flash: Node = _player.get("_flash_mesh")
				_check(flash.get_parent() == muzzle,
					"%s/%s the flash is parented to the muzzle" % [gun_id, state])
				_player.set("move_input", Vector2.ZERO)})
	# every gun has its own marker on the hand bone
	_steps.append({"wait": 2, "fn": func() -> void:
		var muzzles: Dictionary = _player.get("_muzzles")
		var hand: Node3D = _player.get("_hand")
		var ok := true
		for gun in ["Pistol", "Shotgun", "SMG"]:
			if not muzzles.has(gun):
				ok = false
			elif not (muzzles[gun] is Marker3D) or (muzzles[gun] as Node).get_parent() != hand:
				ok = false
		print("[aim] muzzle markers: %d (%s)" % [muzzles.size(), str(muzzles.keys())])
		_check(ok, "pistol, shotgun and SMG each have a Marker3D on the hand bone")})


func _select_gun(gun_id: String) -> void:
	_player.call("unlock_for_wave", 6)
	var guard := 0
	while String(_player.call("current_weapon").get("id")) != gun_id and guard < 10:
		_player.call("cycle_weapon")
		guard += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames < 12:
		return false
	if _player == null:
		_player = _main.get("player")
		_zombies = _main.get("zombies_root")
		_build_steps()
		return false
	# keep the test player alive: a dead player stops firing and the aim checks would fail
	if is_instance_valid(_player) and bool(_player.get("alive")) and float(_player.get("health")) < 100.0:
		_player.set("health", 100.0)

	if _step >= _steps.size():
		print("[aim] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
		quit(0 if _fails == 0 else 1)
		return true

	var s: Dictionary = _steps[_step]
	_wait += 1
	if _wait == 1 and s.has("fn"):
		(s["fn"] as Callable).call()
	if _wait >= int(s["wait"]):
		_step += 1
		_wait = 0
	return false
