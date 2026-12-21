extends Node3D

const PlayerScript = preload("res://scripts/Player.gd")
const ControlsScript = preload("res://scripts/VirtualControls.gd")
const SettingsScript = preload("res://scripts/SettingsPanel.gd")

var player: CharacterBody3D
var camera: Camera3D
var controls: Control
var settings: Control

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
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)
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
	player = p

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.position = Vector3(0.0, 7.0, 13.0)
	add_child(camera)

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
	var spots := [
		Vector3(-8.0, 0.0, -6.0), Vector3(9.0, 0.0, -4.0),
		Vector3(-14.0, 0.0, 8.0), Vector3(12.0, 0.0, 11.0),
		Vector3(3.0, 0.0, -16.0), Vector3(-4.0, 0.0, 17.0),
	]
	for pos in spots:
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

func _process(delta: float) -> void:
	if player == null or camera == null:
		return

	if controls != null:
		var look: Vector2 = controls.call("consume_look")
		cam_yaw -= look.x * 0.005
		cam_pitch = clampf(cam_pitch + look.y * 0.005, -0.15, 0.95)
		player.set("cam_yaw", cam_yaw)

	var dist: float = 13.0
	if settings != null:
		dist = float(settings.get("camera_distance"))
	var cp := cos(cam_pitch)
	var offset := Vector3(sin(cam_yaw) * cp, sin(cam_pitch) + 0.35, cos(cam_yaw) * cp) * dist
	var want := player.position + offset + Vector3(0.0, 1.0, 0.0)
	camera.position = camera.position.lerp(want, clampf(delta * 8.0, 0.0, 1.0))
	camera.look_at(player.position + Vector3(0.0, 1.0, 0.0))
