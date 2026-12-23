extends SceneTree
## Footing: the character must not slide. Speed ramps up and stops quickly (PUBG-like), the
## leg animation runs in step with the real speed, and strafing keeps the same tight footing.
## Run with:
##   godot --headless --path . --script res://tests/movement.gd --fixed-fps 60

var _main: Node = null
var _player: Node = null
var _frames := 0
var _fails := 0
var _phase := 0
var _wait := 0
var _speeds: Array[float] = []


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[move] ok   - %s" % message)
	else:
		print("[move] FAIL - %s" % message)
		_fails += 1


func _speed() -> float:
	return Vector2(_player.get("velocity").x, _player.get("velocity").z).length()


func _anim_speed() -> float:
	var anim: AnimationPlayer = _player.get("_anim")
	return anim.speed_scale if anim != null else 0.0


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames == 12:
		_player = _main.get("player")
		(_player as Node3D).global_position = Vector3(0.0, 0.2, 0.0)
		_main.set("cam_yaw", 0.0)
		return false
	if _player == null:
		return false

	match _phase:
		0:
			# --- acceleration: not instant ---
			if _wait == 0:
				_player.set("move_input", Vector2(0.0, -1.0))
				_speeds.clear()
			_wait += 1
			_speeds.append(_speed())
			if _wait >= 20:
				print("[move] speed ramp (first frames): %s" % str(_speeds.slice(0, 8).map(
					func(v): return snappedf(v, 0.01))))
				_check(_speeds[0] < 6.0 * 0.6, "the character does not jump to full speed")
				# the first samples are read before the physics step has run
				var first_move := 0.0
				for i in mini(4, _speeds.size()):
					first_move = maxf(first_move, _speeds[i])
				_check(first_move > 0.05, "the character starts moving straight away (%.2f m/s)" % first_move)
				_check(_speeds[_speeds.size() - 1] > 5.5, "it reaches full speed within 0.3 s")
				_check(_anim_speed() > 0.4, "the run animation is playing at speed")
				_phase = 1
				_wait = 0
		1:
			# --- stopping: quick, no slide ---
			if _wait == 0:
				_player.set("move_input", Vector2.ZERO)
				_speeds.clear()
			_wait += 1
			_speeds.append(_speed())
			if _wait >= 12:
				var stopped_at := -1
				for i in _speeds.size():
					if _speeds[i] < 0.4:
						stopped_at = i
						break
				print("[move] stop speeds: %s" % str(_speeds.map(
					func(v): return snappedf(v, 0.01))))
				_check(stopped_at >= 0 and stopped_at <= 8,
					"it stops within %d frames (no sliding)" % stopped_at)
				_phase = 2
				_wait = 0
		2:
			# --- strafing has the same tight footing ---
			if _wait == 0:
				_player.set("move_input", Vector2(1.0, 0.0))
				_speeds.clear()
			_wait += 1
			_speeds.append(_speed())
			if _wait >= 20:
				var yaw: float = (_player.get("_model") as Node3D).rotation.y
				print("[move] strafing: speed %s, model yaw %.2f, anim speed %.2f" % [
					str(snappedf(_speeds[_speeds.size() - 1], 0.01)), yaw, _anim_speed()])
				_check(_speeds[_speeds.size() - 1] > 5.5, "strafing reaches full speed")
				# legs turn into the strafe direction (up to ~40 deg) so it does not look like
				# a forward walk while sliding sideways
				_check(absf(wrapf(yaw, -PI, PI)) > 0.2 and absf(wrapf(yaw, -PI, PI)) < 0.9,
					"strafing turns the legs into the movement direction (yaw %.2f)" % yaw)
				_check(_anim_speed() > 0.4, "the legs keep moving while strafing (no skating)")
				_player.set("move_input", Vector2.ZERO)
				print("[move] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
				quit(0 if _fails == 0 else 1)
				return true
	return false
