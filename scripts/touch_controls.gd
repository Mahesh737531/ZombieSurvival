class_name TouchControls
extends Control
## PUBG-style touch controls:
##   * the whole left half of the screen is a floating joystick - the base appears
##     wherever you put your thumb down
##   * dragging on the right half turns the camera (yaw + pitch)
##   * the FIRE button at the bottom right shoots; it takes priority over the look zone
## Multi-touch safe: every finger is tracked by its own touch index.

signal move_changed(v: Vector2)
signal fire_changed(held: bool)
signal look_changed(relative: Vector2)
signal switch_pressed

const JOY_RADIUS := 110.0
const FIRE_RADIUS := 88.0
const SWITCH_RADIUS := 62.0
const DEAD_ZONE := 0.15
const MOUSE_ID := -2

var fire_center := Vector2.ZERO
var switch_center := Vector2.ZERO
var weapon_label := "PISTOL"
var joy_center := Vector2.ZERO
var knob := Vector2.ZERO
var move_vec := Vector2.ZERO
var firing := false
var joy_active := false

var _joy_index := -1
var _fire_index := -1
var _look_index := -1
var _switch_index := -1
var _touch_seen := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_layout)
	_layout()


func reset() -> void:
	_joy_index = -1
	_fire_index = -1
	_look_index = -1
	_switch_index = -1
	joy_active = false
	move_vec = Vector2.ZERO
	firing = false
	_layout()


func _layout() -> void:
	var s := size
	if s.x <= 1.0 or s.y <= 1.0:
		s = get_viewport_rect().size
	fire_center = Vector2(s.x - FIRE_RADIUS - 62.0, s.y - FIRE_RADIUS - 60.0)
	switch_center = Vector2(fire_center.x - FIRE_RADIUS - SWITCH_RADIUS - 26.0, fire_center.y + 6.0)
	if not joy_active:
		joy_center = Vector2(JOY_RADIUS + 60.0, s.y - JOY_RADIUS - 45.0)
		knob = joy_center
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		_touch_seen = true
		if event.pressed:
			# Android sends the emulated mouse press for a touch *before* the touch itself,
			# so the first finger would be owned by the mouse path. Hand that state over to
			# the real touch index, otherwise the joystick is driven by mouse motion.
			if _joy_index == MOUSE_ID:
				_joy_index = event.index
			if _fire_index == MOUSE_ID:
				_fire_index = event.index
			if _look_index == MOUSE_ID:
				_look_index = event.index
			_touch_down(event.position, event.index)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		_touch_seen = true
		_touch_drag(event.position, event.relative, event.index)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# On Android every touch also arrives as an emulated mouse event. Once a real
		# touch has been seen, mouse input is only emulation and must be ignored, or a
		# thumb on the joystick would also drag the camera.
		if _touch_seen:
			return
		if event.pressed:
			_touch_down(event.position, MOUSE_ID)
		else:
			_touch_up(MOUSE_ID)
	elif event is InputEventMouseMotion and _look_index == MOUSE_ID:
		if _touch_seen:
			return
		_touch_drag(event.position, event.relative, MOUSE_ID)


func _touch_down(pos: Vector2, index: int) -> void:
	# 1. FIRE button first, so a thumb resting on it never turns the camera.
	if _fire_index == -1 and pos.distance_to(fire_center) <= FIRE_RADIUS * 1.45:
		_fire_index = index
		firing = true
		fire_changed.emit(true)
		queue_redraw()
		return
	# 2. Weapon switch button, next to FIRE.
	if _switch_index == -1 and pos.distance_to(switch_center) <= SWITCH_RADIUS * 1.4:
		_switch_index = index
		switch_pressed.emit()
		queue_redraw()
		return
	# 3. Left half: floating joystick.
	if _joy_index == -1 and pos.x < size.x * 0.5:
		_joy_index = index
		joy_active = true
		joy_center = Vector2(
			clampf(pos.x, JOY_RADIUS * 0.5, size.x * 0.5 - JOY_RADIUS * 0.5),
			clampf(pos.y, JOY_RADIUS * 0.5, size.y - JOY_RADIUS * 0.5)
		)
		_apply_joy(pos)
		return
	# 4. Right half only: look drag. A second finger on the left never turns the camera.
	if _look_index == -1 and pos.x >= size.x * 0.5:
		_look_index = index


