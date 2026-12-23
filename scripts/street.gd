class_name Street
extends Node3D
## A single semi-realistic street block: PBR materials from generated textures, a procedural
## sky, fog, colour correction, soft directional shadows, an over-the-shoulder camera, LOD
## ranges on the detail props and an on-screen FPS readout.
##
## Everything is built in code so the scene stays small and diffable. Real imported art
## (.glb buildings, an HDRI sky) can replace these pieces one node at a time - see README.

const STREET_LENGTH := 96.0
const ROAD_WIDTH := 13.0
const SIDEWALK_WIDTH := 4.0
const BUILDING_GAP := 3.0
const CAM_DISTANCE := 2.8
const CAM_SHOULDER := 0.62
const CAM_HEIGHT := 1.62
const LOOK_SENS := 0.0035
const WALK_SPEED := 4.6

var cam_yaw := 0.0
var cam_pitch := 0.16
var player: CharacterBody3D = null
var camera: Camera3D = null

var _cam_rig: Node3D
var _cam_pitch: Node3D
var _fps_label: Label
var _info_label: Label
var _fps_t := 0.0

var _mat_asphalt: StandardMaterial3D
var _mat_concrete: StandardMaterial3D
var _mat_brick: StandardMaterial3D
var _mat_metal: StandardMaterial3D
var _mat_glass: StandardMaterial3D
var _mat_paint: StandardMaterial3D
var _mat_water: StandardMaterial3D
var _mat_emissive: StandardMaterial3D
var _mat_dark: StandardMaterial3D

var _mesh_box: BoxMesh
var _mesh_cylinder: CylinderMesh
var _mesh_plane: PlaneMesh

var _detail_meshes: Array[MeshInstance3D] = []
var _lod_meshes: Array[MeshInstance3D] = []


func _ready() -> void:
	_make_meshes()
	_make_materials()
	_build_environment()
	_build_road()
	_build_buildings()
	_build_street_furniture()
	_build_player()
	_build_camera()
	_build_overlay()


# ---------------------------------------------------------------- resources

func _make_meshes() -> void:
	_mesh_box = BoxMesh.new()
	_mesh_box.size = Vector3.ONE
	_mesh_cylinder = CylinderMesh.new()
	_mesh_cylinder.top_radius = 0.5
	_mesh_cylinder.bottom_radius = 0.5
	_mesh_cylinder.height = 1.0
	_mesh_cylinder.radial_segments = 10
	_mesh_cylinder.rings = 1
	_mesh_plane = PlaneMesh.new()
	_mesh_plane.size = Vector2.ONE


