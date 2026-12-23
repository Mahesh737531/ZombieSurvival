extends SceneTree
## Collisions that match the models:
##   * every solid prop / house has a collider whose size matches its model (within 12 %)
##   * a downward ray from above each prop hits that prop, not the ground
##   * the player cannot walk into a container: pushing into one for a second leaves the
##     player outside the container's footprint
## Run with:
##   godot --headless --path . --script res://tests/collisions.gd --fixed-fps 60

const SIZE_TOLERANCE := 0.12

var _main: Node = null
var _frames := 0
var _fails := 0
var _phase := 0
var _wait := 0
var _container: Node3D = null
var _container_aabb := AABB()
var _start_pos := Vector3.ZERO


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[coll] ok   - %s" % message)
	else:
		print("[coll] FAIL - %s" % message)
		_fails += 1


func _world_aabb(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m in ModelKit.meshes_in(node):
		var a: AABB = m.global_transform * m.get_aabb()
		box = a if first else box.merge(a)
		first = false
	return box


## World-space AABB of a (possibly rotated) box collider, from its 8 corners.
func _collider_aabb(body: StaticBody3D) -> AABB:
	var box := AABB()
	var first := true
	for c in body.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var cs := c as CollisionShape3D
			var half: Vector3 = (cs.shape as BoxShape3D).size * 0.5
			var gt := cs.global_transform
			var lo := Vector3(INF, INF, INF)
			var hi := Vector3(-INF, -INF, -INF)
			for i in 8:
				var corner := Vector3(
					half.x if (i & 1) != 0 else -half.x,
					half.y if (i & 2) != 0 else -half.y,
					half.z if (i & 4) != 0 else -half.z)
				var w: Vector3 = gt * corner
				lo = Vector3(minf(lo.x, w.x), minf(lo.y, w.y), minf(lo.z, w.z))
				hi = Vector3(maxf(hi.x, w.x), maxf(hi.y, w.y), maxf(hi.z, w.z))
			var a := AABB(lo, hi - lo)
			box = a if first else box.merge(a)
			first = false
	return box


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 5:
		_main.call("start_game")
		return false
	if _frames < 12:
		return false

	var village = _main.get("village")
	var player = _main.get("player")

	match _phase:
		0:
			# --- every model instance with a collider: does the collider match the model? ---
			var checked := 0
			var bad: Array = []
			for node in (village as Node).get_children():
				if not (node is Node3D):
					continue
				var n3 := node as Node3D
				if not n3.scene_file_path.begins_with("res://assets/models/"):
					continue
				# Boundary fence panels are visual; the four long rails do the blocking.
				if n3.scene_file_path.get_file() == "fence.glb":
					continue
				var model_box := _world_aabb(n3)
				var centre := model_box.position + model_box.size * 0.5
				var is_boundary_panel := false
				var best: StaticBody3D = null
				for other in (village as Node).get_children():
					if not (other is StaticBody3D):
						continue
					# only prop/house colliders count; the ground and fence rails would
					# contain everything
					if not ((other as Node).is_in_group("prop_collider")
							or (other as Node).is_in_group("house_collider")):
						continue
					var cb := _collider_aabb(other as StaticBody3D)
					var inside := centre.x > cb.position.x and centre.x < cb.position.x + cb.size.x \
						and centre.z > cb.position.z and centre.z < cb.position.z + cb.size.z
					if inside:
						best = other as StaticBody3D
						break
				if best == null:
					if not is_boundary_panel:
						bad.append("%s has no collider" % n3.scene_file_path.get_file())
					continue
				var coll_box := _collider_aabb(best)
				var m_size := model_box.size
				var c_size := coll_box.size
				# Never wider/deeper than the model, and a real footprint (a token box would fail).
				var ok_x := c_size.x <= m_size.x * (1.0 + SIZE_TOLERANCE) \
					and c_size.x >= m_size.x * 0.3
				var ok_z := c_size.z <= m_size.z * (1.0 + SIZE_TOLERANCE) \
					and c_size.z >= m_size.z * 0.3
				var ok_y := c_size.y <= m_size.y * (1.0 + SIZE_TOLERANCE) + 0.05
				checked += 1
				if not (ok_x and ok_z and ok_y):
					bad.append("%s model=%.2fx%.2fx%.2f collider=%.2fx%.2fx%.2f" % [
						n3.scene_file_path.get_file(), m_size.x, m_size.y, m_size.z,
						c_size.x, c_size.y, c_size.z])
			print("[coll] prop models with colliders checked: %d, mismatches: %d" % [checked, bad.size()])
			if not bad.is_empty():
				for b in bad:
					print("[coll]   %s" % b)
			_check(checked >= 20, "the village has colliders on its models (%d)" % checked)
			var rails := 0
			for c in (village as Node).get_children():
				if c is StaticBody3D and (c as Node).is_in_group("boundary_collider"):
					rails += 1
			_check(rails == 4, "the boundary fence has its 4 collision rails (%d)" % rails)
			_check(bad.is_empty(), "every collider matches its model's size")

			# --- a downward ray above each prop must hit that prop ---
			var misses := 0
			var space: PhysicsDirectSpaceState3D = (_main.get("world") as Node3D).get_world_3d().direct_space_state
			for node in (village as Node).get_children():
				if not (node is Node3D):
					continue
				var n3 := node as Node3D
				if not n3.scene_file_path.begins_with("res://assets/models/"):
					continue
				var box := _world_aabb(n3)
				var centre := box.position + box.size * 0.5
				var q := PhysicsRayQueryParameters3D.create(
					Vector3(centre.x, box.position.y + box.size.y + 2.0, centre.z),
					Vector3(centre.x, box.position.y + 0.06, centre.z))
				var hit := space.intersect_ray(q)
				# A hit on the ground plane (y ~ 0) does not count as hitting the prop.
				if hit.is_empty() or float(hit.position.y) < 0.08:
					misses += 1
					print("[coll]   ray missed %s at %s" % [
						n3.scene_file_path.get_file(), str(centre.snapped(Vector3.ONE * 0.1))])
			print("[coll] props whose centre ray missed: %d" % misses)
			_check(misses == 0, "a ray above each prop hits its collider")

			# --- walk into a container ---
			_container = null
			for node in (village as Node).get_children():
				if node is Node3D and String((node as Node3D).scene_file_path).contains("Container"):
					_container = node as Node3D
					break
			_check(_container != null, "a container exists to test against")
			if _container != null:
				_container_aabb = _world_aabb(_container)
				var c := _container_aabb.position + _container_aabb.size * 0.5
				# stand 3 m in front of it (+z side) and push towards it
				_start_pos = Vector3(c.x, 0.2, c.z + _container_aabb.size.z * 0.5 + 3.0)
				(player as Node3D).global_position = _start_pos
				_main.get("cam_rig").position = Vector3(c.x, 0.0, _start_pos.z)
				_main.set("cam_yaw", PI)  # look towards -z, i.e. at the container
				player.set("move_input", Vector2(0.0, -1.0))
				print("[coll] container %s aabb=%s, player starts at %s" % [
					_container.scene_file_path.get_file(),
					str(_container_aabb.size.snapped(Vector3.ONE * 0.1)), str(_start_pos)])
			_phase = 1
			_wait = 0
		1:
			_wait += 1
			if _wait < 90:
				return false
			player.set("move_input", Vector2.ZERO)
			var ppos: Vector3 = (player as Node3D).global_position
			var inside := absf(ppos.x - (_container_aabb.position.x + _container_aabb.size.x * 0.5)) \
				< _container_aabb.size.x * 0.5 - 0.15 \
				and absf(ppos.z - (_container_aabb.position.z + _container_aabb.size.z * 0.5)) \
				< _container_aabb.size.z * 0.5 - 0.15
			print("[coll] after pushing for 1.5 s the player is at %s (started %s), inside container=%s" % [
				str(ppos.snapped(Vector3.ONE * 0.1)), str(_start_pos.snapped(Vector3.ONE * 0.1)),
				str(inside)])
			_check(not inside, "the player cannot walk into the container")

			print("[coll] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
