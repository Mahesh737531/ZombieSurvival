extends SceneTree
var _m: Node
var _f := 0
var _z: Node = null
func _initialize() -> void:
	_m = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_m)
func _process(_d: float) -> bool:
	_f += 1
	if _f == 5:
		_m.call("start_game")
	if _f == 10:
		_z = load("res://scenes/Zombie.tscn").instantiate()
		_z.type = load("res://data/walker.tres")
		_z.wave = 1
		_z.target = null
		_z.position = Vector3(5.0, 1.2, 5.0)
		_m.get("zombies_root").add_child(_z)
		print("[d] spawned at %s" % str((_z as Node3D).global_position))
	if _f > 10 and _f <= 22 and is_instance_valid(_z):
		print("[d] f=%d y=%.3f vy=%.2f floor=%s" % [_f, (_z as Node3D).global_position.y,
			(_z as CharacterBody3D).velocity.y, str(_z.is_on_floor())])
	if _f > 24:
		return true
	return false
