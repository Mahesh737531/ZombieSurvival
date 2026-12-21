extends Control

var move_vector: Vector2 = Vector2.ZERO
var jump_pressed: bool = false
var sprint_held: bool = false
var fire_held: bool = false

var _joy_radius := 100.0
var _btn_radius := 55.0

var _joy_center := Vector2.ZERO
var _joy_vector := Vector2.ZERO
var _joy_finger := -1
var _jump_center := Vector2.ZERO
var _jump_finger := -1
var _sprint_center := Vector2.ZERO
var _sprint_finger := -1
var _fire_center := Vector2.ZERO
var _fire_finger := -1

var _restart_center := Vector2.ZERO
var _restart_r := 80.0
var _was_game_over := false

var _cam_finger := -1
var _cam_last := Vector2.ZERO
var _look_delta := Vector2.ZERO

var _settings_pos := Vector2.ZERO
var _settings_r := 34.0

func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("virtual_controls")
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout() -> void:
	var s: Vector2 = get_viewport().size
	_joy_radius = clampf(s.y * 0.11, 70.0, 130.0)
	_btn_radius = clampf(s.y * 0.065, 42.0, 64.0)
	_jump_center = Vector2(s.x - _btn_radius - 28.0, s.y - _btn_radius - 28.0)
	_sprint_center = Vector2(s.x - 3.0 * _btn_radius - 56.0, s.y - _btn_radius - 28.0)
	_fire_center = Vector2(s.x - _btn_radius - 28.0, s.y - 3.0 * _btn_radius - 78.0)
	_restart_center = Vector2(s.x * 0.5, s.y * 0.58)
	_restart_r = clampf(s.y * 0.09, 60.0, 95.0)
	_settings_pos = Vector2(s.x - 46.0, 46.0)
	queue_redraw()

func consume_look() -> Vector2:
	var d := _look_delta
	_look_delta = Vector2.ZERO
	return d

func _settings_open() -> bool:
	var sp := get_tree().get_first_node_in_group("settings_panel")
	return sp != null and bool(sp.call("is_open"))

func _is_game_over() -> bool:
	var hud_node := get_tree().get_first_node_in_group("hud")
	return hud_node != null and bool(hud_node.call("is_game_over"))

