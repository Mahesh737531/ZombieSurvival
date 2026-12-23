class_name GameUI
extends CanvasLayer
## Every screen, built in code in one dark-zombie style: main menu, HUD, pause,
## settings and game over. Buttons are sized for thumbs (440 x 100 minimum).

signal play_pressed
signal restart_pressed
signal resume_pressed
signal menu_pressed
signal pause_pressed

const C_BG := Color(0.035, 0.05, 0.04, 0.95)
const C_PANEL := Color(0.075, 0.095, 0.08, 0.97)
const C_ACCENT := Color(0.49, 0.73, 0.31)
const C_ACCENT_DARK := Color(0.16, 0.26, 0.13, 0.98)
const C_DANGER := Color(0.78, 0.26, 0.23)
const C_TEXT := Color(0.91, 0.93, 0.89)
const C_DIM := Color(0.6, 0.65, 0.58)
const BTN_SIZE := Vector2(440, 100)

var touch: TouchControls
var sfx: Sfx = null

var _hud: Control
var _menu: Control
var _pause_panel: Control
var _over: Control
var _settings_panel: Control
var _hp: ProgressBar
var _ammo_lbl: Label
var _crosshair: Control
var _wave_lbl: Label
var _score_lbl: Label
var _banner: Label
var _menu_best: Label
var _over_score: Label
var _over_best: Label
var _over_new: Label
var _flash: ColorRect
var _banner_tween: Tween = null
var _banner_queue: Array[String] = []
var _settings_return := "menu"
var _best_score := 0

var _music_slider: HSlider
var _sound_slider: HSlider
var _sens_slider: HSlider
var _music_value: Label
var _sound_value: Label
var _sens_value: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build_hud()
	_build_flash()
	_build_menu()
	_build_pause()
	_build_over()
	_build_settings()
	show_menu(0)


# ---------------------------------------------------------------- style helpers

