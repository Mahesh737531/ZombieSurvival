class_name Village
extends NavigationRegion3D
## The arena: a small low-poly village (houses, trees, walls, crates) inside a boundary fence.
##
## It is also the NavigationRegion3D for the level: everything built here is a child of this
## node, so the navigation mesh is baked from these collision shapes. Every mesh is one shared
## primitive (unit box / cone / prism / sphere) scaled per instance, and every material is
## created once, so the whole village costs a handful of resources.

const ARENA_HALF := 26.0
const WALL_HEIGHT := 3.0
const MIN_SPAWN_DISTANCE := 13.0

var spawn_anchors: Array[Vector3] = []
var pickup_spots: Array[Vector3] = []
var baked := false

var _bake_frames := 0

var _mesh_box: BoxMesh
var _mesh_cone: CylinderMesh
var _mesh_prism: PrismMesh

var _mat_ground: StandardMaterial3D
var _mat_road: StandardMaterial3D
var _mat_path: StandardMaterial3D
var _mat_wall: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_roof: StandardMaterial3D
var _mat_leaf: StandardMaterial3D
var _mat_trunk: StandardMaterial3D
var _mat_fence: StandardMaterial3D
var _mat_crate: StandardMaterial3D

var _rng := RandomNumberGenerator.new()


func build(seed_value: int = 20261223) -> void:
	_rng.seed = seed_value
	_make_resources()
	_build_ground()
	_build_roads()
	_build_fence()
	_build_houses()
	_build_walls()   # fences first: they need the most open space
	_build_trees()
	_build_crates()
	_collect_points()
	# Baking needs the navigation map to have synchronised at least once, which happens on
	# the first physics steps, so do it a couple of frames after the level is built.
	_bake_frames = 2
	set_physics_process(true)


# ---------------------------------------------------------------- resources

func _make_resources() -> void:
	_mesh_box = BoxMesh.new()
	_mesh_box.size = Vector3.ONE

	_mesh_cone = CylinderMesh.new()
	_mesh_cone.top_radius = 0.0
	_mesh_cone.bottom_radius = 1.0
	_mesh_cone.height = 1.0
	_mesh_cone.radial_segments = 7
	_mesh_cone.rings = 1

	_mesh_prism = PrismMesh.new()
	_mesh_prism.size = Vector3.ONE

	_mat_ground = _pbr_mat("res://textures/grass_albedo.png", "res://textures/grass_rough.png",
		Vector2(26.0, 26.0))
	_mat_road = _pbr_mat("res://textures/asphalt_albedo.png", "res://textures/asphalt_rough.png",
		Vector2(4.0, 26.0))
	_mat_path = _pbr_mat("res://textures/dirt_albedo.png", "res://textures/dirt_rough.png",
		Vector2(2.0, 6.0))
	_mat_wall = _mat(Color(0.62, 0.58, 0.5), 0.9)
	_mat_wood = _mat(Color(0.4, 0.28, 0.18), 0.95)
	_mat_roof = _mat(Color(0.42, 0.22, 0.18), 0.9)
	_mat_leaf = _mat(Color(0.2, 0.42, 0.18), 1.0)
	_mat_trunk = _mat(Color(0.3, 0.21, 0.13), 1.0)
	_mat_fence = _mat(Color(0.45, 0.36, 0.24), 1.0)
	_mat_crate = _mat(Color(0.36, 0.3, 0.2), 0.95)


## Textured PBR material (albedo + roughness) with tiling, as used by the street scene.
func _pbr_mat(albedo: String, rough: String, tiling: Vector2) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(albedo)
	m.roughness_texture = load(rough)
	m.roughness = 1.0
	m.metallic = 0.0
	m.uv1_scale = Vector3(tiling.x, tiling.y, 1.0)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


# ---------------------------------------------------------------- pieces

