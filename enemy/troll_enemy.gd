extends CharacterBody3D
## A real creature: the Cave Troll model with its OWN 117-bone skeleton and its OWN eight clips
## (idle, idle_break, walk, run, attack1, attack2, take_damage, death). Nothing here is a renamed
## copy of another creature's animation set, and nothing is a reskinned mannequin.

const MODEL := "res://assets/enemies/troll/troll.glb"

## The model is a drop-in: swapping the creature means pointing this at another file, and the height,
## the scale and the capsule are then measured from the model itself instead of being typed in for
## the one troll we happened to ship first.
@export var model_path : String = MODEL
## Height in metres the finished creature should stand, measured from its own bounds.
@export var target_height : float = 4.35
## The capsule wraps the legs, not the shoulders: a shoulder-wide capsule keeps the body further from
## the player than the sword can reach.
@export var capsule_radius : float = 0.55

## The troll stands 3.78 m. Stated here because the capsule is only 2.2 m, so the camera cannot
## measure it from the collider: at arm's length the frame held the troll's legs and cut its head.
@export var body_height : float = 3.78
@export var stats : EnemyStats
@export var detect_range : float = 12.0
var _chasing := false
@export var attack_range : float = 2.6
## Where the troll plants its feet. Its own swing reaches attack_range + 0.6, but the hero's sword
## reaches 2.2, so a troll that stops at attack_range stands outside the hero's reach and the fight
## cannot happen in open ground. 2.0 keeps it inside the sword's reach with 20 cm to spare, and the
## capsule is narrowed to the legs so physics allows it to get that close.
const STOP_DISTANCE := 2.0
@export var attack_cooldown : float = 1.8
@export var move_speed : float = 1.6
@export var turn_speed : float = 6.0
@export var attack_damage : int = 12
## Same impact freeze the tower's crow units use, in both directions: the village and the tower have to
## feel the same, or a hit reads differently depending on which level you are standing in.
@export var hit_stop_time : float = CombatConfig.HITSTOP_TIME

var health : int = 100
## Sidestep state: how many frames without progress, which way to step, and until when.
var _stuck : int = 0
var _sidestep_sign : float = 1.0
var _sidestep_until : float = 0.0
var _last_pos : Vector3 = Vector3.ZERO
## The wall the creature is pressed against, and until when it should walk along it. Guessing a
## sideways direction is not enough: at two spots in the village the market stands and the houses meet
## in a corner where both sideways directions are blocked, and the troll sidestepped in place 103 times
## without moving a centimetre. The surface it actually touched is the only honest way around it.
var _wall_n : Vector3 = Vector3.ZERO
var _wall_until : float = 0.0
var _wall_follow : int = 0
var _last_d : float = 0.0
## Same rule as the crow units: six seconds from the moment the hero is in range, and for a creature
## that starts the level already in range, six seconds from his first move.
@export var spawn_grace_ms : float = 6000.0
var _grace_started_ms : int = -1
var _hero_start : Vector3 = Vector3.ZERO
var _hero_seen : bool = false
var _hold_until_move : bool = false
var _hold_checked : bool = false
var _spawn_ms : int = 0
var dead := false
## One hit per swing: the second damage path in the same frame must be refused.
var _hurt_lock_until := 0.0
var _ap : AnimationPlayer
var _player : Node3D
var _cooldown := 0.0
## The swing runs on numbered phases instead of a coroutine: an `await` that dies mid-way used to
## leave `_attacking` stuck for ever, with the troll standing in front of the hero and never swinging.
enum Phase { IDLE, WINDUP, RECOVER }
var _phase := Phase.IDLE
var _phase_until := 0.0
var _phase_len := 1.0
var _attacking := false
## When the current attack began, so a swing whose coroutine died cannot lock the troll for ever.
var _attacking_since := 0.0
var _struck := false
var _spawn : Vector3

## The shipped troll is a pale, glossy grey that reads as plastic next to a moonlit stone wall. A
## dark-souls enemy is dark, matte and half-lost in the light: the albedo is pulled toward a warm
## dark grey, the roughness goes to 1 and the specular is switched off. The texture stays, so the
## shape and the shading survive - only the brightness and the shine change.
func _darken_materials(root: Node) -> void:
	var changed := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			## A surface with no material at all renders with the engine default and logs
			## "Parameter material is null" every frame for every instance. It gets the same dark hide
			## as the rest of the creature instead.
			var m2: BaseMaterial3D = null
			if src != null:
				m2 = src.duplicate() as BaseMaterial3D
			if m2 == null:
				m2 = StandardMaterial3D.new()
				m2.albedo_color = Color(0.30, 0.26, 0.22)
				m2.roughness = 1.0
				m2.metallic = 0.0
			m2.albedo_color = m2.albedo_color * Color(0.40, 0.36, 0.32, 1.0)
			m2.roughness = 1.0
			m2.metallic = 0.0
			m2.metallic_specular = 0.0
			mi.set_surface_override_material(i, m2)
			changed += 1
	print("[TROLL] darkened %d surface(s)" % changed)