func _label(text: String, font_size: int, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _flat(color: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	return sb


func _button(text: String, accent: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = BTN_SIZE
	b.add_theme_font_size_override("font_size", 38)
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", C_ACCENT)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	var base := C_ACCENT_DARK if accent else Color(0.11, 0.14, 0.11, 0.98)
	var edge := C_ACCENT if accent else Color(0.24, 0.31, 0.24)
	b.add_theme_stylebox_override("normal", _flat(base, edge, 3, 14))
	b.add_theme_stylebox_override("hover", _flat(base.lightened(0.1), C_ACCENT, 3, 14))
	b.add_theme_stylebox_override("pressed", _flat(base.darkened(0.2), C_ACCENT, 4, 14))
	b.add_theme_stylebox_override("focus", _flat(Color(0, 0, 0, 0), C_ACCENT, 3, 14))
	b.pressed.connect(_play_click)
	return b


func _play_click() -> void:
	if sfx != null:
		sfx.play("click", -6.0)


func _panel_root(bg: Color) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.color = bg
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(r)
	# A framed inner panel for the dark-zombie look.
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_CENTER)
	frame.custom_minimum_size = Vector2(760, 560)
	frame.size = Vector2(760, 560)
	frame.position = Vector2(-380, -280)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _flat(C_PANEL, Color(0.22, 0.3, 0.2), 3, 22)
	frame.add_theme_stylebox_override("panel", sb)
	c.add_child(frame)
	add_child(c)
	return c


func _vbox(parent: Control, separation: int = 22) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", separation)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(vb)
	return vb


func _centered(text: String, size: int, color: Color) -> Label:
	var l := _label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


# ---------------------------------------------------------------- HUD

## PUBG-style crosshair at the centre of the screen: shots go where this points.
func _build_crosshair(parent: Control) -> void:
	var c := Control.new()
	c.name = "Crosshair"
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var mid := c.size * 0.5
		var col := Color(1.0, 1.0, 1.0, 0.9)
		var gap := 8.0
		var arm := 24.0
		var thick := 3.0
		c.draw_line(mid + Vector2(-arm, 0.0), mid + Vector2(-gap, 0.0), col, thick)
		c.draw_line(mid + Vector2(gap, 0.0), mid + Vector2(arm, 0.0), col, thick)
		c.draw_line(mid + Vector2(0.0, -arm), mid + Vector2(0.0, -gap), col, thick)
		c.draw_line(mid + Vector2(0.0, gap), mid + Vector2(0.0, arm), col, thick)
		c.draw_circle(mid, 3.0, col)
		c.draw_arc(mid, 3.0, 0.0, TAU, 24, Color(0, 0, 0, 0.55), 1.5))
	parent.add_child(c)
	_crosshair = c


func _build_hud() -> void:
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	_build_crosshair(_hud)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	_hud.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)

	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 8)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)

	_hp = ProgressBar.new()
	_hp.custom_minimum_size = Vector2(360, 40)
	_hp.show_percentage = false
	_hp.max_value = 100.0
	_hp.value = 100.0
	_hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp.add_theme_stylebox_override("background", _flat(Color(0.0, 0.0, 0.0, 0.6),
		Color(0.25, 0.3, 0.24), 2, 8))
	var fill := _flat(Color(0.85, 0.25, 0.25, 0.95), Color(0, 0, 0, 0), 0, 8)
	fill.content_margin_top = 0
	fill.content_margin_bottom = 0
	_hp.add_theme_stylebox_override("fill", fill)
	left.add_child(_hp)

	_ammo_lbl = _label("PISTOL  unlimited", 30, Color(0.86, 0.9, 0.62))
	left.add_child(_ammo_lbl)

	var right := VBoxContainer.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(right)

	_wave_lbl = _label("WAVE 1", 36, C_ACCENT)
	_wave_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_wave_lbl)

	_score_lbl = _label("SCORE 0", 30, C_TEXT)
	_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(_score_lbl)

	var pb := _button("II")
	pb.custom_minimum_size = Vector2(104, 84)
	pb.add_theme_font_size_override("font_size", 30)
	pb.size_flags_horizontal = Control.SIZE_SHRINK_END
	pb.pressed.connect(_on_pause_pressed)
	right.add_child(pb)

	_banner = _label("", 64, Color(1.0, 0.9, 0.5))
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -520.0
	_banner.offset_right = 520.0
	_banner.offset_top = 150.0
	_banner.offset_bottom = 240.0
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_hud.add_child(_banner)

	touch = TouchControls.new()
	touch.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.add_child(touch)


func _build_flash() -> void:
	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.color = Color(0.8, 0.05, 0.05, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)


# ---------------------------------------------------------------- menu

func _build_menu() -> void:
	_menu = _panel_root(C_BG)
	var vb := _vbox(_menu, 24)

	var title := _centered("ZOMBIE SURVIVAL", 78, C_ACCENT)
	vb.add_child(title)

	var sub := _centered("hold the village", 30, C_DIM)
	vb.add_child(sub)

	_menu_best = _centered("BEST 0", 34, Color(1.0, 0.85, 0.4))
	vb.add_child(_menu_best)

	var hint := _centered("Left thumb moves   ·   right thumb looks   ·   FIRE shoots", 24, C_DIM)
	vb.add_child(hint)

	var play := _button("PLAY", true)
	play.pressed.connect(_on_play_pressed)
	vb.add_child(play)

	var settings := _button("SETTINGS")
	settings.pressed.connect(_open_settings.bind("menu"))
	vb.add_child(settings)



# ---------------------------------------------------------------- pause

func _build_pause() -> void:
	_pause_panel = _panel_root(Color(0.02, 0.03, 0.025, 0.9))
	var vb := _vbox(_pause_panel, 20)

	vb.add_child(_centered("PAUSED", 68, C_TEXT))

	var res := _button("RESUME", true)
	res.pressed.connect(_on_resume_pressed)
	vb.add_child(res)

	var set_btn := _button("SETTINGS")
	set_btn.pressed.connect(_open_settings.bind("pause"))
	vb.add_child(set_btn)

	var rst := _button("RESTART")
	rst.pressed.connect(_on_restart_pressed)
	vb.add_child(rst)

	var mnu := _button("MAIN MENU")
	mnu.pressed.connect(_on_menu_pressed)
	vb.add_child(mnu)


