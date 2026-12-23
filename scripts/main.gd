extends Node
## Game manager: state machine, world building, waves, scoring, local save.

const SAVE_PATH := "user://zombie_survival.cfg"
const MAX_ZOMBIES := 30
const ARENA_HALF := 26.0

const ZOMBIE_SCENE := preload("res://scenes/Zombie.tscn")
const TYPE_WALKER: ZombieType = preload("res://data/walker.tres")
const TYPE_RUNNER: ZombieType = preload("res://data/runner.tres")
const TYPE_TANK: ZombieType = preload("res://data/tank.tres")
const RUNNER_FROM_WAVE := 3
const TANK_FROM_WAVE := 5

# Over-the-shoulder camera, same starting values as scenes/Street.tscn:
# 2.8 m behind, 0.62 m to the character's right (so the character sits LEFT of the crosshair),
# 1.62 m up, 70 degree FOV.
const CAM_DISTANCE := 2.8
const CAM_HEIGHT := 1.62
const CAM_SHOULDER := 0.62
const CAM_SHOULDER_Y := 0.18
const CAM_FOV := 70.0
const MIN_CAM_DISTANCE := 1.1
const CAM_PULL_IN_RATE := 12.0   # m/s when something gets between the camera and the player
const CAM_EASE_OUT_RATE := 4.0   # m/s when it clears again
const CAM_DISTANCE_DEADBAND := 0.15  # ignore sub-15 cm chatter from thin props
const PITCH_MIN := -0.95
const PITCH_MAX := 1.00
const LOOK_SENS := 0.004

enum State { MENU, PLAYING, PAUSED, GAME_OVER }

var state: int = State.MENU
var score := 0
var high_score := 0
var wave := 0
var zombies_alive := 0

var _to_spawn := 0
var _spawn_cd := 0.0
var _wave_break := 0.0
var _wave_active := false
var _incoming_shown := false
var _is_touch_device := false
var _ammo_dry := 0.0
var _last_health := Player.MAX_HEALTH

var world: Node3D
var village: Village
var cam_rig: Node3D
var cam_pitch: Node3D
var camera: Camera3D
var spring: SpringArm3D
var cam_yaw := 0.0
var cam_pitch_angle := 0.15
var _cam_dist := CAM_DISTANCE
var _cam_target := CAM_DISTANCE
var _nudge := 1.0
var _ground_rid := RID()
var _fire_held := false
# Free Fire style aim magnetism: while the trigger is held the camera is pulled gently onto a
# zombie that is already close to the crosshair.
const AIM_MAGNET_DEG := 25.0
const AIM_MAGNET_RATE := 6.0
var _shake := 0.0
var player: Player = null
var ui: GameUI
var sfx: Sfx
var zombies_root: Node3D
var pickups_root: Node3D
var effects_root: Node3D


func _ready() -> void:
	# run our physics step AFTER the player has moved, so the camera never trails a frame
	process_physics_priority = 10
	randomize()
	Settings.load_settings()
	_is_touch_device = DisplayServer.is_touchscreen_available()
	_load_save()
	_build_world()

	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	sfx.apply_volumes()

	ui = GameUI.new()
	ui.name = "UI"
	ui.sfx = sfx
	add_child(ui)
	ui.play_pressed.connect(start_game)
	ui.restart_pressed.connect(start_game)
	ui.resume_pressed.connect(resume_game)
	ui.menu_pressed.connect(go_to_menu)
	ui.pause_pressed.connect(pause_game)
	ui.touch.move_changed.connect(_on_move_changed)
	ui.touch.fire_changed.connect(_on_fire_changed)
	ui.touch.look_changed.connect(_on_look_changed)
	ui.touch.switch_pressed.connect(_on_switch_weapon)

	go_to_menu()

	if "--smoketest" in OS.get_cmdline_user_args():
		start_game()
		print("[smoketest] game started")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == State.PLAYING:
			pause_game()
		elif state == State.PAUSED:
			resume_game()


# ---------------------------------------------------------------- world