func _pbr(albedo_path: String, rough_path: String, metallic: float, tiling: Vector2,
		emission: Color = Color(0, 0, 0, 1)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if albedo_path != "":
		m.albedo_texture = load(albedo_path)
	if rough_path != "":
		m.roughness_texture = load(rough_path)
	m.metallic = metallic
	m.roughness = 1.0
	m.metallic_specular = 0.5
	m.uv1_scale = Vector3(tiling.x, tiling.y, 1.0)
	m.uv1_triplanar = false
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	if emission != Color(0, 0, 0, 1):
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.6
	return m


func _make_materials() -> void:
	_mat_asphalt = _pbr("res://textures/asphalt_albedo.png", "res://textures/asphalt_rough.png",
		0.0, Vector2(6.0, 40.0))
	_mat_concrete = _pbr("res://textures/concrete_albedo.png",
		"res://textures/concrete_rough.png", 0.0, Vector2(8.0, 24.0))
	_mat_brick = _pbr("res://textures/brick_albedo.png", "res://textures/brick_rough.png",
		0.0, Vector2(6.0, 10.0))
	_mat_metal = _pbr("res://textures/metal_albedo.png", "res://textures/metal_rough.png",
		0.85, Vector2(4.0, 4.0))

	_mat_glass = StandardMaterial3D.new()
	_mat_glass.albedo_color = Color(0.08, 0.12, 0.16)
	_mat_glass.metallic = 0.6
	_mat_glass.roughness = 0.12
	_mat_glass.emission_enabled = true
	_mat_glass.emission = Color(0.35, 0.42, 0.5)
	_mat_glass.emission_energy_multiplier = 0.35

	_mat_paint = StandardMaterial3D.new()
	_mat_paint.albedo_color = Color(0.82, 0.82, 0.78)
	_mat_paint.roughness = 0.6

	_mat_water = StandardMaterial3D.new()
	_mat_water.albedo_color = Color(0.05, 0.07, 0.09)
	_mat_water.metallic = 0.4
	_mat_water.roughness = 0.06

	_mat_emissive = StandardMaterial3D.new()
	_mat_emissive.albedo_color = Color(1.0, 0.92, 0.72)
	_mat_emissive.emission_enabled = true
	_mat_emissive.emission = Color(1.0, 0.88, 0.62)
	_mat_emissive.emission_energy_multiplier = 3.0
	_mat_emissive.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL

	_mat_dark = StandardMaterial3D.new()
	_mat_dark.albedo_color = Color(0.09, 0.09, 0.1)
	_mat_dark.roughness = 0.7


# ---------------------------------------------------------------- lighting and air

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()

	# Sky: procedural (swap in an HDRI by assigning a PanoramaSkyMaterial - see README).
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.22, 0.28, 0.36)
	sky_mat.sky_horizon_color = Color(0.62, 0.63, 0.62)
	sky_mat.ground_horizon_color = Color(0.34, 0.34, 0.33)
	sky_mat.ground_bottom_color = Color(0.1, 0.1, 0.11)
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.12
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.85
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# Fog: depth fog to fade the far end of the street.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.62, 0.66, 0.7)
	env.fog_light_energy = 0.9
	env.fog_density = 0.012
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.2

	# Colour correction: filmic tonemap plus a small contrast/saturation grade.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.02
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.glow_enabled = false
	env.volumetric_fog_enabled = false
	we.environment = env
	add_child(we)

	# One shadow-casting sun with soft shadows.
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-42.0, -128.0, 0.0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.light_angular_distance = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.1
	sun.directional_shadow_split_2 = 0.25
	sun.directional_shadow_split_3 = 0.5
	sun.directional_shadow_max_distance = 90.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	add_child(sun)

	# LightmapGI is created and configured, but the bake itself is an editor action
	# (see "manual steps" in the README) - it needs the editor's GPU baker.
	var lightmap := LightmapGI.new()
	lightmap.name = "LightmapGI"
	lightmap.quality = LightmapGI.BAKE_QUALITY_MEDIUM
	lightmap.bounces = 2
	lightmap.use_denoiser = true
	lightmap.directional = true
	lightmap.generate_probes_subdiv = LightmapGI.GENERATE_PROBES_DISABLED
	add_child(lightmap)


# ---------------------------------------------------------------- geometry helpers

func _box(size: Vector3, pos: Vector3, mat: Material, rot_y: float = 0.0,
		parent: Node3D = null, collide: bool = true) -> MeshInstance3D:
	var host := parent if parent != null else self
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_box
	mi.scale = size
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = mat
	host.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.position = pos
		body.rotation.y = rot_y
		host.add_child(body)
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
	return mi


## Detail meshes get a visibility range so the phone stops drawing them far away (LOD).
func _detail(mi: MeshInstance3D, visible_until: float) -> MeshInstance3D:
	mi.visibility_range_end = visible_until
	mi.visibility_range_end_margin = 4.0
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	mi.lod_bias = 1.0
	_detail_meshes.append(mi)
	return mi


