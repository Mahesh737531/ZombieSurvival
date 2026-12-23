extends SceneTree
## Headless checks for the zombie variants:
##   * wave gating: runner only from wave 3, tank only from wave 5
##   * each type takes its stats from its exported resource (speed/health/damage/size/colour)
##   * a hit flashes the zombie white and the colour comes back
##   * death spawns the burst effect and frees the zombie
## Run with:
##   godot --headless --path . --script res://tests/zombie_types.gd --fixed-fps 60

const ZOMBIE_SCENE := "res://scenes/Zombie.tscn"
const TYPE_PATHS := {
	"walker": "res://data/walker.tres",
	"runner": "res://data/runner.tres",
	"tank": "res://data/tank.tres",
}

var _main: Node = null
var _frames := 0
var _fails := 0
var _phase := 0
var _wait := 0
var _spawned := {}
var _killed: Node = null


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[ztypes] ok   - %s" % message)
	else:
		print("[ztypes] FAIL - %s" % message)
		_fails += 1


func _kinds_seen(wave_number: int, rolls: int) -> Dictionary:
	_main.set("wave", wave_number)
	var seen := {}
	for i in rolls:
		var t = _main.call("_pick_zombie_type")
		seen[t.get("kind")] = true
	return seen


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames < 8:
		return false

	match _phase:
		0:
			var w1 := _kinds_seen(1, 300)
			var w2 := _kinds_seen(2, 300)
			var w3 := _kinds_seen(3, 300)
			var w4 := _kinds_seen(4, 300)
			var w5 := _kinds_seen(5, 400)
			var w9 := _kinds_seen(9, 400)
			print("[ztypes] wave1=%s wave2=%s wave3=%s wave4=%s wave5=%s wave9=%s" % [
				str(w1.keys()), str(w2.keys()), str(w3.keys()), str(w4.keys()),
				str(w5.keys()), str(w9.keys())])
			_check(not w1.has("runner") and not w1.has("tank"), "wave 1-2: walkers only")
			_check(not w2.has("runner") and not w2.has("tank"), "wave 2: still walkers only")
			_check(w3.has("runner") and not w3.has("tank"), "wave 3: runners appear, no tanks")
			_check(w4.has("runner") and not w4.has("tank"), "wave 4: runners, still no tanks")
			_check(w5.has("runner") and w5.has("tank") and w5.has("walker"),
				"wave 5: walkers, runners and tanks")
			_check(w9.has("tank"), "wave 9: tanks still spawning")

			# Spawn one of each from the base scene and check the exported stats landed.
			var root_node: Node3D = _main.get("zombies_root")
			var effects: Node3D = _main.get("effects_root")
			for kind in TYPE_PATHS:
				var t = load(TYPE_PATHS[kind])
				var z = load(ZOMBIE_SCENE).instantiate()
				z.type = t
				z.wave = 5
				z.effects_root = effects
				z.position = Vector3(0.0, 1.2, -20.0)
				root_node.add_child(z)
				_spawned[kind] = z
				var expected_health: float = float(t.get("max_health")) \
					+ float(t.get("health_per_wave")) * 4.0
				print("[ztypes] %s: speed=%.1f hp=%.0f/%.0f dmg=%.0f scale=%.2f colour=%s scene=%s" % [
					kind, float(z.get("speed")), float(z.get("health")), expected_health,
					float(z.get("damage")), float(z.get("body_scale")),
					str(z.get("body_color")), z.get_class()])
				_check(is_equal_approx(float(z.get("speed")), float(t.get("speed"))),
					"%s speed comes from its resource" % kind)
				_check(is_equal_approx(float(z.get("health")), expected_health),
					"%s health is max_health + health_per_wave*(wave-1)" % kind)
				_check(is_equal_approx(float(z.get("damage")), float(t.get("damage"))),
					"%s damage comes from its resource" % kind)
				_check(is_equal_approx(float(z.get("score_value")), float(t.get("score_value"))),
					"%s score value comes from its resource" % kind)
				var model: Node3D = z.get("_model")
				var h: float = ModelKit.model_height(model) * model.scale.y
				var want: float = ModelKit.ZOMBIE_HEIGHT * float(t.get("body_scale"))
				print("[ztypes] %s model=%s height=%.2f (want %.2f)" % [
					kind, model.scene_file_path.get_file(), h, want])
				_check(absf(h - want) < 0.12, "%s model is scaled to its body_scale height" % kind)
				var cs: CollisionShape3D = z.get_node("CollisionShape3D")
				_check(is_equal_approx(cs.shape.radius, 0.45 * float(t.get("body_scale"))),
					"%s collision capsule matches its size" % kind)
				var model_by_kind: Dictionary = {"walker": "Zombie_Basic", "runner": "Zombie_Arm",
					"tank": "Zombie_Chubby"}
				var expected_model: String = model_by_kind[kind]
				_check(model.scene_file_path.get_file().begins_with(expected_model),
					"%s uses the %s model" % [kind, expected_model])
				var anims: AnimationPlayer = ModelKit.find_anim_player(model)
				_check(anims != null and anims.has_animation("Idle") and anims.has_animation("Run")
					and anims.has_animation("Death"),
					"%s model has idle/run/death animations" % kind)

			_check(float(_spawned["runner"].get("speed")) > float(_spawned["walker"].get("speed")),
				"runner is faster than the walker")
			_check(float(_spawned["runner"].get("health")) < float(_spawned["walker"].get("health")),
				"runner has less health than the walker")
			_check(float(_spawned["tank"].get("health")) > float(_spawned["walker"].get("health")),
				"tank has more health than the walker")
			_check(float(_spawned["tank"].get("speed")) < float(_spawned["walker"].get("speed")),
				"tank is slower than the walker")
			_check(float(_spawned["tank"].get("damage")) > float(_spawned["walker"].get("damage")),
				"tank hits harder than the walker")
			_check(float(_spawned["tank"].get("body_scale")) > 1.0
				and float(_spawned["runner"].get("body_scale")) < 1.0,
				"tank is bigger and runner is smaller")

			# Hit flash.
			var w = _spawned["walker"]
			w.take_damage(1.0)
			var mats: Array = w.get("_mats")
			var flashing := false
			for m in mats:
				if (m as StandardMaterial3D).emission_enabled:
					flashing = true
			_check(mats.size() > 0 and flashing, "a hit flashes the zombie model")
			_phase = 1
			_wait = 0
		1:
			_wait += 1
			if _wait < 8:
				return false
			var w = _spawned["walker"]
			var still_flashing := false
			for m in w.get("_mats"):
				if (m as StandardMaterial3D).emission_enabled:
					still_flashing = true
			_check(not still_flashing, "the flash clears again after a moment")

			# Death effect.
			var effects: Node3D = _main.get("effects_root")
			var before := effects.get_child_count()
			_killed = _spawned["runner"]
			_killed.take_damage(100000.0)
			print("[ztypes] effects children before=%d after=%d" % [before, effects.get_child_count()])
			_check(effects.get_child_count() > before, "death spawns a burst effect")
			_phase = 2
			_wait = 0
		2:
			_wait += 1
			if _wait < 110:
				return false
			_check(not is_instance_valid(_killed),
				"a dead zombie plays its death animation then leaves the scene")
			print("[ztypes] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
