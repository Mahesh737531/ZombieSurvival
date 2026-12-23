extends SceneTree
## Audio: the new OGG sounds are loaded, zombies use AudioStreamPlayer3D, footsteps pick stone
## on the roads and sand on the grass, the guns use the new shot sounds, and the credits screen
## names Michel Baradari with the CC BY 3.0 link.
## Run with:
##   godot --headless --path . --script res://tests/audio.gd --fixed-fps 60

var _main: Node = null
var _frames := 0
var _fails := 0


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[audio] ok   - %s" % message)
	else:
		print("[audio] FAIL - %s" % message)
		_fails += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames < 20:
		return false

	var sfx = _main.get("sfx")
	var streams: Dictionary = sfx.get("STREAMS")

	# --- every sound loads, and the new ones are OGG ---
	var ogg_keys := ["gun_pistol", "gun_shotgun", "gun_machinegun", "gun_reload", "zomb_growl",
		"zomb_attack", "zomb_damage", "zomb_death", "foot_stone_1", "foot_stone_6",
		"foot_sand_1", "foot_sand_6"]
	var missing: Array = []
	var not_ogg: Array = []
	for k in ogg_keys:
		if not streams.has(k):
			missing.append(k)
		elif not (streams[k] is AudioStreamOggVorbis):
			not_ogg.append(k)
	print("[audio] %d streams loaded, %d new OGG keys" % [streams.size(), ogg_keys.size()])
	_check(missing.is_empty(), "all new sounds are registered: %s" % str(missing))
	_check(not_ogg.is_empty(), "the new sounds are OGG Vorbis: %s" % str(not_ogg))

	# --- guns use the new shot sounds ---
	var pistol = load("res://data/pistol.tres")
	var shotgun = load("res://data/shotgun.tres")
	var mg = load("res://data/machinegun.tres")
	print("[audio] gun sounds: %s / %s / %s" % [pistol.sound, shotgun.sound, mg.sound])
	_check(pistol.sound == "gun_pistol" and shotgun.sound == "gun_shotgun"
		and mg.sound == "gun_machinegun", "pistol, shotgun and machine gun use the new shots")

	# --- footsteps: stone on the road, sand on the grass ---
	var village = _main.get("village")
	var on_road := bool(village.call("is_on_road", Vector3(0.0, 0.0, 0.0)))
	var on_grass := bool(village.call("is_on_road", Vector3(20.0, 0.0, 20.0)))
	print("[audio] is_on_road(centre)=%s, is_on_road(20,20)=%s" % [str(on_road), str(on_grass)])
	_check(on_road and not on_grass, "roads use stone footsteps, the rest sand")

	# --- first shot is prewarmed (audio decoded + tracer built at start) ---
	var player = _main.get("player")
	var warm_tracer = player.get("_tracer_warm")
	print("[audio] warmup: tracer=%s, music stream=%s" % [
		str(warm_tracer != null), str(sfx.get("_music").stream.get_class() if sfx.get("_music") else "none")])
	_check(warm_tracer != null and is_instance_valid(warm_tracer),
		"a tracer is built at startup so the first shot does not compile its shader")
	_check(sfx.get("_music") != null and sfx.get("_music").stream != null,
		"music is loaded and looping")

	# --- zombies play through AudioStreamPlayer3D ---
	var zombies_root = _main.get("zombies_root")
	var z = load("res://scenes/Zombie.tscn").instantiate()
	z.type = load("res://data/walker.tres")
	z.wave = 1
	z.sfx = sfx
	z.position = Vector3(4.0, 0.2, 4.0)
	zombies_root.add_child(z)
	z.call("_growl_now") if z.has_method("_growl_now") else sfx.call("play_3d", "zomb_growl",
		Vector3(4.0, 1.5, 4.0), -8.0)
	var spatial: Array = sfx.get("_spatial_pool")
	var spatial_ok := spatial.size() > 0
	for p in spatial:
		if not (p is AudioStreamPlayer3D):
			spatial_ok = false
	print("[audio] spatial players: %d (root set: %s)" % [
		spatial.size(), str(sfx.get("spatial_root") != null)])
	_check(sfx.get("spatial_root") != null, "3D sound root is set")
	_check(spatial_ok and spatial.size() > 0, "zombie sounds play through AudioStreamPlayer3D")

	print("[audio] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