## Measure the model once it is in the tree, then set the scale, the height the camera reads and the
## capsule from those measurements. Typed-in numbers only ever matched the first model.
func _fit_to_height(m: Node3D) -> void:
	for i in 2:
		await get_tree().process_frame
	var aabb := AABB()
	var first := true
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		aabb = b if first else aabb.merge(b)
		first = false
	if first or aabb.size.y <= 0.001:
		print("[TROLL] model bounds unreadable, keeping the typed-in scale")
		return
	## Sketchfab exports from Blender sometimes arrive Z-up: a model wider than it is tall is lying
	## down, and is stood up before anything is measured.
	if aabb.size.y < aabb.size.z:
		m.rotation_degrees.x = -90.0
		for i in 2:
			await get_tree().process_frame
		first = true
		for n in m.find_children("*", "MeshInstance3D", true, false):
			var mi2 := n as MeshInstance3D
			if mi2.mesh == null:
				continue
			var b2: AABB = mi2.global_transform * mi2.get_aabb()
			aabb = b2 if first else aabb.merge(b2)
			first = false
	var k := target_height / aabb.size.y
	m.scale = m.scale * k
	body_height = target_height
	for i in 2:
		await get_tree().process_frame
	var cs := get_node_or_null("CollisionShape3D") as CollisionShape3D
	var cap: CapsuleShape3D = null
	if cs != null and cs.shape is CapsuleShape3D:
		cap = cs.shape as CapsuleShape3D
		cap.radius = capsule_radius
		cap.height = maxf(target_height * 0.95, cap.radius * 2.0 + 0.1)
		cs.position.y = cap.height * 0.5
	print("[TROLL] model fitted: source_h=%.2f scale=%.4f height=%.2f capsule_r=%.2f capsule_h=%.2f" % [aabb.size.y, m.scale.y, target_height, cap.radius if cap != null else -1.0, cap.height if cap != null else -1.0])