# ---------------------------------------------------------------- game over

func _build_over() -> void:
	_over = _panel_root(Color(0.07, 0.02, 0.02, 0.93))
	var vb := _vbox(_over, 20)

	vb.add_child(_centered("GAME OVER", 74, C_DANGER))

	_over_score = _centered("SCORE 0", 46, C_TEXT)
	vb.add_child(_over_score)

	_over_best = _centered("BEST 0", 32, Color(1.0, 0.85, 0.4))
	vb.add_child(_over_best)

	_over_new = _centered("NEW BEST!", 34, C_ACCENT)
	vb.add_child(_over_new)

	var rst := _button("RESTART", true)
	rst.pressed.connect(_on_restart_pressed)
	vb.add_child(rst)

	var mnu := _button("MAIN MENU")
	mnu.pressed.connect(_on_menu_pressed)
	vb.add_child(mnu)


# ---------------------------------------------------------------- settings

func _build_settings() -> void:
	_settings_panel = _panel_root(Color(0.03, 0.04, 0.035, 0.97))
	var vb := _vbox(_settings_panel, 22)

	vb.add_child(_centered("SETTINGS", 64, C_ACCENT))

	_music_slider = _slider_row(vb, "MUSIC", 0.0, 1.0, 0.05,
		Settings.music_volume, _on_music_changed)
	_music_value = _last_value_label
	_sound_slider = _slider_row(vb, "SOUND", 0.0, 1.0, 0.05,
		Settings.sound_volume, _on_sound_changed)
	_sound_value = _last_value_label
	_sens_slider = _slider_row(vb, "LOOK SENSITIVITY", Settings.SENS_MIN, Settings.SENS_MAX, 0.05,
		Settings.camera_sensitivity, _on_sens_changed)
	_sens_value = _last_value_label

	var back := _button("BACK", true)
	back.pressed.connect(_close_settings)
	vb.add_child(back)

	_refresh_setting_labels()


var _last_value_label: Label = null


func _slider_row(parent: VBoxContainer, caption: String, min_value: float, max_value: float,
		step: float, value: float, callback: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)

	var name_label := _label(caption, 28, C_TEXT)
	name_label.custom_minimum_size = Vector2(300, 0)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_label)

	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(340, 64)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.add_theme_icon_override("grabber", _circle_texture(46, C_ACCENT))
	slider.add_theme_icon_override("grabber_highlight", _circle_texture(46, Color(0.7, 0.9, 0.5)))
	slider.add_theme_stylebox_override("slider", _flat(Color(0.12, 0.15, 0.12), Color(0.25, 0.32, 0.25),
		2, 10))
	slider.value_changed.connect(callback)
	slider.drag_ended.connect(func(_changed: bool) -> void: Settings.save_settings())
	row.add_child(slider)

	var value_label := _label("", 28, C_ACCENT)
	value_label.custom_minimum_size = Vector2(110, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value_label)
	_last_value_label = value_label
	return slider


func _circle_texture(diameter: int, color: Color) -> ImageTexture:
	var img := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := float(diameter) * 0.5
	for y in diameter:
		for x in diameter:
			var d := Vector2(float(x) - r + 0.5, float(y) - r + 0.5).length()
			if d <= r:
				var edge := clampf((r - d) / 2.0, 0.0, 1.0)
				img.set_pixel(x, y, Color(color.r, color.g, color.b, color.a * edge))
	return ImageTexture.create_from_image(img)


func _refresh_setting_labels() -> void:
	if _music_value != null:
		_music_value.text = "%d%%" % int(round(Settings.music_volume * 100.0))
	if _sound_value != null:
		_sound_value.text = "%d%%" % int(round(Settings.sound_volume * 100.0))
	if _sens_value != null:
		_sens_value.text = "%.2fx" % Settings.camera_sensitivity


func _on_music_changed(value: float) -> void:
	Settings.music_volume = value
	if sfx != null:
		sfx.apply_volumes()
	_refresh_setting_labels()


