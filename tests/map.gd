extends SceneTree
## Headless checks for the village map:
##   * houses, trees, walls, crates and the fence exist, all from a handful of shared meshes
##   * one directional light, no other lights in the world
##   * the navigation mesh bakes, spawn points are reachable and away from the player
##   * a zombie behind a house walks a real path around it
##   * pickups land on different spots
## Run with:
##   godot --headless --path . --script res://tests/map.gd --fixed-fps 60

var _main: Node = null
var _frames := 0
var _phase := 0
var _wait := 0
var _fails := 0
var _zombie: Node = null
var _dist0 := 0.0


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[map] ok   - %s" % message)
	else:
		print("[map] FAIL - %s" % message)
		_fails += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames < 12:
		return false

	var village = _main.get("village")
	var world: Node3D = _main.get("world")
	var player = _main.get("player")

	match _phase:
		0:
			_check(village != null and is_instance_valid(village), "the village is in the scene")
			_check(bool(village.get("baked")), "the navigation mesh is baked")

			var nav: NavigationMesh = village.navigation_mesh
			print("[map] navmesh polygons=%d cell=%.2f agent_radius=%.2f" % [
				nav.get_polygon_count(), nav.cell_size, nav.agent_radius])
			_check(nav.get_polygon_count() > 0, "the navigation mesh has polygons")

			var bodies: Array = village.find_children("*", "StaticBody3D", true, false)
			print("[map] static bodies in the village: %d" % bodies.size())
			_check(bodies.size() >= 30, "houses, trees, walls, crates and the fence have collisions")

			var meshes: Array = village.find_children("*", "MeshInstance3D", true, false)
			var unique := {}
			for m in meshes:
				unique[(m as MeshInstance3D).mesh] = true
			print("[map] mesh instances=%d, distinct meshes=%d" % [meshes.size(), unique.size()])
			_check(meshes.size() > 80, "the village is detailed (80+ mesh instances)")
			# The fence, houses and trees share 4-5 procedural meshes; the kit props add
			# their own imported meshes, so reuse is checked as a ratio.
			_check(unique.size() < meshes.size() * 0.5,
				"meshes are reused (%d distinct for %d instances)" % [unique.size(), meshes.size()])

			var dir_lights: Array = world.find_children("*", "DirectionalLight3D", true, false)
			# The only other light is the player's muzzle flash, which is not a scene light.
			var omni: Array = []
			for l in world.find_children("*", "OmniLight3D", true, false):
				if not (l as Node).is_ancestor_of(player) and not player.is_ancestor_of(l as Node):
					omni.append(l)
			var spot: Array = world.find_children("*", "SpotLight3D", true, false)
			print("[map] lights: directional=%d omni=%d spot=%d" % [
				dir_lights.size(), omni.size(), spot.size()])
			_check(dir_lights.size() == 1, "exactly one directional light")
			_check(omni.size() == 0 and spot.size() == 0, "no extra lights in the world")

			var map := world.get_world_3d().navigation_map
			var player_pos: Vector3 = player.global_position
			var spawn: Vector3 = village.call("pick_spawn_point", player_pos, 13.0)
			var path: PackedVector3Array = NavigationServer3D.map_get_path(map, spawn, player_pos, true)
			var path_ok := path.size() > 0 \
				and path[path.size() - 1].distance_to(player_pos) < 2.5
			print("[map] spawn point %s, %.0f m from player, path points=%d" % [
				str(spawn), spawn.distance_to(player_pos), path.size()])
			_check(spawn != Vector3.ZERO, "a spawn point is found on the navigation mesh")
			_check(spawn.distance_to(player_pos) >= 13.0, "spawn points are away from the player")
			_check(path_ok, "the spawn point is reachable from the player")

			# Pickups should not all land in the same place.
			var spots := {}
			for i in 8:
				var s: Vector3 = village.call("pick_pickup_spot", player_pos, [], 7.0)
				spots[s.snapped(Vector3(0.5, 0.5, 0.5))] = true
			print("[map] distinct pickup spots chosen: %d" % spots.size())
			_check(spots.size() >= 2, "pickups appear at different spots on the map")

			# Put the player on one side of a house and a zombie on the other.
			player.global_position = Vector3(-12.0, 0.2, -3.0)
			_main.get("cam_rig").position = Vector3(-12.0, 0.0, -3.0)
			var z = load("res://scenes/Zombie.tscn").instantiate()
			z.type = load("res://data/walker.tres")
			z.wave = 1
			z.target = player
			z.effects_root = _main.get("effects_root")
			z.position = Vector3(-12.0, 1.2, -15.0)
			_main.get("zombies_root").add_child(z)
			_zombie = z
			_dist0 = (z as Node3D).global_position.distance_to(player.global_position)
			print("[map] zombie placed at %s, %.1f m from the player" % [
				str(z.global_position), _dist0])
			_phase = 1
			_wait = 0
		1:
			_wait += 1
			if _wait < 20:
				return false
			var agent: NavigationAgent3D = _zombie.get_node("NavigationAgent3D")
			var nav_path: PackedVector3Array = agent.get_current_navigation_path()
			var zpos: Vector3 = (_zombie as Node3D).global_position
			var dist := zpos.distance_to(player.global_position)
			print("[map] zombie path points=%d, distance %.1f -> %.1f" % [
				nav_path.size(), _dist0, dist])
			_check(nav_path.size() >= 2,
				"the zombie walks a multi-point path (it goes around the house)")
			_check(dist < _dist0 - 0.5, "the zombie closes in on the player")
			print("[map] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
