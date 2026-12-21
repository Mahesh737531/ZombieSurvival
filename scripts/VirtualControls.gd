extends Control

var move_vector: Vector2 = Vector2.ZERO
var jump_pressed: bool = false
var sprint_held: bool = false

var _joy_center := Vector2.ZERO
var _joy_radius := 100.0
var _jump_center := Vector2.ZERO
var _sprint_center := Vector2.ZERO
var _btn_radius := 60.0

var _joy_vector := Vector2.ZERO
var _joy_finger := -1
var _jump_finger := -1
var _sprint_finger := -1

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
	_joy_center = Vector2(_joy_radius + 40.0, s.y - _joy_radius - 40.0)
	_btn_radius = clampf(s.y * 0.075, 45.0, 78.0)
	_jump_center = Vector2(s.x - _btn_radius - 36.0, s.y - _btn_radius - 36.0)
	_sprint_center = Vector2(s.x - _btn_radius - 36.0, s.y - 3.0 * _btn_radius - 72.0)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if t.pressed:
			if _near(t.position, _joy_center, _joy_radius * 1.8) and _joy_finger == -1:
				_joy_finger = t.index
				_update_joy(t.position)
			elif _near(t.position, _jump_center, _btn_radius * 1.25) and _jump_finger == -1:
				_jump_finger = t.index
			elif _near(t.position, _sprint_center, _btn_radius * 1.25) and _sprint_finger == -1:
				_sprint_finger = t.index
		else:
			if t.index == _joy_finger:
				_joy_finger = -1
				_joy_vector = Vector2.ZERO
			if t.index == _jump_finger:
				_jump_finger = -1
			if t.index == _sprint_finger:
				_sprint_finger = -1
		queue_redraw()
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event
		if d.index == _joy_finger:
			_update_joy(d.position)
	elif event is InputEventMouseButton:
		var m: InputEventMouseButton = event
		if m.button_index == MOUSE_BUTTON_LEFT:
			if m.pressed:
				if _near(m.position, _joy_center, _joy_radius * 1.8) and _joy_finger == -1:
					_joy_finger = -2
					_update_joy(m.position)
				elif _near(m.position, _jump_center, _btn_radius * 1.25) and _jump_finger == -1:
					_jump_finger = -2
				elif _near(m.position, _sprint_center, _btn_radius * 1.25) and _sprint_finger == -1:
					_sprint_finger = -2
			else:
				if _joy_finger == -2:
					_joy_finger = -1
					_joy_vector = Vector2.ZERO
				if _jump_finger == -2:
					_jump_finger = -1
				if _sprint_finger == -2:
					_sprint_finger = -1
			queue_redraw()
	elif event is InputEventMouseMotion:
		if _joy_finger == -2:
			_update_joy((event as InputEventMouseMotion).position)

func _process(_delta: float) -> void:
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

func _update_joy(p: Vector2) -> void:
	_joy_vector = (p - _joy_center).limit_length(_joy_radius) / _joy_radius
	queue_redraw()

func _near(p: Vector2, c: Vector2, r: float) -> bool:
	return p.distance_to(c) <= r

func _draw() -> void:
	draw_circle(_joy_center, _joy_radius, Color(0.05, 0.05, 0.05, 0.35))
	draw_arc(_joy_center, _joy_radius, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.55), 3.0)
	draw_circle(_joy_center + _joy_vector * _joy_radius, _joy_radius * 0.35,
		Color(0.30, 0.80, 1.0, 0.80))

	var jump_col := Color(0.20, 0.90, 0.40, 0.85) if _jump_finger != -1 else Color(0.10, 0.50, 0.22, 0.60)
	var sprint_col := Color(1.0, 0.75, 0.20, 0.85) if _sprint_finger != -1 else Color(0.50, 0.38, 0.10, 0.60)
	draw_circle(_jump_center, _btn_radius, jump_col)
	draw_arc(_jump_center, _btn_radius, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.7), 3.0)
	draw_circle(_sprint_center, _btn_radius, sprint_col)
	draw_arc(_sprint_center, _btn_radius, 0.0, TAU, 40, Color(1.0, 1.0, 1.0, 0.7), 3.0)

	var font := ThemeDB.fallback_font
	if font != null:
		draw_string(font, _jump_center + Vector2(-100.0, 8.0), "JUMP",
			HORIZONTAL_ALIGNMENT_CENTER, 200.0, 24, Color.WHITE)
		draw_string(font, _sprint_center + Vector2(-100.0, 8.0), "SPRINT",
			HORIZONTAL_ALIGNMENT_CENTER, 200.0, 22, Color.WHITE)