func _build_world() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)

	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.06, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.53, 0.6)
	env.ambient_light_energy = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.09, 0.1, 0.14)
	env.fog_density = 0.012
	we.environment = env
	world.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	world.add_child(sun)

	# The village: houses, trees, walls, crates and the boundary fence, all inside one
	# NavigationRegion3D that bakes its own navigation mesh from these collision shapes.
	village = Village.new()
	village.name = "Village"
	world.add_child(village)
	village.build()
	var ground_body := village.get_node_or_null("Ground")
	if ground_body is StaticBody3D:
		_ground_rid = (ground_body as StaticBody3D).get_rid()

	# Third-person orbit rig, PUBG style: the rig sits on the player and yaws,
	# a pitch arm tilts, and the camera hangs CAM_DISTANCE behind on that arm.
	# The camera is rotated 180 degrees so it looks back at the pivot.
	cam_rig = Node3D.new()
	cam_rig.name = "CameraRig"
	world.add_child(cam_rig)

	cam_pitch = Node3D.new()
	cam_pitch.name = "CameraPitch"
	cam_rig.add_child(cam_pitch)

	# SpringArm3D keeps the camera out of walls, containers and trees: it casts a small
	# sphere backwards and shortens the arm when something is in the way.
	spring = SpringArm3D.new()
	spring.name = "SpringArm"
	spring.position = Vector3(-CAM_SHOULDER, CAM_SHOULDER_Y, 0.0)
	spring.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	spring.spring_length = CAM_DISTANCE
	spring.margin = 0.2
	var probe := SphereShape3D.new()
	probe.radius = 0.18
	spring.shape = probe
	spring.collision_mask = 1
	cam_pitch.add_child(spring)

	# The camera hangs on the pitch node, and the SpringArm3D above reports how far it may
	# safely sit. Driving the distance from the arm's hit length lets it be smoothed, which is
	# what stops the character flickering when the arm snaps in and out while running.
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.position = Vector3(-CAM_SHOULDER, CAM_SHOULDER_Y, -CAM_DISTANCE)
	camera.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	camera.fov = CAM_FOV
	camera.near = 0.08
	camera.far = 160.0
	cam_pitch.add_child(camera)
	camera.current = true

	zombies_root = Node3D.new()
	zombies_root.name = "Zombies"
	world.add_child(zombies_root)
	pickups_root = Node3D.new()
	pickups_root.name = "Pickups"
	world.add_child(pickups_root)
	effects_root = Node3D.new()
	effects_root.name = "Effects"
	world.add_child(effects_root)


func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


# ---------------------------------------------------------------- state

func start_game() -> void:
	get_tree().paused = false
	_clear_entities()
	score = 0
	wave = 0
	zombies_alive = 0
	_to_spawn = 0
	_spawn_cd = 0.0
	_wave_break = 0.0
	_wave_active = false
	cam_yaw = 0.0
	cam_pitch_angle = 0.15
	ui.touch.reset()
	_spawn_player()
	_update_camera(1.0)
	state = State.PLAYING
	ui.set_score(0)
	ui.set_wave(0)
	ui.set_health(player.health, Player.MAX_HEALTH)
	ui.clear_banners()
	ui.show_hud()
	_start_wave(1)


func pause_game() -> void:
	if state != State.PLAYING:
		return
	state = State.PAUSED
	get_tree().paused = true
	ui.show_pause()


func resume_game() -> void:
	if state != State.PAUSED:
		return
	state = State.PLAYING
	get_tree().paused = false
	ui.show_hud()


func go_to_menu() -> void:
	get_tree().paused = false
	state = State.MENU
	_clear_entities()
	ui.show_menu(high_score)


func game_over() -> void:
	state = State.GAME_OVER
	get_tree().paused = false
	var is_new := score > high_score
	if is_new:
		high_score = score
		_save()
	if sfx:
		sfx.play("gameover", -4.0)
	ui.show_game_over(score, high_score, is_new)