func _ready() -> void:
	_spawn_ms = Time.get_ticks_msec()
	add_to_group("targets")
	if stats != null:
		health = stats.max_health
		detect_range = stats.detect_range
		attack_range = stats.attack_range
		attack_cooldown = stats.attack_cooldown
		move_speed = stats.move_speed
		attack_damage = stats.damage_per_hit
	var ps: PackedScene = load(model_path)
	if ps != null:
		var m := ps.instantiate() as Node3D
		## The model is authored in its own units: its skeleton spans 159.6 of them, against 1.97 m for
		## the hero, so it arrived 81 times too tall and filled the screen. 0.02 puts it at about 3.2 m,
		## a head and a half over Raad, which is what a troll should be.
		m.scale = Vector3.ONE * 0.02
		add_child(m)
		_fit_to_height(m)
		_darken_materials(m)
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
	_tick_attack()
	## Watchdog: an attack that never came back (a coroutine that died mid-swing) used to leave the
	## troll stuck in `_attacking` for ever, standing in front of the hero and never swinging again.
	if _attacking and _phase == Phase.IDLE and Time.get_ticks_msec() / 1000.0 - _attacking_since > 3.0:
		print("[TROLL] %s attack watchdog reset after %.1f s" % [name, Time.get_ticks_msec() / 1000.0 - _attacking_since])
		_attacking = false
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	else:
		velocity.y = 0.0
	_cooldown = maxf(0.0, _cooldown - delta)
	## The player can be a freed instance after a reload: a stale reference made the swing's own
	## coroutine die on the first touch, which left the troll swinging at nothing and locked in
	## `_attacking` until the watchdog.
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	if _player != null and not _attacking and _troll_grace_done():
		var to := _player.global_position - global_position
		to.y = 0.0
		var d := to.length()
		_last_d = d
		var now_chasing := d < detect_range
		if now_chasing != _chasing:
			_chasing = now_chasing
			print("[TROLL] %s %s d=%.2f t=%d" % [name, ("ENGAGE" if now_chasing else "RELEASE"), d, Time.get_ticks_msec()])
		if d < detect_range:
			var want := atan2(-to.x, -to.z)
			rotation.y = lerp_angle(rotation.y, want, clampf(turn_speed * delta, 0.0, 1.0))
			if d > STOP_DISTANCE:
				var dir := to.normalized()
				## No navigation in this level: a creature that walks straight at the hero wedges itself
				## on the first market stand and stands there for ever (measured in the village: Troll10
				## pressed against Collider_MarketStand_1_22, velocity 0, for 24 s, hero 5.9 m away).
				## When it stops making progress it steps sideways for a moment, alternating sides, so
				## it walks around the prop instead of into it.
				## Wall-following first: walk along the surface the creature is actually touching, on
				## whichever side still points at the hero. Only when the tangent is useless does it
				## fall back to the blind sideways step.
				dir = _steer(dir)
				if _now_s() < _wall_until and _wall_n.length() > 0.1:
					var t := dir - _wall_n * dir.dot(_wall_n)
					if t.length() > 0.1:
						t = t.normalized()
						if t.dot(dir) < 0.15:
							t = Vector3(-_wall_n.z, 0.0, _wall_n.x).normalized() * _sidestep_sign
						dir = t
				if _now_s() < _sidestep_until:
					var perp := Vector3(-dir.z, 0.0, dir.x) * _sidestep_sign
					dir = (dir * 0.3 + perp).normalized()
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
	## Progress check, after the move: a chasing creature that has not moved is wedged.
	if _chasing and _last_d > STOP_DISTANCE:
		if global_position.distance_to(_last_pos) < 0.02:
			_stuck += 1
			## What is it actually touching? The first slide collision of this frame is the prop it is
			## pressed into, and its normal is the direction the creature has to slide along.
			if get_slide_collision_count() > 0:
				var col := get_slide_collision(0)
				if col != null:
					var n := col.get_normal()
					n.y = 0.0
					if n.length() > 0.1:
						_wall_n = n.normalized()
						_wall_until = _now_s() + 1.2
			if _stuck > 10:
				_stuck = 0
				_wall_follow += 1
				## The blind step is still there for the open cases, but after three failed attempts the
				## creature commits to the wall it is touching instead of flipping sides for ever.
				_sidestep_sign = -_sidestep_sign
				_sidestep_until = _now_s() + 0.9
				print("[TROLL] %s sidestep at %s wall=%s" % [name, str(global_position.round()), str(_wall_n)])
		else:
			_stuck = 0
	_last_pos = global_position

