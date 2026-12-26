extends Node3D

## Combat acceptance test. Runs the real player scene and the real enemy scene in a bare arena, so
## every number below is produced by the same code the game runs, not by a mock.
##
##   godot --headless --path . --resolution 390x844 res://combat/combat_test.tscn
##
## Exit code 0 = every check passed. The last check restarts the scene through the death screen's
## own button, so the run has a second half: the reloaded scene prints the final result.

const PLAYER_SCENE := preload("res://player/player_charbody3d.tscn")
const ENEMY_SCENE := preload("res://enemy/enemy_base_root_motion.tscn")

const RESTART_KEY := "combat_test_restart"
const FAIL_KEY := "combat_test_failures"

var player : Node3D
var enemy : Node3D
var failures := 0
var checks := 0


func _ready() -> void:
	if Engine.has_meta(RESTART_KEY):
		Engine.remove_meta(RESTART_KEY)
		var carried := int(Engine.get_meta(FAIL_KEY, 0))
		print("[COMBAT-TEST] restart button reloaded the scene: PASS")
		print("[COMBAT-TEST] RESULT %s (failures before restart=%d)" % ["PASS" if carried == 0 else "FAIL", carried])
		get_tree().quit(0 if carried == 0 else 1)
		return

	_build_arena()
	await _wait(1.2)

	await _test_detection()
	await _test_enemy_attack()
	await _test_sword_damage()
	await _test_hit_feedback()
	await _test_enemy_bar()
	await _test_enemy_death()
	await _test_player_death_and_restart()
	_finish()


# ---------------------------------------------------------------- arena

func _build_arena() -> void:
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	ground.collision_mask = 1
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80.0, 1.0, 80.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = Vector3(0.0, -0.5, 0.0)
	add_child(ground)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_energy = 1.2
	sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(30.0), 0.0)
	add_child(sun)

	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)

	enemy = ENEMY_SCENE.instantiate()
	enemy.name = "Enemy"
	add_child(enemy)
	enemy.global_position = Vector3(0.0, 0.2, 10.0)
	## The game gives a freshly spawned enemy six seconds before it may notice anyone, so a player is
	## not killed while still reading the screen. The harness tests detection itself, so it starts with
	## that grace already served instead of waiting six seconds for it.
	if "spawn_grace_ms" in enemy:
		enemy.spawn_grace_ms = 0.0

	# the camera the game would use: the player scene's own follow cam
	var cam := player.get_node_or_null("FollowCam/Camera3D") as Camera3D
	if cam:
		cam.current = true


# ---------------------------------------------------------------- tests

func _test_detection() -> void:
	_section("detection + chase")
	_place(player, Vector3(0.0, 0.2, 0.0))
	_place(enemy, Vector3(0.0, 0.2, 20.0))
	var went_idle := await _await_until(func() -> bool: return enemy.current_state == enemy.state.IDLE, 3.0)
	_check(went_idle, "enemy drops back to IDLE when the hero is out of sight")
	_place(enemy, Vector3(0.0, 0.2, 14.0))
	await _wait(0.6)
	_check(enemy.current_state == enemy.state.IDLE, "enemy stays IDLE at 14 m (sight is %.0f m)" % CombatConfig.DETECT_RANGE)
	_place(enemy, Vector3(0.0, 0.2, 11.0))
	var chasing := await _await_until(func() -> bool: return enemy.current_state == enemy.state.CHASE, 1.0)
	_check(chasing, "state is CHASE once the hero is inside %.0f m" % CombatConfig.DETECT_RANGE)
	var before := _distance()
	await _wait(1.3)
	var after := _distance()
	var closed := before - after
	print("[COMBAT-TEST]   closed %.2f m in 1.3 s (%.2f m/s)" % [closed, closed / 1.3])
	print("[COMBAT-TEST]   player=%s enemy=%s player_vel=%s enemy_state=%d" % [str(player.global_position.snapped(Vector3.ONE * 0.01)), str(enemy.global_position.snapped(Vector3.ONE * 0.01)), str(player.velocity.snapped(Vector3.ONE * 0.01)), enemy.current_state])
	_check(closed > 1.8, "walks toward the hero at roughly the chase speed")