func _spawn_player() -> void:
	player = Player.new()
	player.name = "Player"
	player.sfx = sfx
	player.effects_root = effects_root
	player.position = Vector3(0.0, 1.2, 0.0)
	world.add_child(player)
	player.died.connect(_on_player_died)
	player.health_changed.connect(_on_player_health)
	player.weapon_changed.connect(ui.set_weapon)
	player.village = village
	sfx.spatial_root = effects_root
	sfx.warmup()  # decode every sound now, so the first shot does not hitch
	_last_health = player.health
	cam_rig.position = Vector3.ZERO
	# The spring arm must not collide with the player it is following.
	if spring != null:
		spring.clear_excluded_objects()
		spring.add_excluded_object(player.get_rid())


func _clear_entities() -> void:
	for root in [zombies_root, pickups_root, effects_root]:
		if root == null:
			continue
		for c in root.get_children():
			c.queue_free()
	if player != null and is_instance_valid(player):
		player.queue_free()
	player = null
	zombies_alive = 0


# ---------------------------------------------------------------- waves

func _start_wave(n: int) -> void:
	wave = n
	_to_spawn = 4 + n * 2
	_wave_active = true
	_incoming_shown = false
	_spawn_cd = 0.0
	ui.set_wave(n)
	ui.show_banner("WAVE %d" % n)
	var unlocked := ""
	if player != null and is_instance_valid(player):
		unlocked = player.unlock_for_wave(n)
	if unlocked != "":
		ui.show_banner("%s UNLOCKED" % unlocked)
	_spawn_wave_supplies(n)
	if sfx:
		sfx.play("wave", -2.0)


func _physics_process(delta: float) -> void:
	# The camera is updated in the physics step, after the player has moved. Doing it in
	# _process left the camera one frame behind the character, which is what made it look like
	# the character was shaking/blinking while running.
	if state != State.PLAYING:
		return
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	_update_camera(delta)


func _process(delta: float) -> void:
	if state != State.PLAYING:
		return
	if player == null or not is_instance_valid(player) or not player.alive:
		return
	_apply_aim_magnetism(delta)
	# keep the player's facing in step with the camera within the same frame; the camera
	# transform itself is updated in _physics_process (see there)
	player.cam_yaw = cam_yaw

	if _wave_active:
		if _to_spawn > 0:
			_spawn_cd -= delta
			if _spawn_cd <= 0.0 and zombies_alive < MAX_ZOMBIES:
				_spawn_cd = maxf(0.3, 1.0 - 0.05 * float(wave))
				_spawn_zombie()
		elif zombies_alive <= 0:
			_wave_active = false
			score += 25 * wave
			ui.set_score(score)
			_wave_break = 4.0
			_incoming_shown = false
			ui.show_banner("WAVE %d CLEARED" % wave)
			if sfx:
				sfx.play("wave", -2.0, 1.15)
	else:
		_wave_break -= delta
		if not _incoming_shown and _wave_break <= 2.0:
			_incoming_shown = true
			ui.show_banner("WAVE %d INCOMING" % (wave + 1))
		if _wave_break <= 0.0:
			_start_wave(wave + 1)

	# Fairness: never leave the player stuck with no ammo and nothing to pick up.
	if player.ammo <= 0:
		_ammo_dry += delta
		if _ammo_dry > 6.0 and not _has_pickup("ammo"):
			_ammo_dry = 0.0
			_spawn_pickup_near_player("ammo")
	else:
		_ammo_dry = 0.0


func _spawn_wave_supplies(n: int) -> void:
	_spawn_pickup_near_player("ammo")
	if n >= 2:
		_spawn_pickup_near_player("health")


func _spawn_pickup_near_player(kind: String) -> void:
	if player == null or not is_instance_valid(player):
		return
	var taken: Array = []
	if pickups_root != null:
		for p in pickups_root.get_children():
			if p is Node3D:
				taken.append((p as Node3D).global_position)
	var pos := Vector3.ZERO
	if village != null and is_instance_valid(village):
		pos = village.pick_pickup_spot(player.global_position, taken)
	if pos == Vector3.ZERO:
		var ang := randf() * TAU
		pos = player.global_position + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(4.0, 7.0)
		pos.x = clampf(pos.x, -ARENA_HALF + 2.0, ARENA_HALF - 2.0)
		pos.z = clampf(pos.z, -ARENA_HALF + 2.0, ARENA_HALF - 2.0)
	_spawn_pickup(pos, kind)


