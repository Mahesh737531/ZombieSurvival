extends Control

const MIN_DIST := 6.0
const MAX_DIST := 24.0
const SAVE_PATH := "user://settings.cfg"

var camera_distance: float = 13.0

var _panel_rect := Rect2()
var _track := Rect2()
var _minus_pos := Vector2.ZERO
var _plus_pos := Vector2.ZERO
var _close_pos := Vector2.ZERO
var _btn_r := 38.0
var _track_finger := -1

func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group("settings_panel")
	_load()
	get_viewport().size_changed.connect(_layout)
	_layout()
	visible = false

func is_open() -> bool:
	return visible

func open_panel() -> void:
	visible = true
	queue_redraw()

func close_panel() -> void:
	visible = false
	_save()

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		camera_distance = clampf(float(cfg.get_value("camera", "distance", 13.0)), MIN_DIST, MAX_DIST)

func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("camera", "distance", camera_distance)
	cfg.save(SAVE_PATH)

func _layout() -> void:
	var s: Vector2 = get_viewport().size
	var pw: float = minf(620.0, s.x - 40.0)
	var ph: float = minf(380.0, s.y - 40.0)
	var px: float = (s.x - pw) * 0.5
	var py: float = (s.y - ph) * 0.5
	_panel_rect = Rect2(px, py, pw, ph)
	_track = Rect2(px + 110.0, py + 175.0, pw - 220.0, 14.0)
	_minus_pos = Vector2(px + 80.0, py + 255.0)
	_plus_pos = Vector2(px + pw - 80.0, py + 255.0)
	_close_pos = Vector2(px + pw * 0.5, py + 325.0)
	_btn_r = clampf(ph * 0.1, 32.0, 42.0)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		_pointer(t.index, t.position, t.pressed)
	elif event is InputEventMouseButton:
		var m: InputEventMouseButton = event
		if m.button_index == MOUSE_BUTTON_LEFT:
			_pointer(-2, m.position, m.pressed)
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event
		if d.index == _track_finger:
			_set_from_x(d.position.x)
	elif event is InputEventMouseMotion:
		if _track_finger == -2 and (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT != 0:
			_set_from_x((event as InputEventMouseMotion).position.x)

func _pointer(idx: int, pos: Vector2, pressed: bool) -> void:
	if not pressed:
		if idx == _track_finger:
			_track_finger = -1
		return
	if pos.distance_to(_minus_pos) <= _btn_r * 1.2:
		_change(-1.0)
	elif pos.distance_to(_plus_pos) <= _btn_r * 1.2:
		_change(1.0)
	elif pos.distance_to(_close_pos) <= _btn_r * 1.2:
		close_panel()
	elif _track.has_point(pos):
		_track_finger = idx
		_set_from_x(pos.x)
	elif not _panel_rect.has_point(pos):
		close_panel()
	queue_redraw()

func _change(amount: float) -> void:
	camera_distance = snappedf(clampf(camera_distance + amount, MIN_DIST, MAX_DIST), 0.5)
	_save()

func _set_from_x(x: float) -> void:
	var f: float = clampf((x - _track.position.x) / _track.size.x, 0.0, 1.0)
	camera_distance = snappedf(MIN_DIST + f * (MAX_DIST - MIN_DIST), 0.5)
	_save()

func _txt(pos: Vector2, text: String, size: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	if font != null:
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _draw() -> void:
	if not visible:
		return
	draw_rect(_panel_rect, Color(0.05, 0.06, 0.09, 0.94))
	draw_rect(_panel_rect, Color(0.40, 0.70, 1.0, 0.8), false, 3.0)

	var p := _panel_rect.position
	_txt(p + Vector2(30.0, 52.0), "SETTINGS", 30, Color.WHITE)
	_txt(p + Vector2(30.0, 110.0), "CAMERA DISTANCE", 22, Color(0.70, 0.85, 1.0))
	_txt(Vector2(_track.position.x, _track.position.y - 38.0),
		"%.1f" % camera_distance, 28, Color(1.0, 0.85, 0.25))

	draw_rect(_track, Color(0.20, 0.22, 0.28, 1.0))
	var frac: float = (camera_distance - MIN_DIST) / (MAX_DIST - MIN_DIST)
	var knob_x: float = _track.position.x + frac * _track.size.x
	draw_circle(Vector2(knob_x, _track.position.y + _track.size.y * 0.5),
		14.0, Color(0.30, 0.80, 1.0, 1.0))

	draw_circle(_minus_pos, _btn_r, Color(0.25, 0.35, 0.50, 0.9))
	draw_circle(_plus_pos, _btn_r, Color(0.25, 0.35, 0.50, 0.9))
	draw_circle(_close_pos, _btn_r, Color(0.45, 0.20, 0.20, 0.9))
	_txt(_minus_pos + Vector2(-10.0, 10.0), "-", 34, Color.WHITE)
	_txt(_plus_pos + Vector2(-10.0, 10.0), "+", 34, Color.WHITE)
	_txt(_close_pos + Vector2(-38.0, 10.0), "CLOSE", 22, Color.WHITE)