func _test_enemy_attack() -> void:
	_section("enemy attack damages the hero")
	var health := _player_health()
	var start_health := health.current_health
	var attack_times : Array = []
	enemy.attack_started.connect(func() -> void: attack_times.append(Time.get_ticks_msec() / 1000.0))
	_place(player, Vector3(0.0, 0.2, 0.0))
	_place(enemy, Vector3(0.0, 0.2, 1.8))
	var first_hit_at := -1.0
	var second_hit_at := -1.0
	var t := 0.0
	while t < 7.0:
		await _wait(0.05)
		t += 0.05
		if first_hit_at < 0.0 and health.current_health < start_health:
			first_hit_at = t
		elif first_hit_at >= 0.0 and second_hit_at < 0.0 and health.current_health <= start_health - CombatConfig.ENEMY_DAMAGE * 2:
			second_hit_at = t
			break
	var lost := start_health - health.current_health
	print("[COMBAT-TEST]   hero health %d -> %d" % [start_health, health.current_health])
	_check(first_hit_at >= 0.0, "the enemy lands an attack when the hero is in range")
	_check(lost == CombatConfig.ENEMY_DAMAGE * 2, "two landed attacks take exactly %d each" % CombatConfig.ENEMY_DAMAGE)
	if second_hit_at > 0.0 and first_hit_at >= 0.0:
		print("[COMBAT-TEST]   gap between the two hits %.2f s" % (second_hit_at - first_hit_at))
	else:
		_check(false, "a second attack arrives")
	if attack_times.size() >= 2:
		var gap : float = float(attack_times[1]) - float(attack_times[0])
		print("[COMBAT-TEST]   gap between two attack starts %.2f s" % gap)
		_check(gap >= CombatConfig.ATTACK_COOLDOWN - 0.05, "attacks respect the %.1f s cooldown" % CombatConfig.ATTACK_COOLDOWN)
	else:
		_check(false, "two attacks started")


func _test_sword_damage() -> void:
	_section("hero sword damages the enemy")
	var health := _enemy_health()
	var before := health.current_health
	# hold the enemy still so this measures the sword, not the fight
	enemy.set_physics_process(false)
	_place(enemy, Vector3(0.0, 0.2, 0.0))
	_place(player, Vector3(0.0, 0.2, -1.7))
	## The body faces -Z, so atan2(dx, dz) alone turns him 180 degrees away from the enemy and the
	## swing cone finds nothing. look_at points his -Z at the target, which is what the cone uses.
	var aim := Vector3(enemy.global_position.x, player.global_position.y, enemy.global_position.z)
	if aim.distance_to(player.global_position) > 0.01:
		player.look_at(aim, Vector3.UP)
	await _wait(0.1)
	player.attack()
	await _wait(1.6)
	print("[COMBAT-TEST]   enemy health %d -> %d" % [before, health.current_health])
	_check(before - health.current_health == CombatConfig.SWORD_DAMAGE,
		"one sword swing takes exactly %d from the enemy" % CombatConfig.SWORD_DAMAGE)


func _test_hit_feedback() -> void:
	_section("hit feedback")
	var health := _enemy_health()
	var before_health := health.current_health
	var before_pos := enemy.global_position
	var info := EquipmentResource.new()
	info.object_type = "SLASH"
	info.power = CombatConfig.SWORD_DAMAGE
	enemy.hit(player, info)
	var scale_right_after := Engine.time_scale
	var skin : Node = enemy.get_node_or_null("mannyquin")
	var flashing : bool = skin != null and skin.has_method("is_flashing") and bool(skin.call("is_flashing"))
	## The knockback tween runs in game time, and a hit stop slows game time right at this moment, so
	## a fixed wall-clock wait measures a push that is still in flight. Wait for the push to finish.
	var waited := 0.0
	while waited < 2.0 and bool(enemy.call("_knockback_running")):
		await _wait(0.02)
		waited += 0.02
	var moved := before_pos.distance_to(enemy.global_position)
	print("[COMBAT-TEST]   health %d -> %d, pushed %.3f m, time_scale %.3f, flashing %s" % [
		before_health, health.current_health, moved, scale_right_after, str(flashing)])
	_check(before_health - health.current_health == CombatConfig.SWORD_DAMAGE, "a landed hit removes the sword's damage")
	_check(scale_right_after < 1.0, "hit stop engages on impact")
	_check(flashing, "the struck body flashes")
	_check(absf(moved - CombatConfig.KNOCKBACK) < 0.06, "knockback is %.2f m" % CombatConfig.KNOCKBACK)
	await _wait(0.3)
	_check(is_equal_approx(Engine.time_scale, 1.0), "time scale is restored after the hit stop")
	_check(not (skin != null and skin.has_method("is_flashing") and bool(skin.call("is_flashing"))), "the flash is gone after 0.1 s")


