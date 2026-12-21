extends Control

var player: Node = null
var health: float = 100.0
var max_health: float = 100.0
var ammo: int = 12
var magazine: int = 12
var reloading: bool = false
var zombie_count: int = 0
var kills: int = 0
var game_over: bool = false
var _flash: float = 0.0

func _ready() -> void:
	add_to_group("hud")
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(queue_redraw)

func setup(p: Node) -> void:
	player = p
	if player == null:
		return
	health = float(player.get("health"))
	max_health = float(player.get("max_health"))
	if player.has_signal("health_changed"):
		player.connect("health_changed", Callable(self, "_on_health_changed"))
	if player.has_signal("damaged"):
		player.connect("damaged", Callable(self, "_on_damaged"))
	if player.has_signal("ammo_changed"):
		player.connect("ammo_changed", Callable(self, "_on_ammo_changed"))
	if player.has_signal("died"):
		player.connect("died", Callable(self, "_on_player_died"))
	player.call("notify_ammo")
	queue_redraw()

func _on_health_changed(current: float, maximum: float) -> void:
	health = current
	max_health = maximum
	queue_redraw()

func _on_damaged(_amount: float) -> void:
	_flash = 1.0

func _on_ammo_changed(current: int, magazine_size: int, is_reloading: bool) -> void:
	ammo = current
	magazine = magazine_size
	reloading = is_reloading
	queue_redraw()

func _on_player_died() -> void:
	show_game_over()

func set_zombie_count(count: int) -> void:
	zombie_count = count
	queue_redraw()

func set_kills(count: int) -> void:
	kills = count
	queue_redraw()

func show_game_over() -> void:
	game_over = true
	queue_redraw()

func is_game_over() -> bool:
	return game_over

func _process(delta: float) -> void:
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 2.2, 0.0)
		queue_redraw()

func _draw() -> void:
	var size: Vector2 = get_viewport().size
	var bar_w: float = clampf(size.x * 0.34, 180.0, 360.0)
	var bar_h: float = 20.0
	var origin := Vector2(24.0, 24.0)
	var ratio: float = 0.0
	if max_health > 0.0:
		ratio = clampf(health / max_health, 0.0, 1.0)

	draw_rect(Rect2(origin, Vector2(bar_w, bar_h)), Color(0.0, 0.0, 0.0, 0.65))
	draw_rect(Rect2(origin, Vector2(bar_w * ratio, bar_h)), Color(0.85, 0.16, 0.14, 0.95))
	draw_rect(Rect2(origin, Vector2(bar_w, bar_h)), Color(1.0, 1.0, 1.0, 0.70), false, 2.0)

	var font := ThemeDB.fallback_font
	if font != null:
		draw_string(font, origin + Vector2(0.0, -7.0),
			"HP %d / %d" % [roundi(health), roundi(max_health)],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
		var ammo_text := "AMMO %d / %d" % [ammo, magazine]
		if reloading:
			ammo_text = "RELOADING..."
		draw_string(font, origin + Vector2(0.0, 48.0), ammo_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.85, 0.35))
		draw_string(font, origin + Vector2(0.0, 74.0),
			"ZOMBIES %d    KILLS %d" % [zombie_count, kills],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.80, 0.90, 1.0))

	# Crosshair marks the exact screen point the shots are aimed through.
	if not game_over:
		var c := size * 0.5
		var cross_col := Color(1.0, 1.0, 1.0, 0.90)
		draw_arc(c, 11.0, 0.0, TAU, 24, cross_col, 2.0)
		draw_line(c + Vector2(-22.0, 0.0), c + Vector2(-6.0, 0.0), cross_col, 2.0)
		draw_line(c + Vector2(6.0, 0.0), c + Vector2(22.0, 0.0), cross_col, 2.0)
		draw_line(c + Vector2(0.0, -22.0), c + Vector2(0.0, -6.0), cross_col, 2.0)
		draw_line(c + Vector2(0.0, 6.0), c + Vector2(0.0, 22.0), cross_col, 2.0)

	if game_over:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.66))
		if font != null:
			draw_string(font, Vector2(0.0, size.y * 0.40), "GAME OVER",
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 46, Color(1.0, 0.25, 0.20))
			draw_string(font, Vector2(0.0, size.y * 0.40 + 54.0), "Kills: %d" % kills,
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, Color.WHITE)

	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.0, 0.0, _flash * 0.22))
