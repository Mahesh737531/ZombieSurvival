extends SceneTree
## Feet on the ground: for the player and every zombie type, the model's lowest point must sit
## on the floor (y = 0) once the body has settled, and the capsule must line up with it.
## Run with:
##   godot --headless --path . --script res://tests/foot_height.gd --fixed-fps 60

const TOLERANCE := 0.04

var _main: Node = null
var _frames := 0
var _fails := 0
var _subjects: Array = []


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[feet] ok   - %s" % message)
	else:
		print("[feet] FAIL - %s" % message)
		_fails += 1


func _model_aabb(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m in ModelKit.meshes_in(node):
		var a: AABB = m.global_transform * m.get_aabb()
		box = a if first else box.merge(a)
		first = false
	return box


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames == 10:
		var player = _main.get("player")
		var zombies_root = _main.get("zombies_root")
		_subjects.append(["player", player])
		var i := 0
		for kind in ["walker", "runner", "tank"]:
			var z = load("res://scenes/Zombie.tscn").instantiate()
			z.type = load("res://data/%s.tres" % kind)
			z.wave = 1
			z.target = null  # stand still so we measure the rest pose, not a walk cycle
			z.position = Vector3(4.0 + i * 3.0, 1.2, 4.0)
			zombies_root.add_child(z)
			_subjects.append([kind, z])
			i += 1
		return false

	# Let gravity settle everyone, then measure.
	if _frames < 120:
		return false

	for subject in _subjects:
		var label: String = subject[0]
		var body: Node3D = subject[1]
		if body == null or not is_instance_valid(body):
			_check(false, "%s is still in the scene" % label)
			continue
		var model: Node3D = body.get("_model")
		if model == null:
			_check(false, "%s has a model" % label)
			continue
		var aabb := _model_aabb(model)
		var feet := aabb.position.y
		var body_y := body.global_position.y
		var cs: CollisionShape3D = null
		for c in body.find_children("*", "CollisionShape3D", true, false):
			cs = c as CollisionShape3D
			break
		if cs == null or not (cs.shape is CapsuleShape3D):
			_check(false, "%s has a capsule collider" % label)
			continue
		var cap: CapsuleShape3D = cs.shape
		var capsule_bottom := cs.global_position.y - cap.height * 0.5
		print("[feet] %-7s body_y=%.3f  model_feet=%.3f  model_top=%.3f  capsule_bottom=%.3f" % [
			label, body_y, feet, aabb.position.y + aabb.size.y, capsule_bottom])
		_check(absf(feet) < TOLERANCE,
			"%s feet touch the ground (feet at %.3f m)" % [label, feet])
		_check(absf(capsule_bottom) < TOLERANCE,
			"%s capsule bottom is on the ground (%.3f m)" % [label, capsule_bottom])
		_check(absf(feet - capsule_bottom) < TOLERANCE,
			"%s model and capsule agree on the ground line" % label)

	# The navigation mesh must sit on the same ground line as the visible floor.
	var map: RID = (_main.get("world") as Node3D).get_world_3d().navigation_map
	var ppos: Vector3 = (_main.get("player") as Node3D).global_position
	var nav_point := NavigationServer3D.map_get_closest_point(map, Vector3(ppos.x, 0.0, ppos.z))
	print("[feet] navmesh height at the player: %.3f (visible floor 0.000)" % nav_point.y)
	_check(absf(nav_point.y) < 0.1, "the navigation mesh is on the ground line")

	print("[feet] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true
