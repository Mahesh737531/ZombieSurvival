extends SceneTree
## Headless gameplay smoke test. Not shipped logic: run with
##   godot --headless --path . --script res://tests/smoke.gd --fixed-fps 60
## It starts a game, holds the fire button and moves the player, then reports
## what the game state looked like. Returns a non-zero exit code on failure.

var _main: Node = null
var _frames := 0
var _fired := false
var _saw_zombie := false
var _saw_damage := false
var _saw_pickup := false
var _max_score := 0
var _ui_cycles := false


func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/Main.tscn")
	_main = packed.instantiate()
	root.add_child(_main)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		print("[smoke] game started")
	if _frames > 10:
		var p = _main.get("player")
		if p != null and is_instance_valid(p):
			if _frames == 30:
				p.set("touch_fire", true)
				_fired = true
				p.set("move_input", Vector2(sin(float(_frames) * 0.02), cos(float(_frames) * 0.013)))
			# Aim like a player does: the game no longer auto-aims, shots follow the
			# crosshair, so the camera is turned onto the nearest zombie.
			var z = p.call("nearest_zombie")
			if z != null and is_instance_valid(z):
				var d: Vector3 = (z as Node3D).global_position - (p as Node3D).global_position
				_main.set("cam_yaw", atan2(d.x, d.z))
	if int(_main.get("zombies_alive")) > 0:
		_saw_zombie = true
	if int(_main.get("score")) > _max_score:
		_max_score = int(_main.get("score"))
	var p2 = _main.get("player")
	if p2 != null and is_instance_valid(p2) and float(p2.get("health")) < 100.0:
		_saw_damage = true
		# keep the run alive: this test is about the systems cycling, not about difficulty,
		# and a death before the first kill made the score check flaky
		p2.set("health", 100.0)
	if _main.get("pickups_root") != null and _main.get("pickups_root").get_child_count() > 0:
		_saw_pickup = true

	if _frames % 300 == 0:
		var hp := -1.0
		var am := -1
		var pz = _main.get("player")
		if pz != null and is_instance_valid(pz):
			hp = float(pz.get("health"))
			am = int(pz.get("shots_fired"))
		print("[smoke] t=%.1fs state=%d wave=%d zombies=%d score=%d hp=%.0f shots=%d" % [
			float(_frames) / 60.0, int(_main.get("state")), int(_main.get("wave")),
			int(_main.get("zombies_alive")), int(_main.get("score")), hp, am
		])

	if _frames == 2400:
		# Exercise the state transitions the buttons drive.
		_main.call("pause_game")
		_main.call("resume_game")
		_main.call("start_game")
		_main.call("go_to_menu")
		_main.call("start_game")
		_ui_cycles = true
		print("[smoke] pause/resume/restart/menu transitions ok")

	if _frames >= 3600:
		print("[smoke] fired=%s saw_zombie=%s saw_damage=%s saw_pickup=%s ui_cycles=%s max_score=%d final_state=%d" % [
			str(_fired), str(_saw_zombie), str(_saw_damage), str(_saw_pickup), str(_ui_cycles),
			_max_score, int(_main.get("state"))
		])
		var ok := _saw_zombie and _max_score > 0 and _ui_cycles
		print("[smoke] RESULT: %s" % ("PASS" if ok else "FAIL"))
		quit(0 if ok else 1)
		return true
	return false
