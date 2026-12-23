class_name Weapon
extends Resource
## Exported stats for one gun. Add a new weapon by adding a .tres and one line in
## scripts/player.gd - no new code paths.

@export var id := "pistol"
@export var display_name := "PISTOL"
@export var damage := 34.0
@export var pellets := 1
@export var spread_deg := 0.0
@export var fire_rate := 0.45
@export var weapon_range := 32.0
@export var infinite_ammo := false
@export var start_ammo := 0
@export var max_ammo := 0
@export var ammo_per_pickup := 0
@export var unlock_wave := 1
@export var falloff_start := 0.0
@export var falloff_end := 0.0
@export var falloff_min := 1.0
@export var sound := "shoot"
@export var muzzle_color := Color(1.0, 0.85, 0.45)
@export var muzzle_energy := 4.0
@export var muzzle_size := 0.12
