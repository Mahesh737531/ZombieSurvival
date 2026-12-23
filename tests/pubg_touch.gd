extends SceneTree
## PUBG Mobile camera + fire button, and the over-the-shoulder framing.
##   * holding FIRE and dragging that same finger turns the camera and keeps firing, even when
##     the finger slides off the button; a second finger on the right half and the left joystick
##     all work at the same time (tracked by touch index)
##   * the camera is over the shoulder: character on the LEFT of the screen, crosshair at the
##     centre, character does not cover the crosshair
##   * SpringArm3D keeps the camera out of walls
##   * a bullet with an obstacle between the muzzle and the target hits the obstacle
## Run with:
##   godot --headless --path . --script res://tests/pubg_touch.gd --fixed-fps 60

var _main: Node = null
var _player: Node = null
var _frames := 0
var _fails := 0
var _steps: Array = []
var _step := 0
var _wait := 0
var _yaw0 := 0.0
var _zombie: Node = null
var _wall: StaticBody3D = null
var _health_before := 0.0
var _hip_min := Vector2(99999.0, 99999.0)
var _hip_max := Vector2(-99999.0, -99999.0)
var _dist_min := 999.0
var _dist_max := -999.0
var _sample := 0
var _blocked_dist := 0.0


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[touch2] ok   - %s" % message)
	else:
		print("[touch2] FAIL - %s" % message)
		_fails += 1


func _push(e: InputEvent) -> void:
	get_root().push_input(e, true)


func _touch(pos: Vector2, pressed: bool, index: int) -> void:
	var e := InputEventScreenTouch.new()
	e.position = pos
	e.pressed = pressed
	e.index = index
	_push(e)


func _drag(pos: Vector2, rel: Vector2, index: int) -> void:
	var e := InputEventScreenDrag.new()
	e.position = pos
	e.relative = rel
	e.index = index
	_push(e)


func _touch_controls() -> Node:
	var ui = _main.get("ui")
	if ui != null and ui.get("touch") != null:
		return ui.get("touch")
	return null


func _fire_center() -> Vector2:
	var tc := _touch_controls()
	if tc == null:
		return Vector2(1000.0, 600.0)
	return tc.get("fire_center")


func _cam() -> Camera3D:
	return root.get_camera_3d()


