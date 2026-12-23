extends SceneTree
## Feeds real touch events through Input.parse_input_event and checks that the left-half
## joystick never turns the camera - including the emulated mouse events Android sends for
## every touch. Run with:
##   godot --headless --path . --script res://tests/touch_input.gd --fixed-fps 60

var _main: Node = null
var _frames := 0
var _phase := 0
var _wait := 0
var _fails := 0
var _yaw := 0.0


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[touch] ok   - %s" % message)
	else:
		print("[touch] FAIL - %s" % message)
		_fails += 1


## push_input(..., true) feeds the event in viewport coordinates, which is what the touch
## controls see, and it goes through the same _input dispatch as real input.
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


func _mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	_push(e)


func _mouse_move(pos: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.relative = rel
	_push(e)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames < 8:
		return false

	var touch = _main.get("ui").touch
	var player = _main.get("player")

	match _phase:
		0:
			_check(touch.visible, "touch controls are visible while playing")
			print("[touch] controls size=%s" % str(touch.size))
			_yaw = float(_main.get("cam_yaw"))
			# Left thumb down and dragged to the right, exactly like Android would send it.
			_touch(Vector2(220.0, 520.0), true, 0)
			_phase = 1
		1:
			_drag(Vector2(280.0, 520.0), Vector2(60.0, 0.0), 0)
			_drag(Vector2(340.0, 520.0), Vector2(60.0, 0.0), 0)
			_phase = 2
			_wait = 0
		2:
			_wait += 1
			if _wait < 3:
				return false
			var mv: Vector2 = touch.move_vec
			print("[touch] joystick move_vec=%s cam_yaw %.3f -> %.3f" % [
				str(mv), _yaw, float(_main.get("cam_yaw"))])
			_check(mv.length() > 0.2, "left thumb drives the joystick")
			_check(is_equal_approx(float(_main.get("cam_yaw")), _yaw),
				"using the left joystick does not turn the camera")
			# Android also sends an emulated mouse press/drag for that same touch.
			_mouse(Vector2(340.0, 520.0), true)
			_mouse_move(Vector2(400.0, 520.0), Vector2(60.0, 0.0))
			_phase = 3
			_wait = 0
		3:
			_wait += 1
			if _wait < 3:
				return false
			print("[touch] after emulated mouse drag, cam_yaw=%.3f" % float(_main.get("cam_yaw")))
			_check(is_equal_approx(float(_main.get("cam_yaw")), _yaw),
				"emulated mouse events from the same touch are ignored")
			_mouse(Vector2(400.0, 520.0), false)
			# A second finger pressed on the left half must not turn the camera either.
			_touch(Vector2(120.0, 640.0), true, 2)
			_phase = 4
			_wait = 0
		4:
			_wait += 1
			if _wait < 3:
				return false
			_drag(Vector2(200.0, 640.0), Vector2(80.0, 0.0), 2)
			_phase = 5
			_wait = 0
		5:
			_wait += 1
			if _wait < 3:
				return false
			_check(is_equal_approx(float(_main.get("cam_yaw")), _yaw),
				"a second finger on the left half does not turn the camera")
			_touch(Vector2(120.0, 640.0), false, 2)
			_touch(Vector2(340.0, 520.0), false, 0)
			# Now a right-half drag must turn the camera.
			_touch(Vector2(1000.0, 300.0), true, 1)
			_phase = 6
			_wait = 0
		6:
			_wait += 1
			if _wait < 2:
				return false
			_drag(Vector2(1100.0, 300.0), Vector2(100.0, 0.0), 1)
			_phase = 7
			_wait = 0
		7:
			_wait += 1
			if _wait < 3:
				return false
			var yaw_now := float(_main.get("cam_yaw"))
			print("[touch] right-half drag: cam_yaw %.3f -> %.3f" % [_yaw, yaw_now])
			_check(yaw_now < _yaw - 0.1, "dragging on the right half turns the camera")
			_check(player != null and is_instance_valid(player), "player still alive and in the scene")
			_touch(Vector2(1100.0, 300.0), false, 1)
			print("[touch] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
