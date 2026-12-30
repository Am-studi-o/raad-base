extends CharacterBody3D

## The crow enemy's brain. One state machine, five states:
##
##   IDLE   -> standing on its spawn, no movement. Notices the hero inside `detect_range`.
##   CHASE  -> walks at the hero at `speed`, turning to face him.
##   ATTACK -> stops, faces the hero, plays the swing. The blade only hurts between
##             `hit_window_start` and `hit_window_end` of the clip, once per swing.
##   HURT   -> the swing that just landed knocks it back and interrupts it; it cannot act again
##             until the reaction ends.
##   DEAD   -> leaves the `targets` group, loses its collision, plays the death clip (or falls on
##             its side if there is no clip), and is freed after `death_despawn`.
##
## All numbers come from combat/combat_config.gd and can also be overridden per instance in the
## inspector. The scene's own animation tree is left in charge of the animation; this script only
## tells it which state it is in (enemy/enemy_root_anim_tree.gd).

@export var group_name : String = "targets"
## How tall the creature actually stands, in metres. The camera uses it to frame a big enemy, and it
## has to be stated because the capsule is not the creature: the troll's capsule is 2.2 m while the
## body is 3.78 m, so measuring the collider would tell the camera the troll is hero-sized.
@export var body_height : float = 1.8
## The group the hero is in (the player scene puts itself there).
@export var player_group : String = "player"

@export var target_sensor : Area3D
@export var health_system : HealthSystem
## Per-creature stats resource. Health is read from here, never hard-coded: the small troll is the
## 100 hp one, the stronger enemy on the path is the 200 hp one. Bosses are tuned later.
@export var stats : EnemyStats
## Kept so the level can keep pointing an enemy at a node; the fight itself is driven by distance.
@export var default_target : Node3D
## Kept for compatibility with the template's scene; the death path below does not use the
## physical-bone ragdoll any more, because a body that is still simulating bones cannot be
## guaranteed to be off-screen before the despawn timer fires.
@export var ragdoll_death : bool = false

@export_group("Senses and movement")
@export var detect_range : float = CombatConfig.DETECT_RANGE
@export var speed : float = CombatConfig.CHASE_SPEED
@export var combat_range : float = CombatConfig.ATTACK_RANGE
@export var attack_cooldown : float = CombatConfig.ATTACK_COOLDOWN

@export_group("Attack")
@export var hit_window_start : float = CombatConfig.HIT_WINDOW_START
@export var hit_window_end : float = CombatConfig.HIT_WINDOW_END

@export_group("Reactions")
@export var hurt_time : float = CombatConfig.HURT_TIME
@export var hurt_lock_time : float = CombatConfig.HURT_LOCK
@export var knockback : float = CombatConfig.KNOCKBACK
@export var knockback_time : float = CombatConfig.KNOCKBACK_TIME
@export var flash_time : float = CombatConfig.FLASH_TIME
@export var hit_stop_time : float = CombatConfig.HITSTOP_TIME
@export var death_despawn : float = CombatConfig.DEATH_DESPAWN

enum state {
	IDLE,
	CHASE,
	ATTACK,
	HURT,
	DEAD
}

signal state_changed(new_state)
signal attack_started
signal hurt_started
signal damage_taken(by_what)
signal parried_started
signal death_started
## Kept so anything still listening to the template's signal keeps compiling.
signal retreat_started

var current_state : int = state.IDLE
var target : Node3D
var anim_length : float = 0.5

var _player : Node3D
var _light_rig = null
var _bar_muted := false
## Milliseconds since this enemy spawned; see _tick_idle().
var _spawn_ms := 0
## The grace is the same six seconds for every creature, but it only starts once the hero is in range -
## and, for a creature that starts the level already in range, once the hero has actually moved. A
## player who has not touched the controls cannot be killed by something that spawned next to him.
var _grace_started_ms := -1
var _hero_start := Vector3.ZERO
var _hero_seen := false
var _hold_until_move := false
var _hold_checked := false
## Exposed so a test harness can start the fight immediately; the game keeps the six seconds.
@export var spawn_grace_ms : float = 6000.0
var _spawn_position : Vector3
## Timestamps, not counters: the cooldown and the post-hit lock must hold even on a frame where
## the brain is not ticking physics (a paused enemy, a test holding it still).
var _next_attack_at := 0.0
var _attack_started_at := 0.0
var _hurt_lock_until := 0.0
var _hurt_left := 0.0
var _attack_elapsed := 0.0
var _attack_len : float = CombatConfig.ATTACK_LENGTH_FALLBACK
var _hit_landed := false
var _knock_tween : Tween