func _build_road() -> void:
	# Road surface.
	_box(Vector3(ROAD_WIDTH, 0.2, STREET_LENGTH), Vector3(0.0, -0.1, 0.0), _mat_asphalt)
	# Sidewalks + curbs on both sides.
	for side in [-1.0, 1.0]:
		var x: float = side * (ROAD_WIDTH * 0.5 + SIDEWALK_WIDTH * 0.5)
		_box(Vector3(SIDEWALK_WIDTH, 0.3, STREET_LENGTH), Vector3(x, 0.05, 0.0), _mat_concrete)
		_box(Vector3(0.28, 0.34, STREET_LENGTH),
			Vector3(side * (ROAD_WIDTH * 0.5 + 0.14), 0.07, 0.0), _mat_concrete, 0.0, null, false)

	# Lane markings (cheap, culled far away).
	var z := -STREET_LENGTH * 0.5 + 2.0
	while z < STREET_LENGTH * 0.5:
		var dash := _box(Vector3(0.18, 0.02, 2.4), Vector3(0.0, 0.02, z), _mat_paint, 0.0, null, false)
		_detail(dash, 70.0)
		z += 6.0

	# Puddles: dark, glossy, low roughness so the sky reflects in them.
	var puddles := [Vector3(-3.2, 0.01, -12.0), Vector3(2.6, 0.01, 8.0), Vector3(-1.0, 0.01, 26.0)]
	for p in puddles:
		var pud := MeshInstance3D.new()
		var quad := PlaneMesh.new()
		quad.size = Vector2(randf_range(1.6, 3.0), randf_range(1.2, 2.4))
		pud.mesh = quad
		pud.material_override = _mat_water
		pud.position = p
		pud.rotation.y = randf_range(0.0, TAU)
		add_child(pud)


func _build_buildings() -> void:
	# left side: brick low-rise, right side: concrete mid-rise, with a gap for an alley.
	var layout := [
		Vector3(-1.0, 9.0, -30.0), Vector3(-1.0, 12.0, -12.0), Vector3(-1.0, 8.0, 6.0),
		Vector3(-1.0, 14.0, 24.0), Vector3(-1.0, 10.0, 40.0),
		Vector3(1.0, 11.0, -34.0), Vector3(1.0, 8.0, -16.0), Vector3(1.0, 16.0, 2.0),
		Vector3(1.0, 9.0, 20.0), Vector3(1.0, 12.0, 38.0),
	]
	var i := 0
	for b in layout:
		var side: float = b.x
		var height: float = b.y
		var z: float = b.z
		var depth := 10.0
		var width := 13.0 if i % 2 == 0 else 9.0
		var x: float = side * (ROAD_WIDTH * 0.5 + SIDEWALK_WIDTH + depth * 0.5 - 0.5)
		var mat := _mat_brick if side < 0.0 else _mat_concrete

		var body := _box(Vector3(depth, height, width), Vector3(x, height * 0.5, z), mat)
		body.lod_bias = 1.2
		_lod_meshes.append(body)

		# Roof slab.
		_box(Vector3(depth + 0.6, 0.35, width + 0.6), Vector3(x, height + 0.17, z), _mat_dark,
			0.0, null, false)

		# Window bands facing the street: emissive glass, culled past 60 m (LOD).
		var floors := int(height / 3.2)
		for f in floors:
			var y := 1.8 + float(f) * 3.2
			var win := _box(Vector3(0.12, 1.5, width * 0.72),
				Vector3(x - side * (depth * 0.5 + 0.02), y, z), _mat_glass, 0.0, null, false)
			_detail(win, 62.0)

		# Shop awning + door at street level.
		_box(Vector3(1.6, 0.18, width * 0.5),
			Vector3(x - side * (depth * 0.5 + 0.8), 3.0, z), _mat_metal, 0.0, null, false)
		_detail(_box(Vector3(0.1, 2.2, 1.4),
			Vector3(x - side * (depth * 0.5 + 0.02), 1.1, z + width * 0.28), _mat_dark,
			0.0, null, false), 55.0)
		i += 1


