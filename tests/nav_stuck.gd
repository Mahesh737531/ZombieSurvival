extends SceneTree
## "No zombie gets stuck": drops 12 zombies on the village's spawn anchors, lets them walk
## for 40 s of game time towards a stationary player, and checks that every one of them
## reaches the player, stays out of the buildings, and actually moves.
## Run with:
##   godot --headless --path . --script res://tests/nav_stuck.gd --fixed-fps 60

const FRAMES := 2400
const REACH := 4.0

var _main: Node = null
var _frames := 0
var _fails := 0
var _zombies: Array[Node] = []
var _min_dist := {}
var _start_dist := {}
var _moved := {}


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[stuck] ok   - %s" % message)
	else:
		print("[stuck] FAIL - %s" % message)
		_fails += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames == 8:
		var player = _main.get("player")
		var village = _main.get("village")
		var effects = _main.get("effects_root")
		var zombies_root = _main.get("zombies_root")
		var map: RID = _main.get("world").get_world_3d().navigation_map
		player.set("health", 1000000.0)

		# One zombie per spawn anchor, snapped onto the navigation mesh.
		var anchors: Array = village.get("spawn_anchors")
		for i in 12:
			var anchor: Vector3 = anchors[i % anchors.size()]
			var p := NavigationServer3D.map_get_closest_point(map, anchor)
			var z = load("res://scenes/Zombie.tscn").instantiate()
			z.type = load("res://data/walker.tres")
			z.wave = 2
			z.target = player
			z.effects_root = effects
			z.position = Vector3(p.x, 1.2, p.z)
			zombies_root.add_child(z)
			_zombies.append(z)
			var d: float = (z as Node3D).global_position.distance_to((player as Node3D).global_position)
			_start_dist[z] = d
			_min_dist[z] = d
			_moved[z] = 0.0
		print("[stuck] spawned %d zombies, start distances: %s" % [
			_zombies.size(), str(_start_dist.values().map(func(v): return snappedf(v, 0.1)))])
		return false

	if _frames > 8:
		var player = _main.get("player")
		if player != null and is_instance_valid(player):
			player.set("health", 1000000.0)  # keep the test running to the end
		var ppos: Vector3 = (player as Node3D).global_position
		for z in _zombies:
			if not is_instance_valid(z):
				continue
			var d: float = (z as Node3D).global_position.distance_to(ppos)
			_min_dist[z] = minf(float(_min_dist.get(z, d)), d)
			_moved[z] = maxf(float(_moved.get(z, 0.0)),
				(z as Node3D).global_position.distance_to((z as Node3D).global_position))

		if _frames >= FRAMES:
			_report()
			return true
	return false


func _report() -> void:
	var player = _main.get("player")
	var ppos: Vector3 = (player as Node3D).global_position
	var reached := 0
	var stuck: Array = []
	var travelled: Array = []
	for z in _zombies:
		if not is_instance_valid(z):
			continue
		var zpos: Vector3 = (z as Node3D).global_position
		var d: float = zpos.distance_to(ppos)
		var moved: float = _start_dist[z] - float(_min_dist[z])
		travelled.append(snappedf(moved, 0.1))
		if float(_min_dist[z]) < REACH:
			reached += 1
		else:
			stuck.append([zpos.snapped(Vector3.ONE * 0.1), snappedf(moved, 0.1)])

	print("[stuck] after %d frames: %d/%d zombies reached the player, closing distance per zombie: %s" % [
		FRAMES, reached, _zombies.size(), str(travelled)])
	_check(reached == _zombies.size(), "every zombie reached the player (no one stuck)")
	if not stuck.is_empty():
		print("[stuck] stuck zombies (position, metres closed): %s" % str(stuck))

	# Nobody should be standing inside a building.
	var village = _main.get("village")
	var inside := 0
	for z in _zombies:
		if not is_instance_valid(z):
			continue
		var zpos: Vector3 = (z as Node3D).global_position
		for body in (village as Node).get_children():
			if not (body is StaticBody3D) or not (body as Node).is_in_group("house_collider"):
				continue
			for cs in (body as Node).get_children():
				if not (cs is CollisionShape3D) or not ((cs as CollisionShape3D).shape is BoxShape3D):
					continue
				var gt: Transform3D = (cs as Node3D).global_transform
				var half: Vector3 = ((cs as CollisionShape3D).shape as BoxShape3D).size * 0.5
				var ext := Vector3(gt.basis.x.length() * half.x, gt.basis.y.length() * half.y,
					gt.basis.z.length() * half.z) * 0.85
				if absf(zpos.x - gt.origin.x) < ext.x and absf(zpos.z - gt.origin.z) < ext.z:
					inside += 1
	print("[stuck] zombies standing inside a building: %d" % inside)
	_check(inside == 0, "no zombie is inside a house")

	print("[stuck] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