func _test_enemy_bar() -> void:
	_section("enemy health bar follows range")
	var health := _enemy_health()
	var bar := health.health_bar_control as Control
	enemy.set_physics_process(true)
	_place(player, Vector3(0.0, 0.2, 0.0))
	_place(enemy, Vector3(0.0, 0.2, 6.0))
	## The follow camera lags behind the body it follows, and a bar is deliberately never drawn over
	## a body that is behind the lens. On a software-rendered box at 2-3 fps the camera needs a moment
	## to get round to the enemy, so wait for it instead of measuring mid-swing of the camera.
	## A player looking at the enemy is the normal case; the camera then sits behind the hero and the
	## enemy is in front of the lens.
	## This check is about the bar, not about the camera: put the lens where a player standing behind
	## the hero would have it, looking at the enemy, so the only thing under test is the bar itself.
	var cam2 := get_viewport().get_camera_3d()
	if cam2 != null:
		cam2.global_position = player.global_position + Vector3(0.0, 2.4, -3.2)
		cam2.look_at(enemy.global_position + Vector3(0.0, 1.2, 0.0), Vector3.UP)
		cam2.make_current()
	await _wait(0.2)
	await _wait(0.2)
	print("[BARTEST] bar=%s visible=%s mode=%d timer=%.2f parent_vis=%s" % [str(bar), str(bar.visible) if bar else "null", health._bar_mode, (health.show_timer.time_left if health.show_timer else -1.0), str(bar.get_parent().visible) if bar and bar.get_parent() else "?"])
	var near_visible := bar != null and bar.visible
	_place(player, Vector3(0.0, 0.2, 0.0))
	_place(enemy, Vector3(0.0, 0.2, 30.0))
	if health.show_timer != null:
		health.show_timer.start()
	await _wait(0.2)
	var far_visible := bar != null and bar.visible
	_check(near_visible, "the bar is up while the hero is inside the detection radius")
	_check(not far_visible, "the bar is gone when the hero is out of range")


func _test_enemy_death() -> void:
	_section("enemy death")
	var health := _enemy_health()
	_place(player, Vector3(0.0, 0.2, 0.0))
	_place(enemy, Vector3(0.0, 0.2, 1.5))
	enemy.set_physics_process(false)
	var info := EquipmentResource.new()
	info.object_type = "SLASH"
	info.power = CombatConfig.SWORD_DAMAGE
	var guard := 0
	while health.current_health > 0 and guard < 10:
		guard += 1
		enemy.hit(player, info)
		await _wait(CombatConfig.HURT_LOCK + 0.05)
	print("[COMBAT-TEST]   enemy health now %d, state %d" % [health.current_health, enemy.current_state])
	_check(health.current_health == 0, "enough hits bring the enemy to zero")
	_check(enemy.current_state == enemy.state.DEAD, "the enemy is in the DEAD state")
	_check(enemy.collision_layer == 0, "a dead enemy is out of collision")
	_check(not enemy.is_in_group("targets"), "a dead enemy is out of the targets group")
	var alive_after := 0.0
	while alive_after < 3.6 and is_instance_valid(enemy):
		await _wait(0.1)
		alive_after += 0.1
	_check(not is_instance_valid(enemy), "the body disappears after %.1f s" % CombatConfig.DEATH_DESPAWN)
	print("[COMBAT-TEST]   gone after %.1f s" % alive_after)


func _test_player_death_and_restart() -> void:
	_section("hero death + restart")
	var health := _player_health()
	var hud := player.get_node_or_null("GUI/HealthBar")
	health.take_damage(health.current_health - 5)
	await _wait(0.1)
	var hud_value = hud.get("_value") if hud != null else null
	_check(hud_value != null and is_equal_approx(float(hud_value), float(health.current_health)),
		"the HUD bar reads the hero's real health")
	health.take_damage(50)
	await _wait(0.3)
	_check(player.is_dead, "the hero dies at zero health")
	var screen := get_tree().current_scene.get_node_or_null("DeathScreen")
	_check(screen != null, "a death screen is added")
	if screen == null:
		_finish()
		return
	var button := screen.get_node_or_null("Root/Restart") as Button
	_check(button != null and button.text == "RESTART", "the death screen carries the restart button")
	await _wait(2.2)
	_check(button != null and button.visible and button.modulate.a > 0.9, "the button is visible after the card fades in")
	Engine.set_meta(RESTART_KEY, true)
	Engine.set_meta(FAIL_KEY, failures)
	if button != null:
		button.pressed.emit()
		return
	_finish()


# ---------------------------------------------------------------- helpers

func _player_health() -> HealthSystem:
	return player.get_node("HealthSystem") as HealthSystem


func _enemy_health() -> HealthSystem:
	return enemy.get_node("HealthSystem") as HealthSystem


func _distance() -> float:
	return Vector3(enemy.global_position.x - player.global_position.x, 0.0, enemy.global_position.z - player.global_position.z).length()


func _place(node: Node3D, at: Vector3) -> void:
	node.global_position = at
	if node is CharacterBody3D:
		(node as CharacterBody3D).velocity = Vector3.ZERO


func _await_until(condition: Callable, timeout: float) -> bool:
	var waited := 0.0
	while waited < timeout:
		if bool(condition.call()):
			return true
		await _wait(0.05)
		waited += 0.05
	return bool(condition.call())


func _wait(seconds: float) -> void:
	# real time, so a hit stop does not stretch the test's own clock
	await get_tree().create_timer(seconds, true, false, true).timeout


func _section(title: String) -> void:
	print("[COMBAT-TEST] -- %s" % title)


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("[COMBAT-TEST]   %s  %s" % ["PASS" if ok else "FAIL", what])


func _finish() -> void:
	if not is_inside_tree():
		return
	print("[COMBAT-TEST] RESULT %s (%d checks, %d failed)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
