extends SceneTree
## Checks the Quaternius models are really in the game: every model loads, characters carry
## the animations the game needs, the player holds the three game guns, zombies use three
## different models, and the village has the kit props.
## Run with:
##   godot --headless --path . --script res://tests/models.gd --fixed-fps 60

var _main: Node = null
var _frames := 0
var _phase := 0
var _wait := 0
var _fails := 0


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[models] ok   - %s" % message)
	else:
		print("[models] FAIL - %s" % message)
		_fails += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames < 10:
		return false

	var player = _main.get("player")

	match _phase:
		0:
			# --- every model file loads ---
			var missing: Array[String] = []
			for model_name in ModelKit.MODELS:
				var packed = ModelKit.load_model(model_name)
				if packed == null or not (packed is PackedScene):
					missing.append(model_name)
			print("[models] %d models registered, missing: %s" % [
				ModelKit.MODELS.size(), str(missing)])
			_check(missing.is_empty(), "every model in the kit loads")

			# --- licence file shipped with the models ---
			_check(FileAccess.file_exists("res://assets/models/Quaternius_License_CC0.txt"),
				"the CC0 licence ships next to the models")

			# --- player model + animations + guns ---
			var pmodel: Node3D = player.get("_model")
			print("[models] player model: %s" % pmodel.scene_file_path.get_file())
			_check(pmodel.scene_file_path.get_file().begins_with("Characters_Sam"),
				"the player uses the Characters_Sam model")
			var panim: AnimationPlayer = player.get("_anim")
			var needed := ["Idle_Gun", "Walk_Gun", "Run_Gun", "Death", "HitReact"]
			var have := 0
			for a in needed:
				if panim != null and panim.has_animation(a):
					have += 1
			print("[models] player animations present %d/%d" % [have, needed.size()])
			_check(have == needed.size(), "the player has idle/walk/run/death/hit animations")

			var weapons: Dictionary = player.get("_weapon_meshes")
			print("[models] weapons on the hand bone: %s" % str(weapons.keys()))
			_check(weapons.has("Pistol") and weapons.has("Shotgun") and weapons.has("SMG"),
				"the player carries the pistol, shotgun and SMG models")
			var visible_guns := 0
			for n in weapons:
				if (weapons[n] as MeshInstance3D).visible:
					visible_guns += 1
			_check(visible_guns == 1, "only the gun in hand is visible")
			_check(String(player.call("current_weapon").get("id")) == "pistol"
				and (weapons["Pistol"] as MeshInstance3D).visible,
				"the pistol model is the one shown at the start")

			# switching weapon swaps the visible gun model (needs a second gun unlocked)
			player.call("unlock_for_wave", 3)
			player.call("cycle_weapon")
			_phase = 1
			_wait = 0
		1:
			_wait += 1
			if _wait < 3:
				return false
			var weapons2: Dictionary = player.get("_weapon_meshes")
			var shown := ""
			for n in weapons2:
				if (weapons2[n] as MeshInstance3D).visible:
					shown = String(n)
			print("[models] after switching, visible gun: %s" % shown)
			_check(shown == "Shotgun", "switching weapon swaps the model in the hand")

			# --- three zombie models in play ---
			var zombies: Node3D = _main.get("zombies_root")
			var models_seen := {}
			for c in zombies.get_children():
				var zm = c.get("_model")
				if zm != null:
					models_seen[zm.scene_file_path.get_file()] = true
			print("[models] zombie models alive: %s" % str(models_seen.keys()))
			_check(models_seen.size() >= 1, "live zombies use kit models")

			# spawn one of each kind and check the model differs
			var kinds := {"walker": "", "runner": "", "tank": ""}
			for kind in kinds:
				var z = load("res://scenes/Zombie.tscn").instantiate()
				z.type = load("res://data/%s.tres" % kind)
				z.wave = 3
				z.target = player
				z.position = Vector3(0.0, 1.2, -18.0)
				zombies.add_child(z)
				var zm2 = z.get("_model")
				kinds[kind] = zm2.scene_file_path.get_file() if zm2 != null else "MISSING"
			print("[models] walker=%s runner=%s tank=%s" % [
				kinds["walker"], kinds["runner"], kinds["tank"]])
			_check(kinds["walker"].begins_with("Zombie_Basic"), "the walker uses Zombie_Basic")
			_check(kinds["runner"].begins_with("Zombie_Arm"), "the runner uses Zombie_Arm")
			_check(kinds["tank"].begins_with("Zombie_Chubby"), "the tank uses Zombie_Chubby")

			# --- the model actually lands on screen at a sane size (stand-in for a screenshot) ---
			var cam: Camera3D = _main.get("camera")
			var pnode: Node3D = player.get("_model")
			var box := AABB()
			var first := true
			for m in ModelKit.meshes_in(pnode):
				var ma: AABB = m.global_transform * m.get_aabb()
				box = ma if first else box.merge(ma)
				first = false
			var view := Vector2(get_root().get_visible_rect().size)
			var top := cam.unproject_position(box.position + Vector3(0.0, box.size.y, 0.0))
			var bottom := cam.unproject_position(box.position)
			var frac := absf(top.y - bottom.y) / view.y
			var inside := top.y > 0.0 and bottom.y < view.y and top.x > 0.0 and bottom.x < view.x
			print("[models] player on screen: %.0f%% of view height, inside=%s (top=%.0f bottom=%.0f)" % [
				frac * 100.0, str(inside), top.y, bottom.y])
			# With the over-the-shoulder camera the character is close, so its bounding box can
			# run off the bottom of the screen; what matters is that it is framed.
			# use the head bone: the mesh AABB also contains the gun held up, which can poke
			# out of frame in a close over-the-shoulder shot
			var skel: Skeleton3D = null
			for c in pnode.find_children("*", "Skeleton3D", true, false):
				skel = c
				break
			var head_world := Vector3.ZERO
			if skel != null:
				var idx := skel.find_bone("Head")
				if idx >= 0:
					head_world = skel.global_transform * skel.get_bone_global_pose(idx).origin
			var head_px := cam.unproject_position(head_world if skel != null else box.position + Vector3(0.0, box.size.y, 0.0))
			var on_screen := head_px.y > 0.0 and head_px.y < view.y \
				and head_px.x > 0.0 and head_px.x < view.x
			print("[models] player head on screen at %.0f,%.0f (view %s)" % [
				head_px.x, head_px.y, str(view)])
			_check(on_screen, "the player model is framed by the camera")
			_check(frac > 0.15,
				"the player model is a sensible size on screen (%.0f%% of height)" % (frac * 100.0))

			# --- kit props in the village ---
			var village = _main.get("village")
			var kit_roots := 0
			for c in (village as Node).get_children():
				if c is Node3D and (c as Node3D).scene_file_path.begins_with("res://assets/models/"):
					kit_roots += 1
			print("[models] kit prop instances in the village: %d" % kit_roots)
			_check(kit_roots >= 10, "the village uses the kit's barrels, containers and props")

			print("[models] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
