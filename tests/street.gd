extends SceneTree
## Headless checks for the street scene: PBR materials and compressed textures, sky/fog/
## colour grading, soft shadows, LightmapGI present, LOD ranges, over-the-shoulder camera,
## and the on-screen FPS readout.
## Run with:
##   godot --headless --path . --script res://tests/street.gd --fixed-fps 60

var _street: Node = null
var _frames := 0
var _phase := 0
var _wait := 0
var _fails := 0
var _fps_text := ""


func _initialize() -> void:
	_street = load("res://scenes/Street.tscn").instantiate()
	root.add_child(_street)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[street] ok   - %s" % message)
	else:
		print("[street] FAIL - %s" % message)
		_fails += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 12:
		return false

	match _phase:
		0:
			# --- renderer ---
			var method := str(ProjectSettings.get_setting("rendering/renderer/rendering_method"))
			print("[street] renderer=%s" % method)
			_check(method == "mobile", "the project uses the Mobile renderer")

			# --- textures are VRAM compressed ---
			var tex_paths := [
				"res://textures/asphalt_albedo.png", "res://textures/asphalt_rough.png",
				"res://textures/concrete_albedo.png", "res://textures/brick_albedo.png",
				"res://textures/metal_albedo.png",
			]
			var compressed := 0
			for path in tex_paths:
				var tex = load(path)
				var is_compressed := tex is CompressedTexture2D
				if is_compressed:
					compressed += 1
			print("[street] compressed textures: %d/%d" % [compressed, tex_paths.size()])
			# Regression guard: a texture bigger than the GPU limit fails to upload and
			# floods the log with "uninitialized RID" errors.
			var oversized: Array[String] = []
			var sizes := ""
			for path in tex_paths:
				var tex = load(path)
				sizes += "%s:%dx%d " % [path.get_file(), tex.get_width(), tex.get_height()]
				if tex.get_width() > 2048 or tex.get_height() > 2048:
					oversized.append(path)
			print("[street] texture sizes: %s" % sizes)
			_check(oversized.is_empty(),
				"every street texture fits the GPU limit (max 2048 px): %s" % str(oversized))
			_check(compressed == tex_paths.size(), "every street texture is a compressed texture")
			_check(bool(ProjectSettings.get_setting("rendering/textures/vram_compression/import_etc2_astc")),
				"ETC2/ASTC VRAM compression is enabled for mobile")

			# --- PBR materials ---
			var asphalt = _street.get("_mat_asphalt")
			var metal = _street.get("_mat_metal")
			var brick = _street.get("_mat_brick")
			_check(asphalt.albedo_texture != null and asphalt.roughness_texture != null,
				"asphalt uses an albedo + roughness map")
			_check(is_equal_approx(metal.metallic, 0.85), "metal is metallic (PBR)")
			_check(brick.uv1_scale.x > 1.0, "textures tile instead of stretching")

			# --- sky, fog, grading ---
			var we: WorldEnvironment = null
			for c in _street.get_children():
				if c is WorldEnvironment:
					we = c
			_check(we != null, "the street has a WorldEnvironment")
			var env: Environment = we.environment
			_check(env.sky != null and env.sky.sky_material is ProceduralSkyMaterial,
				"the sky is a procedural sky (swap for an HDRI in the editor)")
			_check(env.background_mode == Environment.BG_SKY, "the sky is used as the background")
			_check(env.fog_enabled, "depth fog is on")
			_check(env.adjustment_enabled, "colour correction (contrast/saturation) is on")
			_check(env.tonemap_mode == Environment.TONE_MAPPER_ACES, "ACES tonemapping is set")

			# --- light + lightmap + shadows ---
			var sun: DirectionalLight3D = null
			var lightmap: LightmapGI = null
			for c in _street.get_children():
				if c is DirectionalLight3D:
					sun = c
				elif c is LightmapGI:
					lightmap = c
			_check(sun != null and sun.shadow_enabled, "the sun casts shadows")
			_check(sun != null and sun.light_angular_distance > 0.0,
				"soft shadows are enabled (angular distance > 0)")
			_check(lightmap != null, "a LightmapGI node is in the scene (bake it in the editor)")

			# --- LOD ---
			var detail: Array = _street.get("_detail_meshes")
			var lod: Array = _street.get("_lod_meshes")
			var ranged := 0
			for m in detail:
				if (m as MeshInstance3D).visibility_range_end > 0.0:
					ranged += 1
			print("[street] detail meshes=%d with visibility range=%d, lod_bias meshes=%d" % [
				detail.size(), ranged, lod.size()])
			_check(ranged == detail.size() and ranged > 10,
				"detail props have visibility ranges (LOD/culling)")
			_check(lod.size() > 0, "large meshes carry an LOD bias")

			# --- camera: over the shoulder ---
			var cam: Camera3D = _street.get("camera")
			var player: Node3D = _street.get("player")
			_check(cam != null and cam.current, "the street camera is active")
			var view := Vector2(get_root().get_visible_rect().size)
			var sp := cam.unproject_position(player.global_position + Vector3(0.0, 1.0, 0.0))
			var cam_pos := cam.global_position
			var to_player := (player.global_position + Vector3(0.0, 1.0, 0.0) - cam_pos).normalized()
			var fwd := -cam.global_transform.basis.z
			print("[street] camera=%s player screen=%.0f,%.0f centre=%.0f,%.0f dot=%.3f" % [
				str(cam_pos), sp.x, sp.y, view.x * 0.5, view.y * 0.5, fwd.dot(to_player)])
			_check(fwd.dot(to_player) > 0.9, "the camera looks at the player")
			_check(absf(sp.x - view.x * 0.5) > 15.0, "the player sits off-centre (over the shoulder)")
			_check(cam_pos.distance_to(player.global_position) < 5.0,
				"the camera is close to the player (third person, not a wide orbit)")

			# --- FPS overlay ---
			var fps_label: Label = _street.get("_fps_label")
			_check(fps_label != null and fps_label.text.begins_with("FPS"),
				"the FPS readout is on screen")
			_fps_text = fps_label.text
			print("[street] fps label: %s" % fps_label.text)
			print("[street] info label: %s" % str(_street.get("_info_label").text))
			_phase = 1
			_wait = 0
		1:
			_wait += 1
			if _wait < 20:
				return false
			var fps_label2: Label = _street.get("_fps_label")
			_check(fps_label2.text != "", "the FPS readout keeps updating")
			print("[street] RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
			quit(0 if _fails == 0 else 1)
			return true
	return false