func _build_street_furniture() -> void:
	# Lamp posts down both sidewalks.
	for side in [-1.0, 1.0]:
		for k in 5:
			var z := -STREET_LENGTH * 0.5 + 10.0 + float(k) * 19.0
			var x: float = side * (ROAD_WIDTH * 0.5 + 1.4)
			var pole := MeshInstance3D.new()
			pole.mesh = _mesh_cylinder
			pole.scale = Vector3(0.16, 6.4, 0.16)
			pole.position = Vector3(x, 3.2, z)
			pole.material_override = _mat_metal
			add_child(pole)
			_detail(pole, 75.0)

			var arm := _box(Vector3(1.5, 0.14, 0.14), Vector3(x - side * 0.75, 6.35, z),
				_mat_metal, 0.0, null, false)
			_detail(arm, 75.0)

			var head := _box(Vector3(0.6, 0.16, 0.3),
				Vector3(x - side * 1.4, 6.25, z), _mat_emissive, 0.0, null, false)
			_detail(head, 75.0)

			# Only the two nearest lamps get a real light: the rest are baked/emissive.
			if k == 2:
				var lamp := OmniLight3D.new()
				lamp.position = Vector3(x - side * 1.4, 6.1, z)
				lamp.light_color = Color(1.0, 0.9, 0.7)
				lamp.light_energy = 2.0
				lamp.omni_range = 12.0
				lamp.shadow_enabled = false
				lamp.light_bake_mode = Light3D.BAKE_STATIC
				add_child(lamp)

	# Parked car.
	var car_x := -ROAD_WIDTH * 0.5 + 2.0
	_box(Vector3(1.9, 0.75, 4.3), Vector3(car_x, 0.55, -4.0), _mat_metal)
	_box(Vector3(1.7, 0.6, 2.1), Vector3(car_x, 1.2, -4.2), _mat_glass, 0.0, null, false)
	for wheel_z in [-5.6, -2.4]:
		for wheel_x in [car_x - 0.95, car_x + 0.95]:
			var wheel := MeshInstance3D.new()
			wheel.mesh = _mesh_cylinder
			wheel.scale = Vector3(0.62, 0.22, 0.62)
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(wheel_x, 0.32, wheel_z)
			wheel.material_override = _mat_dark
			add_child(wheel)
			_detail(wheel, 45.0)

	# Crates and a dumpster on the sidewalk.
	var props := [
		Vector3(6.6, 0.5, -8.0), Vector3(7.4, 0.5, -9.4), Vector3(7.0, 1.5, -8.7),
	]
	for p in props:
		_detail(_box(Vector3(1.0, 1.0, 1.0), p, _mat_metal, randf_range(-0.3, 0.3)), 50.0)
	_detail(_box(Vector3(1.6, 1.3, 2.2), Vector3(-7.2, 0.85, 12.0), _mat_dark, 0.1), 55.0)

	# Kerb bollards near the crossing.
	for k in 6:
		var b := MeshInstance3D.new()
		b.mesh = _mesh_cylinder
		b.scale = Vector3(0.16, 0.9, 0.16)
		b.position = Vector3(-6.0 + float(k) * 2.4, 0.45, 16.0)
		b.material_override = _mat_metal
		add_child(b)
		_detail(b, 40.0)


# ---------------------------------------------------------------- player + camera

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.collision_layer = 1
	player.collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	cs.shape = cap
	cs.position = Vector3(0.0, 0.85, 0.0)
	player.add_child(cs)

	var body := MeshInstance3D.new()
	var bm := CapsuleMesh.new()
	bm.radius = 0.34
	bm.height = 1.5
	body.mesh = bm
	body.position = Vector3(0.0, 0.85, 0.0)
	var suit := StandardMaterial3D.new()
	suit.albedo_color = Color(0.24, 0.27, 0.24)
	suit.roughness = 0.85
	body.material_override = suit
	player.add_child(body)

	player.position = Vector3(0.0, 0.1, 8.0)
	add_child(player)