func _touch_up(index: int) -> void:
	if index == _joy_index:
		_joy_index = -1
		joy_active = false
		move_vec = Vector2.ZERO
		move_changed.emit(move_vec)
		_layout()
	if index == _fire_index:
		_fire_index = -1
		firing = false
		fire_changed.emit(false)
		queue_redraw()
	if index == _switch_index:
		_switch_index = -1
		queue_redraw()
	if index == _look_index:
		_look_index = -1


func _touch_drag(pos: Vector2, relative: Vector2, index: int) -> void:
	if index == _joy_index:
		_apply_joy(pos)
	elif index == _look_index:
		look_changed.emit(relative)
	elif index == _fire_index:
		# PUBG Mobile: the finger holding FIRE can also drag to turn the camera, and it keeps
		# firing while it drags - even when it slides off the button, because the touch is
		# tracked by index, not by position.
		look_changed.emit(relative)


func _apply_joy(pos: Vector2) -> void:
	var d := pos - joy_center
	if d.length() > JOY_RADIUS:
		d = d.normalized() * JOY_RADIUS
	knob = joy_center + d
	var v := d / JOY_RADIUS
	var length := v.length()
	if length < DEAD_ZONE:
		v = Vector2.ZERO
	else:
		var scaled := (length - DEAD_ZONE) / (1.0 - DEAD_ZONE)
		v = v.normalized() * minf(1.0, scaled * 1.1)
	move_vec = v
	move_changed.emit(move_vec)
	queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	# Joystick: solid while held, a faint hint where it will appear when idle.
	var base_alpha := 0.10 if joy_active else 0.05
	var ring_alpha := 0.32 if joy_active else 0.15
	draw_circle(joy_center, JOY_RADIUS, Color(1.0, 1.0, 1.0, base_alpha))
	draw_arc(joy_center, JOY_RADIUS, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, ring_alpha), 3.0, true)
	draw_circle(knob, JOY_RADIUS * 0.42, Color(0.55, 0.85, 1.0, 0.55))
	draw_arc(knob, JOY_RADIUS * 0.42, 0.0, TAU, 32, Color(0.85, 0.95, 1.0, 0.8), 3.0, true)

	# Fire button.
	var fc := Color(1.0, 0.35, 0.25, 0.55) if firing else Color(1.0, 0.4, 0.3, 0.28)
	draw_circle(fire_center, FIRE_RADIUS, fc)
	draw_arc(fire_center, FIRE_RADIUS, 0.0, TAU, 48, Color(1.0, 0.75, 0.6, 0.85), 4.0, true)
	var text := "FIRE"
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	draw_string(font, fire_center + Vector2(-w * 0.5, 10.0), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color(1.0, 0.95, 0.9, 0.9))

	# Weapon switch button, showing the gun in hand.
	var sw_fill := Color(0.35, 0.55, 0.95, 0.45) if _switch_index != -1 \
		else Color(0.35, 0.55, 0.95, 0.22)
	draw_circle(switch_center, SWITCH_RADIUS, sw_fill)
	draw_arc(switch_center, SWITCH_RADIUS, 0.0, TAU, 40, Color(0.75, 0.85, 1.0, 0.8), 3.0, true)
	var label: String = weapon_label
	var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	draw_string(font, switch_center + Vector2(-lw * 0.5, 6.0), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1.0, 1.0, 1.0, 0.92))
	var hint_sw := "SWAP"
	var hsw := font.get_string_size(hint_sw, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	draw_string(font, switch_center + Vector2(-hsw * 0.5, SWITCH_RADIUS + 18.0), hint_sw,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 1.0, 1.0, 0.35))

	# Faint "drag to look" hint on the right half, out of the way of the button.
	var hint := "DRAG TO LOOK"
	var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	draw_string(font, Vector2(size.x - hw - 40.0, size.y - 2.0 * FIRE_RADIUS - 90.0), hint,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 1.0, 1.0, 0.22))