func _on_sound_changed(value: float) -> void:
	Settings.sound_volume = value
	if sfx != null:
		sfx.apply_volumes()
	_refresh_setting_labels()


func _on_sens_changed(value: float) -> void:
	Settings.camera_sensitivity = value
	_refresh_setting_labels()


func _open_settings(from: String) -> void:
	_settings_return = from
	_menu.visible = false
	_pause_panel.visible = false
	_over.visible = false
	_hud.visible = false
	touch.visible = false
	_settings_panel.visible = true
	_refresh_setting_labels()


func _close_settings() -> void:
	Settings.save_settings()
	_settings_panel.visible = false
	if _settings_return == "pause":
		show_pause()
	else:
		show_menu(_best_score)


# ---------------------------------------------------------------- screens

func show_menu(best: int) -> void:
	_menu.visible = true
	_hud.visible = false
	_pause_panel.visible = false
	_over.visible = false
	_settings_panel.visible = false
	touch.visible = false
	_best_score = best
	_menu_best.text = "BEST %d" % best


func show_hud() -> void:
	_menu.visible = false
	_pause_panel.visible = false
	_over.visible = false
	_settings_panel.visible = false
	_hud.visible = true
	touch.visible = true


func show_pause() -> void:
	_pause_panel.visible = true
	_menu.visible = false
	_over.visible = false
	_settings_panel.visible = false
	touch.visible = false


func show_game_over(score: int, best: int, is_new: bool) -> void:
	_menu.visible = false
	_pause_panel.visible = false
	_hud.visible = false
	_settings_panel.visible = false
	touch.visible = false
	_over.visible = true
	_over_score.text = "SCORE %d" % score
	_over_best.text = "BEST %d" % best
	_over_new.visible = is_new


func is_settings_open() -> bool:
	return _settings_panel.visible


# ---------------------------------------------------------------- HUD updates

func set_health(current: float, max_health: float) -> void:
	_hp.max_value = max_health
	_hp.value = current
	var frac := 0.0 if max_health <= 0.0 else current / max_health
	var fill := _hp.get_theme_stylebox("fill") as StyleBoxFlat
	if fill != null:
		fill.bg_color = Color(0.85, 0.25, 0.25, 0.95).lerp(Color(0.4, 0.78, 0.34, 0.95), frac)


func set_weapon(display_name: String, ammo: int, infinite: bool) -> void:
	_ammo_lbl.text = "%s  %s" % [display_name, "unlimited" if infinite else str(ammo)]
	touch.weapon_label = display_name
	touch.queue_redraw()


func set_wave(n: int) -> void:
	_wave_lbl.text = "WAVE %d" % n


func set_score(s: int) -> void:
	_score_lbl.text = "SCORE %d" % s


func show_banner(text: String) -> void:
	# Queue a second message (e.g. "WAVE 3" then "SHOTGUN UNLOCKED") instead of
	# overwriting the one on screen.
	if _banner_tween != null and _banner_tween.is_valid() and _banner_tween.is_running():
		_banner_queue.append(text)
		return
	_play_banner(text)


func _play_banner(text: String) -> void:
	_banner.text = text
	_banner.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_interval(1.0)
	_banner_tween.tween_property(_banner, "modulate:a", 0.0, 0.7)
	_banner_tween.tween_callback(_banner_done)


func _banner_done() -> void:
	if not _banner_queue.is_empty():
		_play_banner(_banner_queue.pop_front())


func clear_banners() -> void:
	_banner_queue.clear()
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner.modulate = Color(1.0, 1.0, 1.0, 0.0)


func flash_damage() -> void:
	_flash.color = Color(0.75, 0.04, 0.04, 0.34)
	var t := create_tween()
	t.tween_property(_flash, "color:a", 0.0, 0.45)


# ---------------------------------------------------------------- signals

func _on_play_pressed() -> void:
	play_pressed.emit()


func _on_restart_pressed() -> void:
	restart_pressed.emit()


func _on_resume_pressed() -> void:
	resume_pressed.emit()


func _on_menu_pressed() -> void:
	menu_pressed.emit()


func _on_pause_pressed() -> void:
	pause_pressed.emit()
