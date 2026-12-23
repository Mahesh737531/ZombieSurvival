extends SceneTree
## Headless checks for what a screenshot can't show:
##   * the orbit camera looks at the player and keeps them on screen
##   * joystick up walks away from the camera, joystick right walks right on screen
##   * dragging on the right half turns the camera, and movement follows the new view
##   * nothing fires unless the FIRE button (touch_fire) is held
## Run with:
##   godot --headless --path . --script res://tests/camera_check.gd --fixed-fps 60

var _main: Node = null
var _frames := 0
var _fails := 0
var _phase := 0
var _wait := 0
var _ammo0 := 0
var _z0 := 0.0
var _x0 := 0.0
var _screen0 := Vector2.ZERO


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[check] ok   - %s" % message)
	else:
		print("[check] FAIL - %s" % message)
		_fails += 1


func _screen(cam: Camera3D, p: Node3D) -> Vector2:
	return cam.unproject_position(p.global_position + Vector3(0.0, 1.0, 0.0))


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
	if _frames < 30:
		return false

	var cam: Camera3D = _main.get("camera")
	var p: Node3D = _main.get("player")
	var view := Vector2(get_root().get_visible_rect().size)

	match _phase:
		0:
			var cam_pos := cam.global_position
			var forward := -cam.global_transform.basis.z
			var to_player := (p.global_position + Vector3(0.0, 1.0, 0.0) - cam_pos).normalized()
			print("[check] camera=%s player=%s dot=%.3f" % [str(cam_pos), str(p.global_position), forward.dot(to_player)])
			_check(forward.dot(to_player) > 0.9, "camera looks at the player")
			_check(cam.is_position_in_frustum(p.global_position + Vector3(0.0, 1.0, 0.0)),
				"player is inside the view frustum")
			_check(cam_pos.z < p.global_position.z, "camera starts behind the player")
			# over-the-shoulder camera: it sits above and just behind the character, not 11 m
			# up in the air like the old orbit camera
			_check(cam_pos.y > p.global_position.y + 1.2 and cam_pos.y < p.global_position.y + 4.0,
				"camera sits at shoulder height (%.1f m up)" % (cam_pos.y - p.global_position.y))
			p.set("touch_fire", false)
			_ammo0 = int(p.get("shots_fired"))
			_phase = 1
		1:
			_check(int(p.get("shots_fired")) == _ammo0,
				"no shot without the FIRE button (shots %d -> %d)" % [
					_ammo0, int(p.get("shots_fired"))])
			_z0 = p.global_position.z
			p.set("move_input", Vector2(0.0, -1.0))
			_phase = 2
			_wait = 0
		2:
			_wait += 1
			if _wait < 20:
				return false
			_check(p.global_position.z - _z0 > 0.1,
				"joystick up walks away from the camera (dz=%.2f)" % (p.global_position.z - _z0))
			p.set("move_input", Vector2.ZERO)
			_screen0 = _screen(cam, p)
			_x0 = p.global_position.x
			_phase = 3
			_wait = 0
		3:
			_wait += 1
			if _wait == 1:
				p.set("move_input", Vector2(1.0, 0.0))
				return false
			if _wait < 20:
				return false
			var s1 := _screen(cam, p)
			print("[check] screen x %.1f -> %.1f, world x %.2f -> %.2f" % [
				_screen0.x, s1.x, _x0, p.global_position.x])
			# The camera now follows the player exactly, so the character keeps its screen
			# position and the world moves instead. What matters is the world direction:
			# with the camera looking +Z, "right" on screen is -X in the world.
			_check(p.global_position.x < _x0 - 0.5,
				"joystick right walks to the camera's right (world x %.2f -> %.2f)" % [
					_x0, p.global_position.x])
			p.set("move_input", Vector2.ZERO)
			# Turn the camera with a right-half drag, as the touch layer would.
			_main.call("_on_look_changed", Vector2(300.0, 0.0))
			_phase = 4
			_wait = 0
		4:
			_wait += 1
			if _wait < 6:
				return false
			var yaw := float(_main.get("cam_yaw"))
			print("[check] cam_yaw after right drag = %.3f" % yaw)
			_check(yaw < -0.1, "dragging right turns the view right")
			var sp := _screen(cam, p)
			print("[check] player screen pos %.1f,%.1f (viewport centre %.1f,%.1f)" % [
				sp.x, sp.y, view.x * 0.5, view.y * 0.5])
			# the character is deliberately off-centre: it sits on the LEFT of the crosshair
			_check(sp.x < view.x * 0.5 - 40.0 and sp.x > view.x * 0.05,
				"the character stays left of the crosshair (%.0f px left of centre)" % [
					view.x * 0.5 - sp.x])
			_check(cam.is_position_in_frustum(p.global_position + Vector3(0.0, 1.0, 0.0)),
				"player still on screen after turning")
			_x0 = p.global_position.x
			_z0 = p.global_position.z
			_phase = 5
			_wait = 0
		5:
			_wait += 1
			if _wait == 1:
				p.set("move_input", Vector2(0.0, -1.0))
				return false
			if _wait < 20:
				return false
			var dx := p.global_position.x - _x0
			var dz := p.global_position.z - _z0
			print("[check] after turning, joystick up moved dx=%.2f dz=%.2f" % [dx, dz])
			_check(dx < -0.5, "movement follows the new camera direction")
			p.set("move_input", Vector2.ZERO)
			_ammo0 = int(p.get("shots_fired"))
			p.set("touch_fire", true)
			_phase = 6
			_wait = 0
		6:
			_wait += 1
			if _wait < 10:
				return false
			_check(int(p.get("shots_fired")) > _ammo0,
				"holding the FIRE button shoots (shots %d -> %d)" % [
					_ammo0, int(p.get("shots_fired"))])
			p.set("touch_fire", false)
			print("[check] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