func _has_pickup(kind: String) -> bool:
	if pickups_root == null:
		return false
	for p in pickups_root.get_children():
		if p is Pickup and p.kind == kind:
			return true
	return false


## How far back the camera can sit before something blocks it.
func _camera_ray_distance() -> float:
	if player == null or not is_instance_valid(player):
		return CAM_DISTANCE
	var space := world.get_world_3d().direct_space_state
	if space == null:
		return CAM_DISTANCE
	var from: Vector3 = cam_pitch.global_transform * Vector3(-CAM_SHOULDER, CAM_SHOULDER_Y, 0.0)
	var back: Vector3 = -cam_pitch.global_transform.basis.z.normalized()
	var exclude: Array[RID] = [player.get_rid()]
	if _ground_rid.is_valid():
		exclude.append(_ground_rid)  # the floor is not a wall: it must not pull the camera in
	var q := PhysicsRayQueryParameters3D.create(from, from + back * (CAM_DISTANCE + 0.4), 1, exclude)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return CAM_DISTANCE
	var d := from.distance_to(hit.position) - 0.25
	return clampf(d, MIN_CAM_DISTANCE, CAM_DISTANCE)


## Pulls the view onto a zombie near the crosshair while firing (Free Fire style). It only
## works inside AIM_MAGNET_DEG, so it can never spin the camera around on its own.
func _apply_aim_magnetism(delta: float) -> void:
	if not _fire_held or player == null or not is_instance_valid(player):
		return
	var target = player.call("nearest_zombie")
	if target == null or not is_instance_valid(target):
		return
	var d: Vector3 = (target as Node3D).global_position - player.global_position
	if Vector2(d.x, d.z).length() < 0.5:
		return
	var want := atan2(d.x, d.z)
	var diff := wrapf(want - cam_yaw, -PI, PI)
	if absf(diff) > deg_to_rad(AIM_MAGNET_DEG):
		return
	cam_yaw += diff * clampf(delta * AIM_MAGNET_RATE, 0.0, 1.0)


func _update_camera(delta: float) -> void:
	# Snap the rig onto the player. A lerped rig made the character jitter and blink on screen
	# while running, because the camera kept chasing a position it never reached.
	cam_rig.position = Vector3(player.global_position.x, CAM_HEIGHT, player.global_position.z)
	cam_rig.rotation.y = cam_yaw
	cam_pitch.rotation.x = cam_pitch_angle

	# The distance is smoothed both ways: pulling in fast (so the camera never sits inside a
	# wall) and easing back out slowly. Without this the arm snapped in and out as the player
	# ran past trees and props, which made the character flicker on screen.
	# Distance from a fresh raycast; the SpringArm3D's own hit length is used to tighten it when
	# both agree something is in the way. (Godot's SpringArm3D keeps a stale hit length while the
	# player stands still, so it cannot be the only source.)
	var want := _camera_ray_distance()
	# The arm only tightens the distance when the ray already found something, so a stale arm
	# reading can never hold the camera in once the way is clear.
	if spring != null and want < CAM_DISTANCE - 0.01:
		want = maxf(MIN_CAM_DISTANCE, minf(want, spring.get_hit_length()))
	# Deadband: a traffic cone or a tree edge brushing the arm must not move the camera at all,
	# otherwise it chatters every frame and the character flickers.
	if absf(want - _cam_target) > CAM_DISTANCE_DEADBAND:
		_cam_target = want
	var rate := CAM_PULL_IN_RATE if _cam_target < _cam_dist else CAM_EASE_OUT_RATE
	_cam_dist = move_toward(_cam_dist, _cam_target, delta * rate)

	var shake := Vector3.ZERO
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 2.2)
		var amount := _shake * _shake * 0.45
		shake = Vector3(randf_range(-amount, amount), randf_range(-amount, amount), 0.0)
	camera.position = Vector3(-CAM_SHOULDER + shake.x, CAM_SHOULDER_Y + shake.y, -_cam_dist)
	player.cam_yaw = cam_yaw