## A solid box obstacle: one StaticBody3D, one shared unit BoxMesh scaled to size, one box shape.
func _solid_box(size: Vector3, pos: Vector3, rot_y: float, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	add_child(body)

	var mi := MeshInstance3D.new()
	mi.mesh = _mesh_box
	mi.scale = size
	mi.material_override = mat
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	return body


func _mesh(parent: Node3D, mesh: Mesh, scale: Vector3, pos: Vector3, mat: Material,
		rot_y: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.scale = scale
	mi.position = pos
	mi.rotation.y = rot_y
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build_ground() -> void:
	# The collision box is centred 0.5 m down so its top face is exactly y = 0, and the visible
	# ground plane is lifted to that same y = 0. (They used to disagree by 0.5 m, which made
	# every character look like it floated above the floor, and put the baked navmesh 0.5 m
	# under the ground as well.)
	var size := ARENA_HALF * 2.0 + 8.0
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.position = Vector3(0.0, -0.5, 0.0)
	add_child(body)

	var mi := MeshInstance3D.new()
	mi.name = "GroundMesh"
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	mi.mesh = plane
	mi.material_override = _mat_ground
	mi.position = Vector3(0.0, 0.5, 0.0)  # world y = 0
	body.add_child(mi)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(size, 1.0, size)
	cs.shape = shape
	body.add_child(cs)


func _build_fence() -> void:
	# Kenney fence panels around the arena. Panels are visual; four long, cheap box colliders
	# do the blocking, so the perimeter costs 4 physics bodies instead of 60.
	var half := ARENA_HALF + 1.0
	var span := half * 2.0
	var probe := ModelKit.spawn_kenney("fence_panel", self)
	var panel_width := 3.4
	if probe != null:
		panel_width = ModelKit.world_size(probe).x
		probe.queue_free()

	var per_side := maxi(1, int(round(span / panel_width)))
	var step := span / float(per_side)
	for side in 4:
		var vertical := side >= 2
		for i in per_side:
			var t := -span * 0.5 + step * (float(i) + 0.5)
			var pos := Vector3(t, 0.0, -half) if side == 0 else \
				Vector3(t, 0.0, half) if side == 1 else \
				Vector3(-half, 0.0, t) if side == 2 else Vector3(half, 0.0, t)
			var f := ModelKit.spawn_kenney("fence_panel", self)
			if f != null:
				f.position = pos
				f.rotation.y = 0.0 if not vertical else PI * 0.5

	var rail_height := 1.9
	var rails := [
		Vector3(0.0, rail_height * 0.5, -half), Vector3(0.0, rail_height * 0.5, half),
		Vector3(-half, rail_height * 0.5, 0.0), Vector3(half, rail_height * 0.5, 0.0),
	]
	for i in rails.size():
		var is_vertical := i >= 2
		var size := Vector3(span, rail_height, 0.3) if not is_vertical \
			else Vector3(0.3, rail_height, span)
		var body := _add_box_collider(rails[i], 0.0, size, "BoundaryCollider")
		if body != null:
			body.add_to_group("boundary_collider")




## Box collider with the same position and rotation as the model it belongs to.
func _add_box_collider(pos: Vector3, rot_y: float, size: Vector3,
		tag: String = "", layer: int = 1) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = tag if tag != "" else "StaticCollider"
	body.collision_layer = layer
	body.position = pos
	body.rotation.y = rot_y
	add_child(body)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = Vector3(0.0, size.y * 0.5, 0.0)
	body.add_child(cs)
	return body


## Spawns a model (Kenney or Quaternius), fits its height if asked, and gives it a box
## collider measured from the model itself - never a hand-typed size.
func _place_model(model_name: String, pos: Vector3, rot_y: float, fit_height: float = 0.0,
		inset: float = 1.0, group: String = "prop_collider",
		collider_height_scale: float = 1.0, solid: bool = true,
		layer: int = 1) -> Node3D:
	var node: Node3D = null
	var path := String(ModelKit.MODELS.get(model_name, ""))
	if path.contains("/kenney/"):
		node = ModelKit.spawn_kenney(model_name, self)
	else:
		node = ModelKit.spawn(model_name, self)
	if node == null:
		return null
	if fit_height > 0.0:
		ModelKit.fit_to_height(node, fit_height)
	node.position = pos
	var size := ModelKit.world_size(node)  # measured before rotating, so the box fits
	node.rotation.y = rot_y
	if solid:
		var body := _add_box_collider(pos, rot_y,
			Vector3(size.x * inset, size.y * collider_height_scale, size.z * inset),
			"PropCollider", layer)
		if body != null and group != "":
			body.add_to_group(group)
	return node


func _flat_quad(size: Vector2, pos: Vector3, rot_y: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = size
	mi.mesh = plane
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _build_roads() -> void:
	# A crossroads through the middle plus a dirt track to each house row.
	var inner := ARENA_HALF * 2.0 - 4.0
	_flat_quad(Vector2(9.0, inner), Vector3(0.0, 0.02, 0.0), 0.0, _mat_road)
	_flat_quad(Vector2(9.0, inner), Vector3(0.0, 0.03, 0.0), PI * 0.5, _mat_road)
	for side in [-1.0, 1.0]:
		for z in [-18.5, -6.0, 6.0, 18.5]:
			_flat_quad(Vector2(3.0, 9.0),
				Vector3(side * 12.0, 0.04, z), 0.0, _mat_path)


func _build_houses() -> void:
	# Kenney City Kit Suburban buildings (CC0), scaled by ModelKit.KENNEY_SCALE. Colliders are
	# measured from each model's own footprint, so you cannot walk into a wall.
	var houses := [
		["house_a", Vector3(-17.5, 0.0, -19.0), -PI * 0.5],
		["house_d", Vector3(-17.5, 0.0, -6.5), -PI * 0.5],
		["house_n", Vector3(-17.5, 0.0, 6.5), -PI * 0.5],
		["house_g", Vector3(-17.5, 0.0, 19.0), -PI * 0.5],
		["house_c", Vector3(17.5, 0.0, -19.0), PI * 0.5],
		["house_j", Vector3(17.5, 0.0, -6.5), PI * 0.5],
		["house_a", Vector3(17.5, 0.0, 6.5), PI * 0.5],
		["house_d", Vector3(17.5, 0.0, 19.0), PI * 0.5],
	]
	for h in houses:
		var size := _model_size(String(h[0]), 0.0)
		if _place_model(String(h[0]), h[1], h[2], 0.0, 0.92, "house_collider") != null:
			_register_obstacle(h[1], h[2], size)


var _obstacles: Array[AABB] = []
var _size_cache := {}


## World size of a model at the given fit height (measured once per model).
func _model_size(model_name: String, fit_height: float) -> Vector3:
	var key := "%s@%.2f" % [model_name, fit_height]
	if _size_cache.has(key):
		return _size_cache[key]
	var probe: Node3D = null
	var path := String(ModelKit.MODELS.get(model_name, ""))
	if path.contains("/kenney/"):
		probe = ModelKit.spawn_kenney(model_name, self)
	else:
		probe = ModelKit.spawn(model_name, self)
	if probe == null:
		return Vector3.ONE
	if fit_height > 0.0:
		ModelKit.fit_to_height(probe, fit_height)
	var size := ModelKit.world_size(probe)
	probe.queue_free()
	_size_cache[key] = size
	return size


func _register_obstacle(pos: Vector3, rot_y: float, size: Vector3) -> void:
	# AABB of the rotated footprint, with a little breathing room for pathing.
	var c := cos(rot_y)
	var sn := sin(rot_y)
	var ex := absf(c) * size.x * 0.5 + absf(sn) * size.z * 0.5 + 0.5
	var ez := absf(sn) * size.x * 0.5 + absf(c) * size.z * 0.5 + 0.5
	_obstacles.append(AABB(pos - Vector3(ex, 0.0, ez), Vector3(ex * 2.0, size.y, ez * 2.0)))


func _free_space(pos: Vector3, size: Vector3, rot_y: float) -> bool:
	if absf(pos.x) > ARENA_HALF - 2.0 or absf(pos.z) > ARENA_HALF - 2.0:
		return false
	if Vector2(pos.x, pos.z).length() < 6.5:  # keep the player spawn and camera clear
		return false
	var c := cos(rot_y)
	var sn := sin(rot_y)
	var ex := absf(c) * size.x * 0.5 + absf(sn) * size.z * 0.5
	var ez := absf(sn) * size.x * 0.5 + absf(c) * size.z * 0.5
	var box := AABB(pos - Vector3(ex, 0.0, ez), Vector3(ex * 2.0, 1.0, ez * 2.0))
	for other in _obstacles:
		if box.intersects(other):
			return false
	return true


## Places `count` copies of a model anywhere in the arena that is still free.
func _scatter(model_name: String, count: int, fit_height: float, inset: float,
		group: String = "prop_collider", attempts: int = 400, layer: int = 1) -> int:
	var size := _model_size(model_name, fit_height)
	var placed := 0
	for i in attempts:
		if placed >= count:
			break
		var pos := Vector3(_rng.randf_range(-ARENA_HALF + 3.0, ARENA_HALF - 3.0), 0.0,
			_rng.randf_range(-ARENA_HALF + 3.0, ARENA_HALF - 3.0))
		var rot := _rng.randf_range(0.0, TAU)
		if not _free_space(pos, size, rot):
			continue
		if _place_model(model_name, pos, rot, fit_height, inset, group, 1.0, true, layer) != null:
			_register_obstacle(pos, rot, size)
			placed += 1
	return placed


func _build_trees() -> void:
	# Kenney trees scattered across the whole arena, slim trunk colliders.
	var placed := _scatter("tree_large", 7, 0.0, 0.45)
	placed += _scatter("tree_small", 8, 0.0, 0.45)
	print("[village] trees placed: %d" % placed)


func _build_walls() -> void:
	# Short Kenney fence runs as garden walls, with colliders.
	var placed := 0
	for i in 40:
		if placed >= 5:
			break
		var pos := Vector3(_rng.randf_range(-ARENA_HALF + 4.0, ARENA_HALF - 4.0), 0.0,
			_rng.randf_range(-ARENA_HALF + 4.0, ARENA_HALF - 4.0))
		var rot := _rng.randf_range(0.0, TAU)
		var size := _model_size("fence_panel", 0.0)
		if not _free_space(pos, size, rot):
			continue
		if _place_model("fence_panel", pos, rot, 0.0, 1.0, "prop_collider") != null:
			_register_obstacle(pos, rot, size)
			placed += 1
	print("[village] fence runs placed: %d" % placed)


func _build_crates() -> void:
	# Quaternius + Kenney props, scattered with colliders measured from each model.
	# layer 1 = blocks the camera too (tall things), layer 2 = low props that only block
	# movement, so a cone or a pallet can never push the camera around
	var plan := [
		["container_green", 2, 2.6, 1.0, 1], ["container_red", 2, 2.6, 1.0, 1],
		["barrier", 3, 1.0, 1.0, 1],
		["barrel", 4, 1.2, 1.0, 2], ["pallet", 3, 0.35, 1.0, 2],
		["cinder_block", 3, 0.5, 1.0, 2], ["trash_bag", 3, 0.9, 1.0, 2],
		["traffic_cone", 3, 0.7, 1.0, 2], ["hydrant", 2, 1.0, 1.0, 2],
		["planter", 2, 0.6, 1.0, 2],
	]
	var total := 0
	for entry in plan:
		total += _scatter(String(entry[0]), int(entry[1]), float(entry[2]), float(entry[3]),
			"prop_collider", 400, int(entry[4]))
	print("[village] props placed: %d" % total)


# ---------------------------------------------------------------- navigation

func _physics_process(_delta: float) -> void:
	if _bake_frames > 0:
		_bake_frames -= 1
		if _bake_frames == 0:
			_bake_navigation()
			_bake_frames = -1  # publish on the next frame
		return
	if _bake_frames == -1:
		# Baking fills the resource, but the region only uploads its polygons to the
		# navigation map when the mesh is assigned again afterwards.
		set_navigation_mesh(navigation_mesh)
		NavigationServer3D.map_force_update(get_world_3d().navigation_map)
		baked = true
		_bake_frames = 0
		set_physics_process(false)


func _bake_navigation() -> void:
	var nav := NavigationMesh.new()
	nav.agent_radius = 0.5
	nav.agent_height = 1.75
	nav.agent_max_climb = 0.2
	nav.agent_max_slope = 45.0
	nav.cell_size = 0.25
	# Fine vertical cells keep the baked surface on the ground line (coarse cells lifted the
	# whole navmesh ~0.5 m above the floor).
	nav.cell_height = 0.05
	# Bake from the visual meshes, not the colliders: a BoxShape3D is rasterised by Recast as
	# its top surface only, so anything taller than agent_height (the houses) would leave
	# walkable ground underneath and zombies would try to walk through walls.
	nav.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_MESH_INSTANCES
	nav.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	navigation_mesh = nav
	# Synchronous bake: the village is small, and zombies need paths straight away.
	bake_navigation_mesh(false)


## True when a position is on the asphalt crossroads (stone footsteps) rather than the
## grass/dirt (sand footsteps).
func is_on_road(pos: Vector3) -> bool:
	return absf(pos.x) < 4.6 or absf(pos.z) < 4.6


func _collect_points() -> void:
	# Spawn ring: just inside the fence, so zombies come in from the edges.
	spawn_anchors.clear()
	for i in 12:
		var ang := TAU * float(i) / 12.0 + 0.26
		spawn_anchors.append(Vector3(cos(ang) * 22.0, 0.0, sin(ang) * 22.0))
	# Alleys and corners between the houses.
	spawn_anchors.append_array([
		Vector3(-20.0, 0.0, 20.0), Vector3(20.0, 0.0, 20.0),
		Vector3(-20.0, 0.0, -20.0), Vector3(20.0, 0.0, -20.0),
		Vector3(0.0, 0.0, -23.0), Vector3(0.0, 0.0, 23.0),
	])

	# Fixed pickup spots, spread over the map: behind houses, between crates, by the trees.
	pickup_spots = [
		Vector3(-15.5, 0.0, -12.5), Vector3(14.5, 0.0, -14.0),
		Vector3(-13.0, 0.0, 9.0), Vector3(16.0, 0.0, 12.0),
		Vector3(0.0, 0.0, -12.0), Vector3(-19.0, 0.0, 0.0),
		Vector3(19.0, 0.0, 0.0), Vector3(0.0, 0.0, 12.0),
		Vector3(-6.0, 0.0, 19.0), Vector3(7.0, 0.0, -20.0),
	]


# ---------------------------------------------------------------- queries

## A reachable point on the navigation mesh, at least `min_distance` from the player.
func pick_spawn_point(player_pos: Vector3, min_distance: float = MIN_SPAWN_DISTANCE) -> Vector3:
	if not baked:
		return Vector3.ZERO
	var map := get_world_3d().navigation_map
	var fallback := Vector3.INF
	for i in 48:
		var anchor: Vector3 = spawn_anchors[_rng.randi() % spawn_anchors.size()]
		var point := NavigationServer3D.map_get_closest_point(map, anchor)
		if point == Vector3.ZERO:
			continue
		if fallback == Vector3.INF:
			fallback = point
		if point.distance_to(player_pos) < min_distance:
			continue
		if not _clear_of_geometry(point):
			continue
		if not _reachable(map, point, player_pos):
			continue
		return point
	if fallback != Vector3.INF:
		return fallback
	# No navigation mesh at all (should not happen): spread out around the player instead.
	var ang := _rng.randf() * TAU
	return Vector3(clampf(player_pos.x + cos(ang) * 18.0, -ARENA_HALF, ARENA_HALF), 0.0,
		clampf(player_pos.z + sin(ang) * 18.0, -ARENA_HALF, ARENA_HALF))


## A pickup spot on the map, away from the player and from crates already on the ground.
func pick_pickup_spot(player_pos: Vector3, taken: Array = [], min_distance: float = 7.0) -> Vector3:
	if not baked:
		return Vector3.ZERO
	var map := get_world_3d().navigation_map
	var candidates: Array[Vector3] = []
	for spot in pickup_spots:
		var point := NavigationServer3D.map_get_closest_point(map, spot)
		if point == Vector3.ZERO:
			point = spot
		if point.distance_to(player_pos) < min_distance:
			continue
		var blocked := false
		for t in taken:
			if point.distance_to(t) < 3.0:
				blocked = true
				break
		if blocked:
			continue
		candidates.append(point)
	if candidates.is_empty():
		for spot in pickup_spots:
			var point2 := NavigationServer3D.map_get_closest_point(map, spot)
			candidates.append(point2 if point2 != Vector3.ZERO else spot)
	return candidates[_rng.randi() % candidates.size()]


## True when a zombie-sized sphere can stand at `point` without touching any collider.
func _clear_of_geometry(point: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var params := PhysicsShapeQueryParameters3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.55
	params.shape = sphere
	params.transform = Transform3D(Basis(), point + Vector3(0.0, 0.9, 0.0))
	params.collide_with_bodies = true
	params.collide_with_areas = false
	var hits := space.intersect_shape(params, 1)
	return hits.is_empty()


func _reachable(map: RID, from: Vector3, to: Vector3) -> bool:
	var path := NavigationServer3D.map_get_path(map, from, to, true)
	if path.is_empty():
		return false
	return path[path.size() - 1].distance_to(to) < 2.5
