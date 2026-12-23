extends SceneTree
## Headless checks for the weapon system:
##   * pistol starts unlocked, unlimited ammo, slow fire rate
##   * shotgun unlocks at wave 3 (6 pellets, spread, limited ammo, close-range falloff)
##   * machine gun unlocks at wave 5 (fast fire rate, low damage, limited ammo)
##   * the switch button changes weapon, the HUD shows name + ammo, ammo pickups refill
## Run with:
##   godot --headless --path . --script res://tests/weapons.gd --fixed-fps 60

var _main: Node = null
var _frames := 0
var _phase := 0
var _wait := 0
var _fails := 0
var _marks := {}
var _sg: Resource = null
var _mg: Resource = null


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[weapons] ok   - %s" % message)
	else:
		print("[weapons] FAIL - %s" % message)
		_fails += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames < 8:
		return false

	var p = _main.get("player")
	var ui = _main.get("ui")
	var touch = ui.touch

	match _phase:
		0:
			var pistol = p.call("current_weapon")
			print("[weapons] start: %s ammo=%s infinite=%s" % [
				str(pistol.get("display_name")), str(p.get("ammo")), str(pistol.get("infinite_ammo"))])
			_check(str(pistol.get("id")) == "pistol", "the pistol is the starting weapon")
			_check(bool(pistol.get("infinite_ammo")), "the pistol has unlimited ammo")
			_check(float(pistol.get("fire_rate")) >= 0.3, "the pistol fires slowly")
			_check(int(p.get("weapons").size()) == 1, "only the pistol is unlocked at wave 1")
			_check("PISTOL" in str(ui._ammo_lbl.text), "HUD shows the weapon name")

			# Wave gating.
			_check(str(p.call("unlock_for_wave", 2)) == "", "wave 2 unlocks nothing")
			var got3 := str(p.call("unlock_for_wave", 3))
			print("[weapons] wave 3 unlock: %s" % got3)
			_check(got3 == "SHOTGUN", "wave 3 unlocks the shotgun")
			var got5 := str(p.call("unlock_for_wave", 5))
			print("[weapons] wave 5 unlock: %s" % got5)
			_check(got5 == "MACHINE GUN", "wave 5 unlocks the machine gun")
			_check(int(p.get("weapons").size()) == 3, "all three weapons unlocked by wave 5")

			# Shotgun stats + pellets.
			p.set("weapon_index", 1)
			p.call("_sync_weapon")
			_sg = p.call("current_weapon")
			print("[weapons] shotgun: pellets=%s spread=%s dmg=%s rate=%s ammo=%s" % [
				str(_sg.get("pellets")), str(_sg.get("spread_deg")), str(_sg.get("damage")),
				str(_sg.get("fire_rate")), str(p.get("ammo"))])
			_check(int(_sg.get("pellets")) > 1, "the shotgun fires several pellets")
			_check(float(_sg.get("spread_deg")) > 0.0, "the shotgun pellets spread")
			_check(not bool(_sg.get("infinite_ammo")), "the shotgun has limited ammo")
			_check("SHOTGUN" in str(ui._ammo_lbl.text), "HUD shows SHOTGUN when selected")

			var effects: Node3D = _main.get("effects_root")
			var before := effects.get_child_count()
			var ammo_before := int(p.get("ammo"))
			p.set("touch_fire", true)
			_marks["tracers_before"] = before
			_marks["ammo_before"] = ammo_before
			_phase = 1
			_wait = 0
		1:
			_wait += 1
			if _wait < 4:
				return false
			p.set("touch_fire", false)
			var effects: Node3D = _main.get("effects_root")
			var made := effects.get_child_count() - int(_marks["tracers_before"])
			var ammo_used := int(_marks["ammo_before"]) - int(p.get("ammo"))
			print("[weapons] shotgun shot: %d tracers, ammo -%d" % [made, ammo_used])
			_check(made >= 6, "one shotgun trigger pull fires 6 pellets (tracers)")
			_check(ammo_used == 1, "a shotgun shot uses exactly one shell")
			_check(str(ui._ammo_lbl.text).ends_with(str(p.get("ammo"))),
				"HUD ammo count follows the shotgun")

			# Machine gun: fast, weak, limited.
			p.set("weapon_index", 2)
			p.call("_sync_weapon")
			_mg = p.call("current_weapon")
			print("[weapons] machine gun: dmg=%s rate=%s ammo=%s" % [
				str(_mg.get("damage")), str(_mg.get("fire_rate")), str(p.get("ammo"))])
			_check(float(_mg.get("fire_rate")) < float(_sg.get("fire_rate")),
				"the machine gun fires faster than the shotgun")
			_check(float(_mg.get("damage")) < float(_sg.get("damage")),
				"the machine gun does less damage per shot")
			_check(not bool(_mg.get("infinite_ammo")), "the machine gun has limited ammo")
			_check("MACHINE GUN" in str(ui._ammo_lbl.text), "HUD shows MACHINE GUN when selected")

			# Fire-rate: count shots over ~0.5 s of holding the trigger.
			_check(bool(p.get("alive")), "player is still alive during the weapon checks")
			p.set("_fire_cd", 0.0)  # clear the shotgun cooldown so the burst starts now
			_marks["shots0"] = int(p.get("shots_fired"))
			p.set("touch_fire", true)
			_phase = 2
			_wait = 0
		2:
			_wait += 1
			if _wait < 30:
				return false
			p.set("touch_fire", false)
			var shots := int(p.get("shots_fired")) - int(_marks["shots0"])
			print("[weapons] machine gun fired %d shots in ~0.5s" % shots)
			_check(shots >= 3, "the machine gun is full auto (3+ shots in half a second)")

			# Ammo pickups refill every limited gun.
			p.get("ammo_pools")["shotgun"] = 0
			p.get("ammo_pools")["machinegun"] = 0
			p.call("_sync_weapon")
			var gained := int(p.call("add_ammo_pickup"))
			print("[weapons] pickup added %d rounds: shotgun=%s mg=%s" % [
				gained, str(p.get("ammo_pools")["shotgun"]), str(p.get("ammo_pools")["machinegun"])])
			_check(int(p.get("ammo_pools")["shotgun"]) > 0, "an ammo pickup refills the shotgun")
			_check(int(p.get("ammo_pools")["machinegun"]) > 0, "an ammo pickup refills the machine gun")
			_check(str(ui._ammo_lbl.text).ends_with(str(p.get("ammo"))),
				"HUD updates after the pickup")

			# Switching weapons through the on-screen button.
			_marks["weapon_before"] = str(p.call("current_weapon").get("display_name"))
			var pos: Vector2 = touch.switch_center
			var e := InputEventScreenTouch.new()
			e.position = pos
			e.pressed = true
			e.index = 3
			get_root().push_input(e, true)
			_phase = 3
			_wait = 0
		3:
			_wait += 1
			if _wait < 3:
				return false
			var after := str(p.call("current_weapon").get("display_name"))
			print("[weapons] switch button: %s -> %s" % [str(_marks["weapon_before"]), after])
			_check(after != str(_marks["weapon_before"]), "the switch button cycles the weapon")
			_check(str(touch.weapon_label) == after, "the switch button shows the weapon in hand")
			var rel := InputEventScreenTouch.new()
			rel.position = Vector2(touch.switch_center)
			rel.pressed = false
			rel.index = 3
			get_root().push_input(rel, true)
			print("[weapons] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
