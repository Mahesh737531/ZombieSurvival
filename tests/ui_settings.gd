extends SceneTree
## Headless checks for the polish pass: settings (save/load, volumes, sensitivity),
## the redesigned screens, touch-friendly buttons, music playback, camera shake and the
## damage flash. Run with:
##   godot --headless --path . --script res://tests/ui_settings.gd --fixed-fps 60

var _main: Node = null
var _frames := 0
var _phase := 0
var _wait := 0
var _fails := 0
var _yaw0 := 0.0


func _initialize() -> void:
	_main = load("res://scenes/Main.tscn").instantiate()
	root.add_child(_main)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[ui] ok   - %s" % message)
	else:
		print("[ui] FAIL - %s" % message)
		_fails += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 6:
		return false

	var ui = _main.get("ui")
	var sfx = _main.get("sfx")

	match _phase:
		0:
			# --- screens ---
			_check(ui._menu.visible and not ui._hud.visible, "the main menu is shown at start")
			_check(ui._settings_panel.visible == false, "the settings screen starts hidden")

			ui.call("_open_settings", "menu")
			_check(ui._settings_panel.visible, "SETTINGS opens the settings screen")
			_check(not ui._menu.visible, "the menu hides behind the settings screen")
			ui.call("_close_settings")
			_check(ui._menu.visible and not ui._settings_panel.visible,
				"BACK returns to the menu")

			_main.call("start_game")
			_check(ui._hud.visible and not ui._menu.visible, "the HUD replaces the menu in game")
			_main.call("pause_game")
			_check(ui._pause_panel.visible, "pausing shows the pause screen")
			ui.call("_open_settings", "pause")
			_check(ui._settings_panel.visible, "settings can be opened from the pause screen")
			ui.call("_close_settings")
			_check(ui._pause_panel.visible, "BACK from settings returns to the pause screen")
			_main.call("resume_game")
			_check(ui._hud.visible and not ui._pause_panel.visible, "resuming returns to the HUD")

			# --- touch friendly buttons ---
			var small := 0
			var total := 0
			for panel in [ui._menu, ui._pause_panel, ui._over, ui._settings_panel]:
				for b in (panel as Node).find_children("*", "Button", true, false):
					total += 1
					var sz: Vector2 = (b as Button).custom_minimum_size
					if sz.x < 400.0 or sz.y < 84.0:
						small += 1
			print("[ui] buttons=%d below touch size=%d" % [total, small])
			_check(total >= 9, "the screens have their buttons")
			_check(small == 0, "every button is at least 400x84 for thumbs")

			# --- music + buses ---
			_check(AudioServer.get_bus_index("Music") >= 0, "there is a Music bus")
			_check(AudioServer.get_bus_index("SFX") >= 0, "there is an SFX bus")
			var music = sfx.get("_music")
			_check(music != null and music.playing, "background music is playing")

			# --- settings sliders ---
			ui._music_slider.value = 0.25
			_check(is_equal_approx(Settings.music_volume, 0.25), "the music slider sets the volume")
			_check(ui._music_value.text == "25%", "the music value label follows the slider")
			var music_idx := AudioServer.get_bus_index("Music")
			print("[ui] music bus db=%.1f for 25%%" % AudioServer.get_bus_volume_db(music_idx))
			_check(AudioServer.get_bus_volume_db(music_idx) < -8.0,
				"the music bus volume follows the setting")

			ui._sound_slider.value = 0.0
			var sfx_idx := AudioServer.get_bus_index("SFX")
			_check(AudioServer.is_bus_mute(sfx_idx), "sound at 0% mutes the SFX bus")
			ui._sound_slider.value = 0.8
			_check(not AudioServer.is_bus_mute(sfx_idx), "sound back at 80% unmutes it")

			# --- save / load round trip ---
			Settings.music_volume = 0.33
			Settings.sound_volume = 0.44
			Settings.camera_sensitivity = 1.75
			Settings.save_settings()
			Settings.music_volume = 0.9
			Settings.sound_volume = 0.9
			Settings.camera_sensitivity = 0.5
			Settings.load_settings()
			print("[ui] reloaded: music=%.2f sound=%.2f sens=%.2f" % [
				Settings.music_volume, Settings.sound_volume, Settings.camera_sensitivity])
			_check(is_equal_approx(Settings.music_volume, 0.33), "music volume is saved and reloaded")
			_check(is_equal_approx(Settings.sound_volume, 0.44), "sound volume is saved and reloaded")
			_check(is_equal_approx(Settings.camera_sensitivity, 1.75),
				"camera sensitivity is saved and reloaded")

			# --- sensitivity changes how far a drag turns the camera ---
			Settings.camera_sensitivity = 1.0
			_main.set("cam_yaw", 0.0)
			_main.call("_on_look_changed", Vector2(100.0, 0.0))
			var delta_1x: float = absf(float(_main.get("cam_yaw")))
			Settings.camera_sensitivity = 2.0
			_main.set("cam_yaw", 0.0)
			_main.call("_on_look_changed", Vector2(100.0, 0.0))
			var delta_2x: float = absf(float(_main.get("cam_yaw")))
			print("[ui] drag 100px: yaw 1x=%.3f 2x=%.3f" % [delta_1x, delta_2x])
			_check(delta_2x > delta_1x * 1.7, "camera sensitivity scales the look speed")
			Settings.camera_sensitivity = 1.0

			# --- damage flash + shake ---
			ui.call("flash_damage")
			var flash: ColorRect = ui._flash
			_check(flash.color.a > 0.1, "taking damage flashes the screen red")
			_main.call("add_shake", 0.6)
			_check(float(_main.get("_shake")) > 0.5, "taking damage starts a camera shake")
			_yaw0 = float(_main.get("_shake"))
			_phase = 1
			_wait = 0
		1:
			_wait += 1
			if _wait < 45:
				return false
			var shake_now := float(_main.get("_shake"))
			print("[ui] shake %.2f -> %.2f after 45 frames" % [_yaw0, shake_now])
			_check(shake_now < 0.05, "the camera shake settles again")

			# Leave the machine as we found it.
			Settings.reset_defaults()
			Settings.save_settings()
			print("[ui] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
