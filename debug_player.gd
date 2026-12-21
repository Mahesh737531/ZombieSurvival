extends SceneTree

var _main: Node
var _player: Node
var _skel: Skeleton3D
var _frames := 0

func _init() -> void:
	_main = load("res://Main.tscn").instantiate()
	root.add_child(_main)
	_player = _main.get_node("Player")
	_skel = _player.find_child("Skeleton3D", true, false) as Skeleton3D
	var ap = _player.get("_anim")
	print("DBG setup player=", _player, " skel=", _skel)
	print("DBG anims=", ap.get_animation_list(), " has_idle=", ap.has_animation("idle"), " has_clips_idle=", ap.has_animation("clips/idle"))

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 2:
		_dump("frame2")
	if _frames == 20:
		_dump("frame20")
		return true
	return false

func _dump(tag: String) -> void:
	var ap = _player.get("_anim")
	var cur = ap.get("current_animation")
	print("DBG ", tag, " current=", cur, " playing=", ap.is_playing(),
		" pos=", ap.get("current_animation_position"))
	if _skel != null:
		print("DBG ", tag, " hips_rot=", _skel.get_bone_pose_rotation(0),
			" hips_pos=", _skel.get_bone_pose_position(0))