func _spawn_wall(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_layer = 1
	_main.get("world").add_child(body)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	return body


func _spawn_zombie(pos: Vector3) -> Node:
	var z = load("res://scenes/Zombie.tscn").instantiate()
	z.type = load("res://data/walker.tres")
	z.wave = 1
	z.target = _player
	z.position = pos
	_main.get("zombies_root").add_child(z)
	return z


func _build_steps() -> void:
	# ---------------- over-the-shoulder framing ----------------
	_steps.append({"wait": 30, "fn": func() -> void:
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch_angle", 0.12)})
	_steps.append({"wait": 20, "fn": func() -> void:
		var cam := _cam()
		var p: Node3D = _player
		var model: Node3D = p.get("_model")
		var fwd: Vector3 = model.global_transform.basis.z.normalized()
		var to_cam: Vector3 = cam.global_position - p.global_position
		var behind: float = Vector3(to_cam.x, 0.0, to_cam.z).dot(Vector3(fwd.x, 0.0, fwd.z))
		var dist := Vector2(to_cam.x, to_cam.z).length()
		print("[touch2] camera is %.2f m from the player, %.2f m behind (negative = behind)" % [
			dist, behind])
		_check(behind < -1.0, "the camera sits behind the character")
		_check(dist < 4.0, "the camera is close (over the shoulder, %.2f m)" % dist)

		# character on the left of the screen and not covering the crosshair
		# Use the skeleton, not the mesh AABB: the bind pose is a T-pose with the arms out, so
		# its bounding box says nothing about where the body sits on screen.
		var view := Vector2(get_root().get_visible_rect().size)
		var centre := view * 0.5
		var skel: Skeleton3D = null
		for c in model.find_children("*", "Skeleton3D", true, false):
			skel = c
			break
		var hips := Vector3.ZERO
		var head := Vector3.ZERO
		for bone_name in ["Hips", "Torso", "Head"]:
			var idx := skel.find_bone(bone_name) if skel != null else -1
			if idx < 0:
				continue
			var world: Vector3 = skel.global_transform * skel.get_bone_global_pose(idx).origin
			if bone_name == "Head":
				head = world
			elif hips == Vector3.ZERO:
				hips = world
		var hips_px := cam.unproject_position(hips)
		var head_px := cam.unproject_position(head)
		print("[touch2] body on screen: hips x=%.0f, head x=%.0f, centre x=%.0f (screen %s)" % [
			hips_px.x, head_px.x, centre.x, str(view)])
		_check(hips_px.x < centre.x - 40.0,
			"the character is on the left of the crosshair (hips %.0f px left of centre)" % [
				centre.x - hips_px.x])
		_check(head_px.x < centre.x - 20.0,
			"the character's head is left of the crosshair too")

		var spring: SpringArm3D = _main.get("spring")
		_check(spring != null and is_equal_approx(spring.spring_length, 2.8),
			"a SpringArm3D holds the camera 2.8 m out")})

	# ---------------- SpringArm3D shortens against a wall ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		# clear road first, so nothing else is behind the player during the wall test
		(_player as Node3D).global_position = Vector3(0.0, 0.2, -8.0)
		_main.set("cam_yaw", 0.0)})
	_steps.append({"wait": 12, "fn": func() -> void:
		# wall right behind the player
		var p: Node3D = _player
		var fwd: Vector3 = (p.get("_model") as Node3D).global_transform.basis.z.normalized()
		_wall = _spawn_wall(p.global_position - fwd * 1.6 + Vector3(0.0, 1.0, 0.0),
			Vector3(3.0, 3.0, 0.4))})
	_steps.append({"wait": 10, "fn": func() -> void:
		var cam := _cam()
		var p: Node3D = _player
		var dist := Vector2(cam.global_position.x - p.global_position.x,
			cam.global_position.z - p.global_position.z).length()
		var spring: SpringArm3D = _main.get("spring")
		_blocked_dist = dist
		print("[touch2] with a wall 1.6 m behind, the camera is %.2f m out (arm hit length %.2f, mask %d)" % [
			dist, spring.get_hit_length(), spring.collision_mask])
		_check(dist < 2.2, "SpringArm3D pulls the camera in front of the wall (%.2f m)" % dist)
		_wall.queue_free()
		_wall = null})
	_steps.append({"wait": 1, "fn": func() -> void:
		# the arena centre is kept clear, so the arm can extend fully here
		(_player as Node3D).global_position = Vector3(0.0, 0.2, 0.0)})
	_steps.append({"wait": 80, "fn": func() -> void:
		var cam := _cam()
		var p: Node3D = _player
		var dist := Vector2(cam.global_position.x - p.global_position.x,
			cam.global_position.z - p.global_position.z).length()
		var spring2: SpringArm3D = _main.get("spring")
		var space := (_main.get("world") as Node3D).get_world_3d().direct_space_state
		var from := spring2.global_position
		var to := from + spring2.global_transform.basis.z.normalized() * 2.8
		var q := PhysicsRayQueryParameters3D.create(from, to)
		q.collision_mask = 1
		var ray := space.intersect_ray(q)
		print("[touch2] wall removed, the camera eases back out to %.2f m (was %.2f m blocked)" % [
			dist, _blocked_dist])
		_check(dist > _blocked_dist + 0.5,
			"the camera moves back out once the wall is gone (%.2f m -> %.2f m)" % [
				_blocked_dist, dist])})

	# ---------------- the crosshair can go UP ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		_main.set("cam_pitch_angle", 0.0)
		var view := Vector2(get_root().get_visible_rect().size)
		_touch(Vector2(view.x * 0.75, view.y * 0.5), true, 5)})
	_steps.append({"wait": 3, "fn": func() -> void:
		var view := Vector2(get_root().get_visible_rect().size)
		var p := Vector2(view.x * 0.75, view.y * 0.5)
		for i in 8:
			p.y -= 60.0
			_drag(p, Vector2(0.0, -60.0), 5)})
	_steps.append({"wait": 4, "fn": func() -> void:
		var pitch := float(_main.get("cam_pitch_angle"))
		var aim: Dictionary = _player.call("crosshair_point")
		var point: Vector3 = aim["point"]
		print("[touch2] after dragging up: cam_pitch_angle=%.2f, crosshair point y=%.2f" % [
			pitch, point.y])
		_check(pitch < -0.5, "dragging up raises the crosshair (pitch %.2f)" % pitch)
		# with the camera level the ray flies out flat; raised it must climb
		_check(point.y > 2.0, "the crosshair point is above the horizon when looking up (y=%.2f)" % point.y)
		_touch(Vector2(600.0, 300.0), false, 5)
		_main.set("cam_pitch_angle", 0.15)})

	# ---------------- hold FIRE and drag with the same finger ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		_main.set("cam_yaw", 0.0)
		_yaw0 = float(_main.get("cam_yaw"))
		var fire := _fire_center()
		_touch(fire, true, 0)
		print("[touch2] finger 0 down on FIRE at %s" % str(fire))})
	_steps.append({"wait": 3, "fn": func() -> void:
		var tc := _touch_controls()
		_check(bool(tc.get("firing")), "pressing FIRE starts firing")})
	_steps.append({"wait": 1, "fn": func() -> void:
		# drag the same finger far away from the button, into the middle of the screen
		var fire := _fire_center()
		_drag(fire + Vector2(-40.0, 0.0), Vector2(-40.0, 0.0), 0)
		_drag(fire + Vector2(-80.0, 0.0), Vector2(-40.0, 0.0), 0)})
	_steps.append({"wait": 4, "fn": func() -> void:
		var tc := _touch_controls()
		var yaw := float(_main.get("cam_yaw"))
		print("[touch2] after dragging the fire finger: yaw %.3f -> %.3f, firing=%s" % [
			_yaw0, yaw, str(tc.get("firing"))])
		_check(absf(yaw - _yaw0) > 0.05, "dragging the fire finger turns the camera")
		_check(bool(tc.get("firing")), "firing continues while that finger drags")})

	# ---------------- a second finger on the right half, plus the left joystick ----------------
	_steps.append({"wait": 1, "fn": func() -> void:
		_yaw0 = float(_main.get("cam_yaw"))
		var view := Vector2(get_root().get_visible_rect().size)
		_touch(Vector2(view.x * 0.8, view.y * 0.5), true, 1)  # right half: look
		_touch(Vector2(view.x * 0.2, view.y * 0.7), true, 2)  # left half: joystick
		_drag(Vector2(view.x * 0.2, view.y * 0.6), Vector2(0.0, -60.0), 2)
		_drag(Vector2(view.x * 0.8 - 30.0, view.y * 0.5), Vector2(-30.0, 0.0), 1)})
	_steps.append({"wait": 4, "fn": func() -> void:
		var tc := _touch_controls()
		var yaw := float(_main.get("cam_yaw"))
		var mv: Vector2 = tc.get("move_vec")
		print("[touch2] three fingers: yaw %.3f -> %.3f, move_vec=%s, firing=%s" % [
			_yaw0, yaw, str(mv), str(tc.get("firing"))])
		_check(absf(yaw - _yaw0) > 0.02,
			"a second finger on the right half turns the camera while FIRE is held")
		_check(mv.length() > 0.2, "the left joystick still moves the player")
		_check(bool(tc.get("firing")), "firing is unaffected by the other two fingers")})
	_steps.append({"wait": 1, "fn": func() -> void:
		_touch(Vector2(600.0, 300.0), false, 0)
		_touch(Vector2(600.0, 300.0), false, 1)
		_touch(Vector2(200.0, 400.0), false, 2)})
	_steps.append({"wait": 3, "fn": func() -> void:
		var tc := _touch_controls()
		_check(not bool(tc.get("firing")), "releasing the fire finger stops firing")})

	# ---------------- an obstacle between the muzzle and the target stops the bullet --------
	_steps.append({"wait": 1, "fn": func() -> void:
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch_angle", 0.12)
		(_player as Node3D).global_position = Vector3(0.0, 0.2, -4.0)})
	_steps.append({"wait": 14, "fn": func() -> void:
		# zombie 10 m straight ahead, wall 5 m ahead of the player
		var p: Node3D = _player
		_zombie = _spawn_zombie(Vector3(p.global_position.x, 0.05, p.global_position.z + 10.0))
		_health_before = float(_zombie.get("health"))
		_wall = _spawn_wall(Vector3(p.global_position.x, 1.2, p.global_position.z + 5.0),
			Vector3(4.0, 2.6, 0.3))})
	_steps.append({"wait": 2, "fn": func() -> void:
		_player.call("_shoot")})
	_steps.append({"wait": 4, "fn": func() -> void:
		var health := float(_zombie.get("health"))
		print("[touch2] shot through a wall: zombie health %.0f -> %.0f" % [_health_before, health])
		_check(is_equal_approx(health, _health_before),
			"a bullet hits the wall instead of the zombie behind it")
		_wall.queue_free()
		_wall = null
		_zombie.queue_free()
		_zombie = null})


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames < 12:
		return false
	if _player == null:
		_player = _main.get("player")
		_build_steps()
		return false
	if _step >= _steps.size():
		print("[touch2] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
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
