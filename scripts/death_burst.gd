class_name DeathBurst
extends Node3D
## Cheap death effect: a few small cubes fly out, shrink and fade, then the node frees
## itself. Purely cosmetic - no physics bodies, no collision.

var color := Color(0.36, 0.55, 0.28)
var pieces := 5
var spread := 1.6
var lifetime := 0.35


static func spawn(parent: Node3D, at: Vector3, tint: Color, size: float = 1.0) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var burst := DeathBurst.new()
	burst.color = tint
	burst.spread = 1.2 + 0.6 * size
	burst.position = at
	parent.add_child(burst)


func _ready() -> void:
	for i in pieces:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := randf_range(0.1, 0.2)
		bm.size = Vector3(s, s, s)
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = m
		mi.position = Vector3(randf_range(-0.2, 0.2), randf_range(0.0, 0.6), randf_range(-0.2, 0.2))
		add_child(mi)

		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(0.4, 1.3), randf_range(-1.0, 1.0))
		if dir.length() < 0.01:
			dir = Vector3.UP
		dir = dir.normalized()

		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "position", mi.position + dir * spread, lifetime) \
			.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(mi, "scale", Vector3.ZERO, lifetime)
		tw.tween_property(m, "albedo_color:a", 0.0, lifetime)

	var kill := create_tween()
	kill.tween_interval(lifetime + 0.05)
	kill.tween_callback(queue_free)
