extends Node3D

const PlayerScript = preload("res://scripts/Player.gd")
const ControlsScript = preload("res://scripts/VirtualControls.gd")
const SettingsScript = preload("res://scripts/SettingsPanel.gd")
const ZombieScript = preload("res://scripts/Zombie.gd")
const HudScript = preload("res://scripts/Hud.gd")

const MAX_ZOMBIES := 10
const SPAWN_INTERVAL := 7.0
const SHOULDER_OFFSET := 0.9

var player: CharacterBody3D
var camera: Camera3D
var controls: Control
var settings: Control
var hud: Control
var zombies := []
var _landmark_spots := []
var kills := 0
var game_over := false
var _spawn_timer := 0.0
var _zombie_id := 0

var cam_yaw := 0.0
var cam_pitch := 0.45

func _ready() -> void:
	var world_env := Environment.new()
	world_env.background_mode = Environment.BG_COLOR
	world_env.background_color = Color(0.06, 0.08, 0.11)
	var world_node := WorldEnvironment.new()
	world_node.environment = world_env
	add_child(world_node)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	sun.light_energy = 1.4
	add_child(sun)

	_build_ground()
	_build_landmarks()

	# UI first so the player can find the controls group on _ready().
	# HUD is added before controls so the RESTART button draws on top.
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)

	hud = HudScript.new()
	hud.name = "Hud"
	layer.add_child(hud)

	controls = ControlsScript.new()
	controls.name = "VirtualControls"
	layer.add_child(controls)

	settings = SettingsScript.new()
	settings.name = "SettingsPanel"
	layer.add_child(settings)

	var p: CharacterBody3D = PlayerScript.new()
	p.name = "Player"
	p.position = Vector3(0.0, 1.0, 0.0)
	add_child(p)
	p.set("controls", controls)
	p.add_to_group("player")
	p.connect("died", Callable(self, "_on_player_died"))
	player = p

	hud.call("setup", p)

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.position = Vector3(0.0, 5.1, 4.5)
	add_child(camera)
	camera.add_to_group("main_camera")
	p.set("camera", camera)

	_spawn_initial_zombies()

func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.26, 0.14)
	mesh.material_override = mat
	ground.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(80.0, 1.0, 80.0)
	col.shape = shape
	ground.add_child(col)
	ground.position.y = -0.5
	add_child(ground)

func _build_landmarks() -> void:
	_landmark_spots = [
		Vector3(-8.0, 0.0, -6.0), Vector3(9.0, 0.0, -4.0),
		Vector3(-14.0, 0.0, 8.0), Vector3(12.0, 0.0, 11.0),
		Vector3(3.0, 0.0, -16.0), Vector3(-4.0, 0.0, 17.0),
	]
	for pos in _landmark_spots:
		var body := StaticBody3D.new()
		body.position = pos
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(2.0, 3.0, 2.0)
		mesh.mesh = box
		mesh.position.y = 1.5
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.35, 0.30, 0.24)
		mesh.material_override = mat
		body.add_child(mesh)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.0, 3.0, 2.0)
		col.position.y = 1.5
		col.shape = shape
		body.add_child(col)
		add_child(body)

func _physics_process(delta: float) -> void:
	if game_over:
		return
	_spawn_timer += delta
	if _spawn_timer >= SPAWN_INTERVAL:
		_spawn_timer = 0.0
		_spawn_zombie()

func _spawn_initial_zombies() -> void:
	for _i in range(4):
		_spawn_zombie()

func _spawn_zombie() -> void:
	if player == null or zombies.size() >= MAX_ZOMBIES:
		return
	var z: CharacterBody3D = ZombieScript.new()
	z.name = "Zombie%d" % _zombie_id
	_zombie_id += 1
	var pos := Vector3.ZERO
	for _i in range(12):
		var angle := randf() * TAU
		var radius := randf_range(12.0, 20.0)
		pos = player.position + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		pos.x = clampf(pos.x, -36.0, 36.0)
		pos.z = clampf(pos.z, -36.0, 36.0)
		var blocked := false
		for spot in _landmark_spots:
			var flat := Vector2(pos.x - spot.x, pos.z - spot.z)
			if flat.length() < 2.5:
				blocked = true
				break
		if not blocked:
			break
	pos.y = 1.0
	z.global_position = pos
	z.set("target", player)
	z.connect("died", Callable(self, "_on_zombie_died"))
	add_child(z)
	zombies.append(z)
	_refresh_hud_counts()

func _on_zombie_died(zombie: Node) -> void:
	zombies.erase(zombie)
	kills += 1
	_refresh_hud_counts()

func _on_player_died() -> void:
	game_over = true
	for z in zombies:
		if is_instance_valid(z):
			z.set("active", false)
	if hud != null:
		hud.call("show_game_over")

func _refresh_hud_counts() -> void:
	if hud == null:
		return
	hud.call("set_zombie_count", zombies.size())
	hud.call("set_kills", kills)

func _process(delta: float) -> void:
	if player == null or camera == null:
		return

	if controls != null:
		var look: Vector2 = controls.call("consume_look")
		cam_yaw -= look.x * 0.005
		cam_pitch = clampf(cam_pitch + look.y * 0.005, -0.15, 0.95)
		player.set("cam_yaw", cam_yaw)

	var dist: float = 5.0
	if settings != null:
		dist = float(settings.get("camera_distance"))
	var cp := cos(cam_pitch)
	var shoulder := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw)) * SHOULDER_OFFSET
	var focus := player.position + Vector3(0.0, 1.9, 0.0) + shoulder
	var offset := Vector3(sin(cam_yaw) * cp, sin(cam_pitch) + 0.20, cos(cam_yaw) * cp) * dist
	camera.position = camera.position.lerp(focus + offset, clampf(delta * 8.0, 0.0, 1.0))
	camera.look_at(focus)