func add_shake(amount: float) -> void:
	_shake = clampf(maxf(_shake, amount), 0.0, 1.0)


func _on_look_changed(relative: Vector2) -> void:
	# Drag right turns the view right (yaw decreases), drag down looks down (camera rises).
	var sens := LOOK_SENS * Settings.camera_sensitivity
	cam_yaw -= relative.x * sens
	cam_pitch_angle = clampf(cam_pitch_angle + relative.y * sens, PITCH_MIN, PITCH_MAX)
	if state == State.PLAYING and player != null and is_instance_valid(player):
		_update_camera(0.0)


func _spawn_zombie() -> void:
	if player == null or not is_instance_valid(player):
		return
	_to_spawn -= 1
	var pos := Vector3.ZERO
	if village != null and is_instance_valid(village):
		pos = village.pick_spawn_point(player.global_position, Village.MIN_SPAWN_DISTANCE)
	if pos == Vector3.ZERO:
		var ang := randf() * TAU
		var dist := randf_range(15.0, 22.0)
		pos = player.global_position + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		pos.x = clampf(pos.x, -ARENA_HALF, ARENA_HALF)
		pos.z = clampf(pos.z, -ARENA_HALF, ARENA_HALF)
	pos.y = 1.2

	var z := ZOMBIE_SCENE.instantiate() as Zombie
	z.type = _pick_zombie_type()
	z.wave = wave
	z.target = player
	z.sfx = sfx
	z.effects_root = effects_root
	# Position before entering the tree: a body added at the origin overlaps whatever is
	# there for one physics frame and gets shoved / carried as a moving platform.
	z.position = pos
	zombies_root.add_child(z)
	z.died.connect(_on_zombie_died)
	zombies_alive += 1


func _pick_zombie_type() -> ZombieType:
	var r := randf()
	if wave >= TANK_FROM_WAVE:
		if r < 0.20:
			return TYPE_TANK
		if r < 0.45:
			return TYPE_RUNNER
		return TYPE_WALKER
	if wave >= RUNNER_FROM_WAVE:
		if r < 0.30:
			return TYPE_RUNNER
		return TYPE_WALKER
	return TYPE_WALKER


func _on_zombie_died(pos: Vector3, points: int) -> void:
	zombies_alive = maxi(0, zombies_alive - 1)
	score += points + wave
	ui.set_score(score)
	if randf() < 0.35:
		_spawn_pickup(pos, "ammo")
	elif randf() < 0.18:
		_spawn_pickup(pos, "health")


func _spawn_pickup(pos: Vector3, kind: String) -> void:
	var p := Pickup.new()
	p.kind = kind
	p.sfx = sfx
	p.position = Vector3(pos.x, 0.6, pos.z)
	pickups_root.add_child(p)


func _on_player_health(current: float, max_health: float) -> void:
	ui.set_health(current, max_health)
	if current < _last_health:
		ui.flash_damage()
		add_shake(0.55)
		if _is_touch_device:
			Input.vibrate_handheld(70)
	_last_health = current


func _on_player_died() -> void:
	game_over()


func _on_move_changed(v: Vector2) -> void:
	if player != null and is_instance_valid(player):
		player.move_input = v


func _on_switch_weapon() -> void:
	if player != null and is_instance_valid(player) and state == State.PLAYING:
		player.cycle_weapon()


func _on_fire_changed(held: bool) -> void:
	_fire_held = held
	if player != null and is_instance_valid(player):
		player.touch_fire = held


# ---------------------------------------------------------------- save

func _load_save() -> void:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) == OK:
		high_score = int(cf.get_value("score", "high_score", 0))


func _save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("score", "high_score", high_score)
	var err := cf.save(SAVE_PATH)
	if err != OK:
		push_warning("Could not save high score: %d" % err)
