class_name ZombieType
extends Resource
## Exported stat block for one zombie kind. Assign it to the `type` property of the
## base Zombie scene instead of copying zombie code per variant.

@export var kind := "walker"
@export var speed := 2.4
@export var max_health := 60.0
@export var health_per_wave := 10.0
@export var damage := 8.0
@export var attack_interval := 1.0
@export var body_scale := 1.0
@export var body_color := Color(0.36, 0.55, 0.28)
@export var score_value := 10