@onready var animation_tree : AnimationTree = get_node_or_null("AnimationTree")
@onready var anim_player : AnimationPlayer = get_node_or_null("mannyquin/AnimationPlayer")
@onready var _skin : Node = get_node_or_null("mannyquin")
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")


func _ready() -> void:
	_spawn_ms = Time.get_ticks_msec()
	if animation_tree:
		animation_tree.animation_measured.connect(_on_animation_measured)

	add_to_group(group_name)
	collision_layer = 5

	if target_sensor:
		if target_sensor.has_signal("target_spotted"):
			target_sensor.target_spotted.connect(_on_target_spotted)

	if health_system:
		## Health comes from the creature's own stats resource when one is set, so a 100 hp small
		## troll and a 200 hp path enemy differ without code changes.
		if stats != null:
			health_system.total_health = stats.max_health
			health_system.current_health = stats.max_health
			detect_range = stats.detect_range
			speed = stats.move_speed
			combat_range = stats.attack_range
			attack_cooldown = stats.attack_cooldown
			print("[ENEMY] ", name, " stats=", stats.display_name, " hp=", stats.max_health)
		health_system.died.connect(death)

	_spawn_position = global_position
	_player = _find_player()
	target = _player if _player else default_target
	current_state = state.IDLE


# ---------------------------------------------------------------- main loop

func _physics_process(delta: float) -> void:
	if current_state == state.DEAD:
		_apply_gravity(delta)
		if not _knockback_running():
			move_and_slide()
		return

	_player = _refresh_player()
	var distance := INF
	var to_player := Vector3.ZERO
	if _player:
		to_player = _flat(_player.global_position - global_position)
		distance = to_player.length()

	match current_state:
		state.IDLE:
			_tick_idle(distance)
		state.CHASE:
			_tick_chase(delta, distance, to_player)
		state.ATTACK:
			_tick_attack(delta, distance, to_player)
		state.HURT:
			_tick_hurt(delta)

	_apply_gravity(delta)
	if not _knockback_running():
		move_and_slide()

	_update_bar(distance)


