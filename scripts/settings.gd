class_name Settings
extends RefCounted
## Player settings, saved to user://settings.cfg. Static so any node can read them
## without an autoload.

const PATH := "user://settings.cfg"

const MUSIC_DEFAULT := 0.55
const SOUND_DEFAULT := 0.8
const SENS_DEFAULT := 1.0
const SENS_MIN := 0.25
const SENS_MAX := 2.5

static var music_volume := MUSIC_DEFAULT
static var sound_volume := SOUND_DEFAULT
static var camera_sensitivity := SENS_DEFAULT
static var _loaded := false


static func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		_loaded = true
		return
	music_volume = clampf(float(cf.get_value("audio", "music", MUSIC_DEFAULT)), 0.0, 1.0)
	sound_volume = clampf(float(cf.get_value("audio", "sound", SOUND_DEFAULT)), 0.0, 1.0)
	camera_sensitivity = clampf(float(cf.get_value("input", "camera_sensitivity", SENS_DEFAULT)),
		SENS_MIN, SENS_MAX)
	_loaded = true


static func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "music", music_volume)
	cf.set_value("audio", "sound", sound_volume)
	cf.set_value("input", "camera_sensitivity", camera_sensitivity)
	var err := cf.save(PATH)
	if err != OK:
		push_warning("Could not save settings: %d" % err)


static func reset_defaults() -> void:
	music_volume = MUSIC_DEFAULT
	sound_volume = SOUND_DEFAULT
	camera_sensitivity = SENS_DEFAULT