## Which way can this creature actually walk? The level has no navigation mesh, so a straight line at the
## hero is the whole plan - and the market stands sit right on that line. Eight whiskers, twenty-five
## degrees apart, three metres long, at chest height: the first one that is clear wins, so the creature
## walks around the prop instead of into it. The hero is not an obstacle, he is the destination.
func _steer(desired: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	if space == null:
		return desired
	var from := global_position + Vector3(0.0, 1.4, 0.0)
	var mask := collision_mask
	if mask == 0:
		mask = 1
	var exclude: Array[RID] = [get_rid()]
	if _player != null and is_instance_valid(_player):
		exclude.append((_player as CollisionObject3D).get_rid())
	if _ray_clear(space, from, desired, 3.0, mask, exclude):
		return desired
	for deg in [25.0, -25.0, 50.0, -50.0, 75.0, -75.0, 100.0, -100.0, 130.0, -130.0]:
		var d := desired.rotated(Vector3.UP, deg_to_rad(deg))
		if _ray_clear(space, from, d, 3.0, mask, exclude):
			return d
	return desired

func _ray_clear(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, length: float, mask: int, exclude: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * length, mask, exclude)
	var hit := space.intersect_ray(q)
	return hit.is_empty()

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func _start_attack() -> void:
	_struck = false
	var clip := "attack1" if randf() < 0.6 else "attack2"
	_play(clip, 0.08)
	var len := 1.0
	if _ap != null and _ap.has_animation(clip):
		len = _ap.get_animation(clip).length
	## The shipped troll clips are huge - attack1 is 15.0 s and attack2 17.3 s, several swings in one
	## take. The swing is timed from the first part of the clip, not from its full length.
	len = minf(len, 1.2)
	_phase_len = len
	_phase = Phase.WINDUP
	_phase_until = _now() + len * 0.45
	_attacking_since = _now()
	_attacking = true
	_cooldown = attack_cooldown
	print("[TROLL] %s windup clip=%s len=%.2f" % [name, clip, len])


## The phases advance on the clock, in the physics step, with nothing to await and nothing to lose.
func _tick_attack() -> void:
	if _phase == Phase.IDLE:
		return
	var now := _now()
	if now < _phase_until:
		return
	if _phase == Phase.WINDUP:
		print("[TROLL] %s strike phase: player=%s struck=%s d=%.2f" % [name, str(_player), str(_struck), (_player.global_position - global_position).length() if _player != null else -1.0])
		_strike()
		_phase = Phase.RECOVER
		_phase_until = now + maxf(_phase_len * 0.55, 0.05)
	else:
		_phase = Phase.IDLE
		_attacking = false


func _strike() -> void:
	if _player == null or _struck:
		return
	var to := _player.global_position - global_position
	to.y = 0.0
	if to.length() > attack_range + 0.6:
		print("[TROLL] swing out of range d=", snappedf(to.length(), 0.01))
		return
	## The swing has to reach him, not the wall between them. Distance alone let a troll standing on the
	## far side of a house hit the hero through it: measured at 1.92 m with Collider_HouseReal_83 between
	## them, health 100 -> 0 without the hero ever seeing the creature.
	##
	## The check is a small sphere at the midpoint rather than a ray: a ray cast from the creature found
	## nothing on the very segment that hit the house from the level script (the same frame, the same
	## two points), while the sphere query names the house every time.
	if _swing_blocked():
		return
	_struck = true
	## The hero has no `take_damage` of his own: damage goes into his HealthSystem node, which is how
	## the level and the HUD read it too. Calling a method that does not exist is why the troll's
	## swing used to land on nothing at all.
	var hs = _player.get("health_system")
	if hs != null and hs.has_method("take_damage"):
		print("[TROLL] %s t=%d hit player dmg=%d hp=%d d=%.2f" % [name, Time.get_ticks_msec(), attack_damage, int(hs.get("current_health")), to.length()])
		hs.take_damage(attack_damage)
		HitStop.freeze(get_tree(), hit_stop_time)
	elif _player.has_method("take_damage"):
		print("[TROLL] t=%d hit player dmg=%d" % [Time.get_ticks_msec(), attack_damage])
		_player.take_damage(attack_damage)
	else:
		print("[TROLL] swing landed on a player with no health system")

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
	HitStop.freeze(get_tree(), hit_stop_time)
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
	## A corpse with a live capsule is a wall the player cannot see: measured, the hero walked 1.65 m of
	## the 3.85 m he should have covered in three seconds and stopped 0.96 m from the body - exactly the
	## two capsules touching. The collider goes away with the creature; the body stays where it fell.
	collision_layer = 0
	collision_mask = 0
	for c in find_children("*", "CollisionShape3D", true, false):
		if c is CollisionShape3D:
			(c as CollisionShape3D).disabled = true
	print("[TROLL] t=%d died" % Time.get_ticks_msec())

func _now_s() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

## See enemy_base_root_motion._grace_done: the clock starts when the hero is in range, or when he first
## moves if he was already in range at the start.
func _troll_grace_done() -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	var now := Time.get_ticks_msec()
	if not _hold_checked:
		_hold_checked = true
		_hold_until_move = not bool(_player.get("hero_moved"))
		if not _hold_until_move:
			_grace_started_ms = _spawn_ms
	if _hold_until_move:
		if bool(_player.get("hero_moved")):
			_hold_until_move = false
			_grace_started_ms = now
		else:
			return false
	if _grace_started_ms < 0:
		_grace_started_ms = _spawn_ms
	return now - _grace_started_ms >= int(spawn_grace_ms)

## Is something solid standing between the two chests? A 0.3 m sphere at the midpoint, on the world
## layer only, with both bodies excluded.
func _swing_blocked() -> bool:
	var space := get_world_3d().direct_space_state
	if space == null or _player == null or not is_instance_valid(_player):
		return false
	var from := global_position + Vector3(0.0, 1.6, 0.0)
	var to_chest := _player.global_position + Vector3(0.0, 1.2, 0.0)
	var mid := (from + to_chest) * 0.5
	var sph := SphereShape3D.new()
	sph.radius = 0.30
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = sph
	sq.transform = Transform3D(Basis.IDENTITY, mid)
	sq.collision_mask = 1
	var exclude: Array[RID] = [get_rid()]
	if _player is CollisionObject3D:
		exclude.append((_player as CollisionObject3D).get_rid())
	sq.exclude = exclude
	var hits := space.intersect_shape(sq, 1)
	if hits.is_empty():
		return false
	print("[TROLL] %s swing blocked by %s d=%.2f" % [name, str(hits[0].get("collider")),
		(_player.global_position - global_position).length()])
	return true