func _tick_idle(distance: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	## A spawn grace: an enemy that spawns four metres from the hero and notices him on the first
	## frame kills a player who is still reading the screen. Six seconds of standing still, then the
	## fight starts. No combat number is touched.
	if not _grace_done(distance):
		return
	if distance <= detect_range:
		_set_state(state.CHASE)


func _tick_chase(delta: float, distance: float, to_player: Vector3) -> void:
	if distance > detect_range * 1.5:
		# the hero is long gone: go back to standing on the spawn
		_set_state(state.IDLE)
		return
	_face(to_player, delta)
	## Inside the sword's reach, not merely inside its own attack range - see the stop below. The
	## attack has to wait for the same distance the walk stops at, or the enemy attacks from 2.6 m,
	## never walks the last 0.4 m, and the player standing in front of it can never land a hit.
	var reach := minf(combat_range, CombatConfig.ATTACK_REACH - 0.2)
	if distance <= reach and _now() >= _next_attack_at:
		_start_attack()
		return
	## Keep walking until it is inside the hero's reach, not just inside its own attack range. Every
	## crow unit attacks from 2.6 m and the hero's sword reaches 2.2 m, so an enemy that settled at its
	## own combat_range stood in front of a player who could never hit back. Measured in the crow
	## tower: the hero's swings landed at 1.90 m and 2.00 m while the crow was still closing, and then
	## stopped landing for good once it stopped.
	if distance <= reach:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var direction := to_player.normalized() if distance > 0.001 else -global_transform.basis.z
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed


func _tick_attack(delta: float, distance: float, to_player: Vector3) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_face(to_player, delta)
	_attack_elapsed += delta

	var window_open := _attack_elapsed >= _attack_len * hit_window_start \
		and _attack_elapsed <= _attack_len * hit_window_end
	if window_open and not _hit_landed and distance <= combat_range + CombatConfig.ATTACK_REACH_SLACK:
		_land_hit()

	if _attack_elapsed >= maxf(_attack_len, 0.05):
		_set_state(state.CHASE if distance <= detect_range * 1.5 else state.IDLE)


func _tick_hurt(delta: float) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_hurt_left -= delta
	if _hurt_left <= 0.0:
		_set_state(state.CHASE if _player else state.IDLE)


# ---------------------------------------------------------------- attack

func _start_attack() -> void:
	_attack_elapsed = 0.0
	_attack_started_at = _now()
	_next_attack_at = _attack_started_at + attack_cooldown
	_hit_landed = false
	_attack_len = _measure_attack_clip()
	_set_state(state.ATTACK)
	attack_started.emit()


## The moment the blade is live: this is the only place an enemy attack does damage.
func _land_hit() -> void:
	_hit_landed = true
	if _player == null or not is_instance_valid(_player):
		return
	var info := EquipmentResource.new()
	info.object_type = "SLASH"
	info.power = CombatConfig.ENEMY_DAMAGE
	if _player.has_method("hit"):
		_player.hit(self, info)
	HitStop.freeze(get_tree(), hit_stop_time)


## Length of the clip the ATTACK tree is about to play, so the damage window sits inside the
## animation instead of being a guessed number.
func _measure_attack_clip() -> float:
	if anim_player and anim_player.has_animation("MeleeLib/root-Slash1"):
		var clip := anim_player.get_animation("MeleeLib/root-Slash1")
		if clip and clip.length > 0.05:
			return clip.length
	if anim_length > 0.1:
		return anim_length
	return CombatConfig.ATTACK_LENGTH_FALLBACK


# ---------------------------------------------------------------- damage

## Called by the hero's equipment system when the sword's hitbox touches this body.
func hit(_by_who, _by_what) -> void:
	var _lock_left: float = _hurt_lock_until - _now()
	if current_state == state.DEAD or _now() < _hurt_lock_until:
		print("[HIT] hit() on %s BLOCKED lock_left=%.3fs dead=%s" % [name, _lock_left, str(current_state == state.DEAD)])
		return
	print("[HIT] hit() on %s ACCEPTED lock_left=%.3fs" % [name, _lock_left])

	damage_taken.emit(_by_what)
	_flash()
	_knock_back(_by_who)
	HitStop.freeze(get_tree(), hit_stop_time)

	# the damage may have just killed it: death() already ran and set DEAD
	if current_state == state.DEAD:
		return
	if health_system and health_system.is_dead():
		return

	_hurt_lock_until = _now() + hurt_lock_time
	_hurt_left = hurt_time
	_set_state(state.HURT)
	hurt_started.emit()


func parried() -> void:
	if current_state == state.DEAD or _now() < _hurt_lock_until:
		return
	_hurt_lock_until = _now() + hurt_lock_time
	_hurt_left = hurt_time
	_set_state(state.HURT)
	parried_started.emit()


func death() -> void:
	if current_state == state.DEAD:
		return
	_set_state(state.DEAD)
	remove_from_group(group_name)
	collision_layer = 0
	collision_mask = 0
	for node in find_children("*", "CollisionShape3D", true, false):
		(node as CollisionShape3D).set_deferred("disabled", true)
	if health_system:
		health_system.set_bar_visible(false)
	if _knock_tween and _knock_tween.is_valid():
		_knock_tween.kill()

	death_started.emit()
	await get_tree().create_timer(CombatConfig.DEATH_CLIP_GRACE).timeout
	if not _death_clip_playing():
		_fall_on_side()
	await get_tree().create_timer(maxf(death_despawn - CombatConfig.DEATH_CLIP_GRACE, 0.1)).timeout
	queue_free()


func _death_clip_playing() -> bool:
	if animation_tree == null:
		return false
	var playback := animation_tree.get("parameters/Movement/playback") as AnimationNodeStateMachinePlayback
	return playback != null and playback.get_current_node() == "Dead"


## No death clip: put the body on its side so a dead enemy never stands there looking alive.
func _fall_on_side() -> void:
	var model := get_node_or_null("mannyquin") as Node3D
	if model == null:
		return
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(model, "rotation", Vector3(0.0, model.rotation.y, PI * 0.5), 0.35)
	tween.tween_property(model, "position", model.position + Vector3(0.0, -0.25, 0.0), 0.35)


func _flash() -> void:
	if _skin and _skin.has_method("flash"):
		_skin.flash(flash_time)


func _knock_back(_from) -> void:
	if knockback <= 0.0:
		return
	var direction := -global_transform.basis.z
	if _from is Node3D and is_instance_valid(_from):
		var away := _flat(global_position - (_from as Node3D).global_position)
		if away.length() > 0.001:
			direction = away.normalized()
	if _knock_tween and _knock_tween.is_valid():
		_knock_tween.kill()
	_knock_tween = create_tween()
	_knock_tween.tween_property(self, "global_position", global_position + direction * knockback, knockback_time)


func _knockback_running() -> bool:
	return _knock_tween != null and _knock_tween.is_valid() and _knock_tween.is_running()


# ---------------------------------------------------------------- helpers

func _set_state(new_state: int) -> void:
	if current_state == new_state:
		return
	current_state = new_state
	state_changed.emit(new_state)


## Called on every enemy when the hero dies: no bar belongs on the death screen.
func mute_bar() -> void:
	_bar_muted = true
	if health_system != null:
		health_system.set_bar_visible(false)
	if _light_rig != null:
		_light_rig.set_enabled(false)


func _update_bar(distance: float) -> void:
	if health_system == null:
		return
	if _bar_muted:
		health_system.set_bar_visible(false)
		return
	## One bar and one key light for the whole fight: both go to the enemy closest to the hero.
	var claimed := health_system.claim_bar(distance)
	var alive := current_state != state.DEAD
	if health_system.get("_bar_diag"):
		print("[BARTICK] dist=%.2f claimed=%s alive=%s muted=%s host=%s hp=%.0f" % [
			distance, str(claimed), str(alive), str(_bar_muted),
			str(health_system.get("hit_reporting_node")), health_system.current_health])
	health_system.set_bar_visible(alive and distance <= detect_range and claimed)
	if _light_rig == null:
		_light_rig = get_node_or_null("EnemyLight")
	if _light_rig != null:
		_light_rig.set_enabled(alive and claimed)


func _face(direction: Vector3, delta: float) -> void:
	if direction.length() < 0.001:
		return
	var target_yaw := atan2(direction.x, direction.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))


