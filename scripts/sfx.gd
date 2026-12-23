class_name Sfx
extends Node
## Audio: one looping music track plus a small round-robin pool for effects.
## Every sound is synthesised by tools/make_audio.py in this project (see README).

const STREAMS := {
	# guns (CC-BY 3.0, Michel Baradari - edited: trimmed, normalised, bass + tail added)
	"gun_pistol": preload("res://audio/gun_pistol.ogg"),
	"gun_shotgun": preload("res://audio/gun_shotgun.ogg"),
	"gun_machinegun": preload("res://audio/gun_machinegun.ogg"),
	"gun_reload": preload("res://audio/gun_reload.ogg"),
	# footsteps (CC0, Fantozzi): 6 stone takes for roads, 6 sand takes elsewhere
	"foot_stone_1": preload("res://audio/foot_stone_1.ogg"),
	"foot_stone_2": preload("res://audio/foot_stone_2.ogg"),
	"foot_stone_3": preload("res://audio/foot_stone_3.ogg"),
	"foot_stone_4": preload("res://audio/foot_stone_4.ogg"),
	"foot_stone_5": preload("res://audio/foot_stone_5.ogg"),
	"foot_stone_6": preload("res://audio/foot_stone_6.ogg"),
	"foot_sand_1": preload("res://audio/foot_sand_1.ogg"),
	"foot_sand_2": preload("res://audio/foot_sand_2.ogg"),
	"foot_sand_3": preload("res://audio/foot_sand_3.ogg"),
	"foot_sand_4": preload("res://audio/foot_sand_4.ogg"),
	"foot_sand_5": preload("res://audio/foot_sand_5.ogg"),
	"foot_sand_6": preload("res://audio/foot_sand_6.ogg"),
	# zombies (CC0) - played through AudioStreamPlayer3D so nearer zombies are louder
	"zomb_growl": preload("res://audio/zomb_growl.ogg"),
	"zomb_attack": preload("res://audio/zomb_attack.ogg"),
	"zomb_damage": preload("res://audio/zomb_damage.ogg"),
	"zomb_death": preload("res://audio/zomb_death.ogg"),
	# still the synthesised set
	"pickup": preload("res://audio/pickup.wav"),
	"hurt": preload("res://audio/hurt.wav"),
	"wave": preload("res://audio/wave.wav"),
	"gameover": preload("res://audio/gameover.wav"),
	"empty": preload("res://audio/empty.wav"),
	"click": preload("res://audio/click.wav"),
}

const MUSIC := preload("res://audio/music.ogg")
const POOL_SIZE := 12
const MUSIC_BUS := "Music"
const SFX_BUS := "SFX"

var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _last_growl_ms := 0
## 3D sounds are parented here (set by Main) so they are positioned in the world.
var spatial_root: Node3D = null
var _spatial_pool: Array[AudioStreamPlayer3D] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = SFX_BUS
		add_child(p)
		_pool.append(p)
	_start_music()
	apply_volumes()


## Decodes every stream once at -80 dB. OGG/Vorbis is decoded on first play, which used to make
## the very first shot of the game stutter.
func warmup() -> void:
	var warm := AudioStreamPlayer.new()
	warm.bus = SFX_BUS
	add_child(warm)
	warm.volume_db = -80.0
	for key in STREAMS:
		warm.stream = STREAMS[key]
		warm.play()
		warm.stop()
	warm.stream = null
	# one 3D player too, so its voice setup is done before the first zombie growls
	if spatial_root != null and _spatial_pool.is_empty():
		var p3 := AudioStreamPlayer3D.new()
		p3.bus = SFX_BUS
		p3.max_distance = 28.0
		p3.unit_size = 7.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		spatial_root.add_child(p3)
		_spatial_pool.append(p3)


func _ensure_buses() -> void:
	for bus_name in [MUSIC_BUS, SFX_BUS]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _start_music() -> void:
	_music = AudioStreamPlayer.new()
	_music.bus = MUSIC_BUS
	var stream: AudioStream = MUSIC.duplicate()
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var w := stream as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * float(w.mix_rate))
	_music.stream = stream
	add_child(_music)
	_music.play()


func apply_volumes() -> void:
	_set_bus_volume(MUSIC_BUS, Settings.music_volume)
	_set_bus_volume(SFX_BUS, Settings.sound_volume)


func _set_bus_volume(bus_name: String, value: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var v := clampf(value, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, v <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.001)))


## Plays a sound at a world position through AudioStreamPlayer3D, so it gets quieter with
## distance and pans with the camera. Falls back to the 2D pool if no 3D root is set.
func play_3d(sound: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0,
		max_distance: float = 28.0, unit_size: float = 7.0) -> void:
	if not STREAMS.has(sound) or spatial_root == null:
		play(sound, volume_db, pitch)
		return
	var p: AudioStreamPlayer3D = null
	for cand in _spatial_pool:
		if not cand.playing:
			p = cand
			break
	if p == null:
		if _spatial_pool.size() >= 16:
			p = _spatial_pool[0]
		else:
			p = AudioStreamPlayer3D.new()
			p.bus = SFX_BUS
			p.max_distance = max_distance
			p.unit_size = unit_size
			p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			spatial_root.add_child(p)
			_spatial_pool.append(p)
	p.global_position = pos
	p.stream = STREAMS[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()


func play(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if not STREAMS.has(sound):
		return
	if _pool.is_empty():
		return
	# Zombie growls come from up to 30 bodies at once: keep them sparse.
	if sound == "growl":
		var now := Time.get_ticks_msec()
		if now - _last_growl_ms < 900:
			return
		_last_growl_ms = now
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = STREAMS[sound]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
