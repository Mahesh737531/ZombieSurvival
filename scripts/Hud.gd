extends Control

var player: Node = null
var health: float = 100.0
var max_health: float = 100.0
var _flash: float = 0.0

func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE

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
	queue_redraw()

func _on_health_changed(current: float, maximum: float) -> void:
	health = current
	max_health = maximum
	queue_redraw()

func _on_damaged(_amount: float) -> void:
	_flash = 1.0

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
		var text := "HP %d / %d" % [roundi(health), roundi(max_health)]
		draw_string(font, origin + Vector2(0.0, -7.0), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)

	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.0, 0.0, _flash * 0.22))
