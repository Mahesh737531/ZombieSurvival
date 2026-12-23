class_name ModelKit
extends RefCounted
## Helpers for the Quaternius "Zombie Apocalypse Kit" models in assets/models/ (CC0 1.0).
## Keeps every model path, scale fix and animation lookup in one place.

const MODELS := {
	# characters (skinned, animated)
	"player": "res://assets/models/Characters_Sam.gltf",
	"zombie_walker": "res://assets/models/Zombie_Basic.gltf",
	"zombie_runner": "res://assets/models/Zombie_Arm.gltf",
	"zombie_tank": "res://assets/models/Zombie_Chubby.gltf",
	# props
	"barrel": "res://assets/models/Barrel.gltf",
	"container_green": "res://assets/models/Container_Green.gltf",
	"container_red": "res://assets/models/Container_Red.gltf",
	"pallet": "res://assets/models/Pallet.gltf",
	"cinder_block": "res://assets/models/CinderBlock.gltf",
	"trash_bag": "res://assets/models/TrashBag_1.gltf",
	"traffic_cone": "res://assets/models/TrafficCone_1.gltf",
	"barrier": "res://assets/models/PlasticBarrier.gltf",
	"street_lights": "res://assets/models/StreetLights.gltf",
	"hydrant": "res://assets/models/FireHydrant.gltf",
	"blood": "res://assets/models/Blood_1.gltf",
	"water_tower": "res://assets/models/WaterTower.gltf",
	"pickup": "res://assets/models/Vehicle_Pickup.gltf",
	# standalone guns, used for the gun in the RIGHT hand
	"gun_pistol": "res://assets/models/Pistol.gltf",
	"gun_shotgun": "res://assets/models/Shotgun.gltf",
	"gun_machinegun": "res://assets/models/SMG.gltf",
	# Kenney "City Kit Suburban" (CC0) - village buildings, trees and fences
	"house_a": "res://assets/models/kenney/building-type-a.glb",
	"house_c": "res://assets/models/kenney/building-type-c.glb",
	"house_d": "res://assets/models/kenney/building-type-d.glb",
	"house_g": "res://assets/models/kenney/building-type-g.glb",
	"house_j": "res://assets/models/kenney/building-type-j.glb",
	"house_n": "res://assets/models/kenney/building-type-n.glb",
	"tree_large": "res://assets/models/kenney/tree-large.glb",
	"tree_small": "res://assets/models/kenney/tree-small.glb",
	"fence_panel": "res://assets/models/kenney/fence.glb",
	"fence_low": "res://assets/models/kenney/fence-low.glb",
	"planter": "res://assets/models/kenney/planter.glb",
}

# The kit is modelled at roughly human scale but the proportions differ per character, so
# each instance is rescaled to a target height.
const PLAYER_HEIGHT := 1.78
const ZOMBIE_HEIGHT := 1.75

# Kenney's city kit is modelled in "tiles" (a two-storey house is ~1.14 tiles tall), so the
# whole kit is scaled by one factor to land at village size next to the 1.78 m player:
# buildings 5.2-8.1 m, trees 4.0-5.4 m, fence panels 1.9 m tall and 3.4 m wide.
const KENNEY_SCALE := 7.0

var _cache := {}


static func load_model(model_name: String) -> PackedScene:
	if not MODELS.has(model_name):
		push_warning("ModelKit: unknown model '%s'" % model_name)
		return null
	return load(MODELS[model_name])


## Instantiates a model, parents it, and returns the root (null if the model is missing).
static func spawn(model_name: String, parent: Node3D) -> Node3D:
	var packed := load_model(model_name)
	if packed == null:
		return null
	var node: Node3D = packed.instantiate()
	node.name = model_name.capitalize().replace(" ", "")
	parent.add_child(node)
	return node


## Height of the model in its own space (bind pose), from its mesh AABBs.
static func model_height(node: Node3D) -> float:
	var top := 0.0
	for m in meshes_in(node):
		var aabb: AABB = m.get_aabb()
		top = maxf(top, aabb.position.y + aabb.size.y)
	return top


## Instantiates a Kenney kit model at the kit's world scale (base at y = 0).
static func spawn_kenney(model_name: String, parent: Node3D) -> Node3D:
	var node := spawn(model_name, parent)
	if node == null:
		return null
	node.scale = Vector3.ONE * KENNEY_SCALE
	return node


## World-space size of a model (after its current scale).
static func world_size(node: Node3D) -> Vector3:
	var box := AABB()
	var first := true
	for m in meshes_in(node):
		var aabb: AABB = m.global_transform * m.get_aabb()
		box = aabb if first else box.merge(aabb)
		first = false
	if first:
		return Vector3.ONE * 0.5
	return box.size


## Every mesh that belongs to the model itself. Helper meshes the game adds (the muzzle
## flash) are skipped, so measuring the model is not thrown off by a 2 m effect sphere.
static func meshes_in(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in node.find_children("*", "MeshInstance3D", true, false):
		if String(c.name).begins_with("Muzzle") or String(c.name).begins_with("Tracer"):
			continue
		out.append(c as MeshInstance3D)
	return out


static func find_anim_player(node: Node) -> AnimationPlayer:
	for c in node.find_children("*", "AnimationPlayer", true, false):
		return c as AnimationPlayer
	return null


static func find_node_named(node: Node, target: String) -> Node:
	for c in node.find_children("*", "", true, false):
		if c.name == target:
			return c
	return null


## Plays the first animation that exists from `candidates`. Returns its name ("" if none).
static func play(anim: AnimationPlayer, candidates: Array, speed: float = 1.0,
		loop: bool = true) -> String:
	if anim == null:
		return ""
	for c in candidates:
		if anim.has_animation(c):
			if anim.current_animation != c:
				anim.play(c, 0.12)
			anim.speed_scale = speed
			anim.get_animation(c).loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
			return c
	return ""


## Rescales the model so it is `target_height` tall, and lifts it so its feet sit at y = 0.
static func fit_to_height(node: Node3D, target_height: float) -> float:
	var h := model_height(node)
	if h <= 0.01:
		return 1.0
	var s := target_height / h
	node.scale = Vector3.ONE * s
	return s


## Gives every mesh its own material copy so one instance can be tinted without touching
## the others (skinned meshes share their materials otherwise).
static func duplicate_materials(node: Node3D) -> Array[StandardMaterial3D]:
	var made: Array[StandardMaterial3D] = []
	for m in meshes_in(node):
		var mat := m.get_active_material(0)
		if mat is StandardMaterial3D:
			var copy: StandardMaterial3D = (mat as StandardMaterial3D).duplicate()
			m.set_surface_override_material(0, copy)
			made.append(copy)
		for i in m.mesh.get_surface_count() if m.mesh != null else 0:
			var s_mat := m.get_active_material(i)
			if s_mat is StandardMaterial3D and not made.has(s_mat):
				var copy2: StandardMaterial3D = (s_mat as StandardMaterial3D).duplicate()
				m.set_surface_override_material(i, copy2)
				made.append(copy2)
	return made
