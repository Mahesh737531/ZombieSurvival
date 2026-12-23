class_name Pickup
extends Area3D
## Floating ammo / health pickup dropped by zombies.

var kind := "ammo"
var sfx: Sfx = null

var _mesh: MeshInstance3D
var _t := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	monitoring = true

	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 1.2
	cs.shape = sp
	cs.position = Vector3(0.0, 0.5, 0.0)
	add_child(cs)

	_build()
	body_entered.connect(_on_body_entered)


func _build() -> void:
	_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.45, 0.45, 0.45)
	_mesh.mesh = bm
	var m := StandardMaterial3D.new()
	if kind == "health":
		m.albedo_color = Color(0.92, 0.22, 0.28)
		m.emission = Color(0.5, 0.05, 0.08)
	else:
		m.albedo_color = Color(0.95, 0.85, 0.2)
		m.emission = Color(0.5, 0.42, 0.05)
	m.emission_enabled = true
	_mesh.material_override = m
	_mesh.position = Vector3(0.0, 0.5, 0.0)
	add_child(_mesh)


func _process(delta: float) -> void:
	_t += delta
	if _mesh:
		_mesh.rotation.y += delta * 2.2
		_mesh.position.y = 0.5 + sin(_t * 3.0) * 0.12


func _on_body_entered(body: Node3D) -> void:
	if body is Player and body.alive:
		if kind == "health":
			body.add_health(30.0)
		else:
			body.add_ammo_pickup()
		if sfx:
			sfx.play("pickup", -4.0)
		queue_free()
