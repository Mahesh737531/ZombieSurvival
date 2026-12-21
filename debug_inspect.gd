extends SceneTree

func _init() -> void:
	var paths := [
		"res://assets/models/Maria.fbx",
		"res://assets/models/animations/Standing_Idle.fbx",
		"res://assets/models/animations/Walking.fbx",
		"res://assets/models/animations/Running.fbx",
		"res://assets/models/animations/Jumping.fbx",
	]
	for path in paths:
		print("=== ", path)
		var ps = load(path)
		if ps == null:
			print("  LOAD FAILED")
			continue
		var inst = ps.instantiate()
		_print_tree(inst, "  ")
		var aps: Array = inst.find_children("*", "AnimationPlayer", true, false)
		for ap_node in aps:
			var ap: AnimationPlayer = ap_node as AnimationPlayer
			print("  ANIMPLAYER path=", ap.get_path(), " parent=", ap.get_parent().get_path())
			for n in ap.get_animation_list():
				var a := ap.get_animation(String(n))
				if a == null:
					continue
				print("  ANIM ", n, " len=", a.length, " tracks=", a.get_track_count())
				for i in range(mini(a.get_track_count(), 12)):
					print("    TRACK ", i, " path=", a.track_get_path(i), " type=", a.track_get_type(i))
		inst.free()
	quit()

func _print_tree(node: Node, prefix: String) -> void:
	print(prefix, node.name, " [", node.get_class(), "]")
	for c in node.get_children():
		_print_tree(c, prefix + "  ")
