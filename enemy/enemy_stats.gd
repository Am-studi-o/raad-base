extends Resource
class_name EnemyStats
## Per-creature stats. Health lives here, not in CombatConfig, so a small troll and a stronger path
## enemy can differ without touching code. Sword damage is 20: 100 hp = 5 hits, 200 hp = 10 hits.

@export var display_name : String = "creature"
@export var max_health : int = 100
@export var damage_per_hit : int = CombatConfig.ENEMY_DAMAGE
@export var move_speed : float = CombatConfig.CHASE_SPEED
@export var detect_range : float = CombatConfig.DETECT_RANGE
@export var attack_range : float = CombatConfig.ATTACK_RANGE
@export var attack_cooldown : float = CombatConfig.ATTACK_COOLDOWN