func _build_camera() -> void:
	_cam_rig = Node3D.new()
	_cam_rig.name = "CameraRig"
	add_child(_cam_rig)
	_cam_pitch = Node3D.new()
	_cam_pitch.name = "CameraPitch"
	_cam_rig.add_child(_cam_pitch)

	camera = Camera3D.new()
	camera.name = "Camera"
	# Over the right shoulder: pulled back, slightly up and offset to one side.
	camera.position = Vector3(-CAM_SHOULDER, 0.18, -CAM_DISTANCE)
	camera.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	camera.fov = 70.0
	camera.near = 0.08
	camera.far = 220.0
	_cam_pitch.add_child(camera)
	camera.current = true
	_update_camera(1.0)


func _update_camera(delta: float) -> void:
	if player == null or camera == null:
		return
	var target := Vector3(player.global_position.x, CAM_HEIGHT, player.global_position.z)
	_cam_rig.position = _cam_rig.position.lerp(target, clampf(delta * 10.0, 0.0, 1.0))
	_cam_rig.rotation.y = cam_yaw
	_cam_pitch.rotation.x = cam_pitch


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var mi := Input.get_vector("ui_left", "ui_right", "ui_down", "ui_up")
	var fwd := Vector3(sin(cam_yaw), 0.0, cos(cam_yaw))
	var right := Vector3(-cos(cam_yaw), 0.0, sin(cam_yaw))
	var dir := fwd * (-mi.y) + right * mi.x
	if dir.length() > 1.0:
		dir = dir.normalized()
	player.velocity.x = dir.x * WALK_SPEED
	player.velocity.z = dir.z * WALK_SPEED
	player.velocity.y = -0.5
	player.move_and_slide()
	player.rotation.y = lerp_angle(player.rotation.y, cam_yaw, clampf(delta * 8.0, 0.0, 1.0))


func _process(delta: float) -> void:
	_update_camera(delta)
	_fps_t -= delta
	if _fps_t <= 0.0:
		_fps_t = 0.25
		_refresh_fps()


# ---------------------------------------------------------------- overlay

func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	_fps_label = Label.new()
	_fps_label.position = Vector2(24.0, 18.0)
	_fps_label.add_theme_font_size_override("font_size", 30)
	_fps_label.add_theme_color_override("font_color", Color(0.75, 1.0, 0.6))
	_fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_fps_label.add_theme_constant_override("shadow_offset_x", 2)
	_fps_label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(_fps_label)

	_info_label = Label.new()
	_info_label.position = Vector2(24.0, 58.0)
	_info_label.add_theme_font_size_override("font_size", 20)
	_info_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.85))
	_info_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_info_label.add_theme_constant_override("shadow_offset_x", 2)
	_info_label.add_theme_constant_override("shadow_offset_y", 2)
	layer.add_child(_info_label)

	var hint := Label.new()
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(24.0, -52.0)
	hint.text = "WASD / arrows: walk    ·    drag with the left mouse button: look"
	hint.add_theme_font_size_override("font_size", 20)
	hint.add_theme_color_override("font_color", Color(0.8, 0.84, 0.8, 0.8))
	layer.add_child(hint)

	_refresh_fps()


func _refresh_fps() -> void:
	var fps := Engine.get_frames_per_second()
	var ms := 1000.0 / maxf(1.0, float(fps))
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var vram := int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / (1024 * 1024)
	_fps_label.text = "FPS %d   (%.1f ms)" % [fps, ms]
	_info_label.text = "draw calls %d   ·   primitives %d   ·   video mem %d MB   ·   %s" % [
		draws, prims, vram, RenderingServer.get_video_adapter_name()
	]


# ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		cam_yaw -= event.relative.x * LOOK_SENS
		cam_pitch = clampf(cam_pitch + event.relative.y * LOOK_SENS, -0.5, 0.9)
	elif event is InputEventScreenDrag:
		cam_yaw -= event.relative.x * LOOK_SENS
		cam_pitch = clampf(cam_pitch + event.relative.y * LOOK_SENS, -0.5, 0.9)
