extends CharacterBody3D
## A real creature: the Cave Troll model with its OWN 117-bone skeleton and its OWN eight clips
## (idle, idle_break, walk, run, attack1, attack2, take_damage, death). Nothing here is a renamed
## copy of another creature's animation set, and nothing is a reskinned mannequin.

const MODEL := "res://assets/enemies/troll/troll.glb"

@export var stats : EnemyStats
@export var detect_range : float = 12.0
@export var attack_range : float = 2.6
@export var attack_cooldown : float = 1.8
@export var move_speed : float = 1.6
@export var turn_speed : float = 6.0
@export var attack_damage : int = 12

var health : int = 100
var dead := false
## One hit per swing: the second damage path in the same frame must be refused.
var _hurt_lock_until := 0.0
var _ap : AnimationPlayer
var _player : Node3D
var _cooldown := 0.0
var _attacking := false
var _struck := false
var _spawn : Vector3

func _ready() -> void:
	add_to_group("targets")
	if stats != null:
		health = stats.max_health
		detect_range = stats.detect_range
		attack_range = stats.attack_range
		attack_cooldown = stats.attack_cooldown
		move_speed = stats.move_speed
		attack_damage = stats.damage_per_hit
	var ps: PackedScene = load(MODEL)
	if ps != null:
		var m := ps.instantiate() as Node3D
		add_child(m)
		_ap = m.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _ap != null:
			print("[TROLL] clips=", _ap.get_animation_list())
			_play("idle")
		else:
			print("[TROLL] no AnimationPlayer in the model")
	else:
		print("[TROLL] model missing")
	_spawn = global_position
	_player = get_tree().get_first_node_in_group("player") as Node3D
	print("[TROLL] ready hp=", health, " detect=", detect_range, " attack_range=", attack_range)

func _play(clip: String, blend: float = 0.15) -> void:
	if _ap == null or not _ap.has_animation(clip):
		return
	if _ap.current_animation == clip:
		return
	_ap.play(clip, blend)

func _physics_process(delta: float) -> void:
	if dead:
		return
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	_cooldown = maxf(0.0, _cooldown - delta)
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player != null and not _attacking:
		var to := _player.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < detect_range:
			var want := atan2(-to.x, -to.z)
			rotation.y = lerp_angle(rotation.y, want, clampf(turn_speed * delta, 0.0, 1.0))
			if d > attack_range:
				var dir := to.normalized()
				velocity.x = dir.x * move_speed
				velocity.z = dir.z * move_speed
				_play("walk")
			else:
				velocity.x = 0.0
				velocity.z = 0.0
				_play("idle")
				if _cooldown <= 0.0:
					_start_attack()
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			_play("idle")
	move_and_slide()

func _start_attack() -> void:
	_attacking = true
	_struck = false
	_cooldown = attack_cooldown
	var clip := "attack1" if randf() < 0.6 else "attack2"
	_play(clip, 0.08)
	var len := _ap.get_animation(clip).length if _ap != null and _ap.has_animation(clip) else 1.0
	## The damage lands in the middle of the swing, never on the button press.
	await get_tree().create_timer(len * 0.45).timeout
	if dead:
		return
	_strike()
	await get_tree().create_timer(maxf(len * 0.55, 0.05)).timeout
	_attacking = false

func _strike() -> void:
	if _player == null or _struck:
		return
	var to := _player.global_position - global_position
	to.y = 0.0
	if to.length() > attack_range + 0.6:
		print("[TROLL] swing out of range d=", snappedf(to.length(), 0.01))
		return
	_struck = true
	if _player.has_method("take_damage"):
		print("[TROLL] t=%d hit player dmg=%d" % [Time.get_ticks_msec(), attack_damage])
		_player.take_damage(attack_damage)

func hit(_by_who, _by_what) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if dead or now < _hurt_lock_until:
		print("[TROLL] t=%d hit BLOCKED lock_left=%.3f" % [Time.get_ticks_msec(), _hurt_lock_until - now])
		return
	_hurt_lock_until = now + CombatConfig.HURT_LOCK
	var dmg := 20
	if _by_what != null and _by_what.get("power") != null:
		dmg = int(_by_what.power)
	health = maxi(0, health - dmg)
	print("[TROLL] t=%d damage %d hp=%d" % [Time.get_ticks_msec(), dmg, health])
	if health <= 0:
		_die()
	else:
		_play("take_damage", 0.05)

func _die() -> void:
	dead = true
	velocity = Vector3.ZERO
	_play("death", 0.1)
	set_process(false)
	set_physics_process(false)
	print("[TROLL] t=%d died" % Time.get_ticks_msec())