func _input(event: InputEvent) -> void:
	if _settings_open():
		return
	if event is InputEventScreenTouch:
		_handle_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_drag((event as InputEventScreenDrag).index, (event as InputEventScreenDrag).position)
	elif event is InputEventMouseButton:
		var m: InputEventMouseButton = event
		if m.button_index == MOUSE_BUTTON_LEFT:
			if m.pressed:
				_start_pointer(-2, m.position)
			else:
				_end_pointer(-2)
	elif event is InputEventMouseMotion:
		if (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT != 0:
			_handle_drag(-2, (event as InputEventMouseMotion).position)

func _handle_touch(t: InputEventScreenTouch) -> void:
	if t.pressed:
		_start_pointer(t.index, t.position)
	else:
		_end_pointer(t.index)

func _start_pointer(idx: int, pos: Vector2) -> void:
	if _is_game_over():
		if _near(pos, _restart_center, _restart_r):
			get_tree().reload_current_scene()
		return
	var half: float = get_viewport().size.x * 0.5
	if _near(pos, _settings_pos, _settings_r * 1.2):
		_joy_finger = -1
		_joy_vector = Vector2.ZERO
		_cam_finger = -1
		var sp := get_tree().get_first_node_in_group("settings_panel")
		if sp != null:
			sp.call("open_panel")
		return
	if _near(pos, _jump_center, _btn_radius * 1.2) and _jump_finger == -1:
		_jump_finger = idx
	elif _near(pos, _sprint_center, _btn_radius * 1.2) and _sprint_finger == -1:
		_sprint_finger = idx
	elif _near(pos, _fire_center, _btn_radius * 1.2) and _fire_finger == -1:
		_fire_finger = idx
	elif pos.x < half and _joy_finger == -1:
		_joy_finger = idx
		_joy_center = pos
		_joy_vector = Vector2.ZERO
	elif pos.x >= half and _cam_finger == -1:
		_cam_finger = idx
		_cam_last = pos
	queue_redraw()

func _handle_drag(idx: int, pos: Vector2) -> void:
	if idx == _joy_finger:
		_joy_vector = (pos - _joy_center).limit_length(_joy_radius) / _joy_radius
		queue_redraw()
	elif idx == _cam_finger:
		_look_delta += pos - _cam_last
		_cam_last = pos

func _end_pointer(idx: int) -> void:
	if idx == _joy_finger:
		_joy_finger = -1
		_joy_vector = Vector2.ZERO
	if idx == _jump_finger:
		_jump_finger = -1
	if idx == _sprint_finger:
		_sprint_finger = -1
	if idx == _fire_finger:
		_fire_finger = -1
	if idx == _cam_finger:
		_cam_finger = -1
	queue_redraw()

func _process(_delta: float) -> void:
	var go := _is_game_over()
	if go != _was_game_over:
		_was_game_over = go
		queue_redraw()

	var v := _joy_vector
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		v.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		v.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		v.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		v.y += 1.0
	move_vector = v.limit_length(1.0)
	jump_pressed = _jump_finger != -1 or Input.is_key_pressed(KEY_SPACE)
	sprint_held = _sprint_finger != -1 or Input.is_key_pressed(KEY_SHIFT)
	fire_held = _fire_finger != -1 or Input.is_key_pressed(KEY_F)

func _near(p: Vector2, c: Vector2, r: float) -> bool:
	return p.distance_to(c) <= r

func _draw() -> void:
	var font := ThemeDB.fallback_font

	if _is_game_over():
		draw_circle(_restart_center, _restart_r, Color(0.85, 0.15, 0.15, 0.95))
		draw_arc(_restart_center, _restart_r, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.8), 3.0)
		if font != null:
			draw_string(font, _restart_center + Vector2(-_restart_r, 10.0), "RESTART",
				HORIZONTAL_ALIGNMENT_CENTER, _restart_r * 2.0, 30, Color.WHITE)
		return

	draw_circle(_settings_pos, _settings_r, Color(0.20, 0.22, 0.30, 0.85))
	draw_arc(_settings_pos, _settings_r, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.6), 2.0)

	# Left half: dynamic joystick, appears wherever the finger went down.
	if _joy_finger != -1 or _joy_vector != Vector2.ZERO:
		draw_circle(_joy_center, _joy_radius, Color(0.05, 0.05, 0.05, 0.30))
		draw_arc(_joy_center, _joy_radius, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.55), 3.0)
		draw_circle(_joy_center + _joy_vector * _joy_radius, _joy_radius * 0.35,
			Color(0.30, 0.80, 1.0, 0.80))

	var jump_col := Color(0.20, 0.90, 0.40, 0.85) if _jump_finger != -1 else Color(0.10, 0.50, 0.22, 0.60)
	var sprint_col := Color(1.0, 0.75, 0.20, 0.85) if _sprint_finger != -1 else Color(0.50, 0.38, 0.10, 0.60)
	var fire_col := Color(1.0, 0.30, 0.18, 0.95) if _fire_finger != -1 else Color(0.60, 0.13, 0.10, 0.70)
	draw_circle(_jump_center, _btn_radius, jump_col)
	draw_arc(_jump_center, _btn_radius, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.7), 3.0)
	draw_circle(_sprint_center, _btn_radius, sprint_col)
	draw_arc(_sprint_center, _btn_radius, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.7), 3.0)
	draw_circle(_fire_center, _btn_radius, fire_col)
	draw_arc(_fire_center, _btn_radius, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.7), 3.0)

	if font != null:
		draw_string(font, _jump_center + Vector2(-100.0, 8.0), "JUMP",
			HORIZONTAL_ALIGNMENT_CENTER, 200.0, 24, Color.WHITE)
		draw_string(font, _sprint_center + Vector2(-100.0, 8.0), "SPRINT",
			HORIZONTAL_ALIGNMENT_CENTER, 200.0, 22, Color.WHITE)
		draw_string(font, _fire_center + Vector2(-100.0, 8.0), "FIRE",
			HORIZONTAL_ALIGNMENT_CENTER, 200.0, 26, Color.WHITE)
		draw_string(font, _settings_pos + Vector2(-30.0, 8.0), "SET",
			HORIZONTAL_ALIGNMENT_CENTER, 60.0, 20, Color.WHITE)
