extends SceneTree
## Running must not make the character shake or blink on screen.
## The camera rig snaps onto the player every frame, and the camera distance is smoothed, so
## while the character runs its on-screen position and the camera distance must stay steady.
## Run with:
##   godot --headless --path . --script res://tests/jitter.gd --fixed-fps 60

var _main: Node = null
var _player: Node = null
var _frames := 0
var _fails := 0
var _sampling := false
var _samples := 0
var _hip_min := Vector2(99999.0, 99999.0)
var _hip_max := Vector2(-99999.0, -99999.0)
var _dist_min := 999.0
var _dist_max := -999.0
var _yaw_min := 999.0
var _yaw_max := -999.0


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[jitter] ok   - %s" % message)
	else:
		print("[jitter] FAIL - %s" % message)
		_fails += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames == 12:
		_player = _main.get("player")
		_main.set("cam_yaw", 0.0)
		_main.set("cam_pitch_angle", 0.15)
		return false
	if _player == null:
		return false

	# let the character get up to speed, then sample for a second
	if _frames == 40:
		_player.set("move_input", Vector2(0.0, -1.0))
	if _frames == 70:
		_sampling = true
	if _sampling and _frames > 70:
		var cam: Camera3D = root.get_camera_3d()
		var model: Node3D = _player.get("_model")
		var skel: Skeleton3D = null
		for c in model.find_children("*", "Skeleton3D", true, false):
			skel = c
			break
		# measure the player's ROOT, not the animated hips: the run cycle bobs the hips, that
		# is animation, not camera shake
		var px := cam.unproject_position((_player as Node3D).global_position + Vector3(0.0, 1.0, 0.0))
		var d := Vector2(cam.global_position.x - (_player as Node3D).global_position.x,
			cam.global_position.z - (_player as Node3D).global_position.z).length()
		_hip_min = Vector2(minf(_hip_min.x, px.x), minf(_hip_min.y, px.y))
		_hip_max = Vector2(maxf(_hip_max.x, px.x), maxf(_hip_max.y, px.y))
		_dist_min = minf(_dist_min, d)
		_dist_max = maxf(_dist_max, d)
		_yaw_min = minf(_yaw_min, float(_main.get("cam_yaw")))
		_yaw_max = maxf(_yaw_max, float(_main.get("cam_yaw")))
		_samples += 1
		if _samples >= 60:
			var swing := _hip_max - _hip_min
			var dist_swing := _dist_max - _dist_min
			print("[jitter] running for %d frames: character moved %.1f x %.1f px, camera distance varied %.3f m" % [
				_samples, swing.x, swing.y, dist_swing])
			_check(swing.x < 4.0 and swing.y < 4.0,
				"the character does not shake on screen while running (%.1f px)" % maxf(swing.x, swing.y))
			_check(dist_swing < 0.06,
				"the camera distance stays steady while running (%.3f m)" % dist_swing)
			_check(absf(_yaw_max - _yaw_min) < 0.001, "the camera yaw does not wobble while running")
			_player.set("move_input", Vector2.ZERO)
			print("[jitter] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	if _frames > 200:
		print("[jitter] RESULT: FAIL (no samples)")
		quit(1)
		return true
	return false