func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0


func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta


func _find_player() -> Node3D:
	var found := get_tree().get_first_node_in_group(player_group)
	return found as Node3D


## Re-resolve the hero, and drop him entirely once he is dead: a corpse must not keep the enemy
## swinging at it.
func _refresh_player() -> Node3D:
	if _player and is_instance_valid(_player):
		var dead = _player.get("is_dead")
		if dead is bool and dead == true:
			if current_state == state.CHASE or current_state == state.ATTACK:
				_set_state(state.IDLE)
			return null
		return _player
	return _find_player()


func _on_target_spotted(_spotted_target) -> void:
	# The scene's own sensor is kept for compatibility, but detection is distance-based now, so a
	# spotted target only refreshes the cached hero.
	if _spotted_target and _spotted_target.is_in_group(player_group):
		_player = _spotted_target


func _on_animation_measured(new_length) -> void:
	anim_length = new_length - 0.05

## True when the six-second grace is over. The clock starts when the hero is first inside notice range;
## if he was already inside it when the creature spawned, it starts when he first moves.
func _grace_done(_distance: float) -> bool:
	var now := Time.get_ticks_msec()
	if not _hold_checked and _player != null and is_instance_valid(_player):
		_hold_checked = true
		_hold_until_move = not bool(_player.get("hero_moved"))
		if not _hold_until_move:
			_grace_started_ms = _spawn_ms
	if _hold_until_move:
		if _player != null and is_instance_valid(_player) and bool(_player.get("hero_moved")):
			_hold_until_move = false
			_grace_started_ms = now
		else:
			return false
	if _grace_started_ms < 0:
		_grace_started_ms = _spawn_ms
	return now - _grace_started_ms >= int(spawn_grace_ms)
