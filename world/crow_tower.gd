extends Node3D
## المرحلة ٢ — برج الغربان. The stage-2 environment, built as its own stage so it can be judged on
## its own before it is joined to stage 1: a stone courtyard under a crow tower, an approach road, a
## stair to the door, patrol markers the enemy army will use, and four braziers for the only warm
## light. No combat numbers live here - this stage builds ground, architecture and paths.

const PBR_SET_GROUND := "cobblestone_floor_04"
const PBR_SET_WALL := "castle_wall_slates"
const PBR_SET_PATH := "cobblestone_floor_04"
const PLAYER_SCENE := preload("res://player/player_charbody3d.tscn")
const CROW_UNITS := preload("res://enemy/crow_units.gd")
const VILLAGE_SCENE := "res://demo_level/village.tscn"
const ChestScript := preload("res://world/potion_chest.gd")
var player: Node3D
var chest: Node3D
## Same sky shader the village uses, so both stages paint the same night.
const SKY_SHADER := """
shader_type sky;
uniform vec3 top_col;
uniform vec3 horizon_col;
uniform float horizon_at;
uniform vec3 moon_dir;
uniform float moon_size;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void sky() {
	float y = EYEDIR.y;
	float t = clamp((y + horizon_at) / (1.0 + horizon_at), 0.0, 1.0);
	vec3 base = mix(horizon_col, top_col, t);
	// Stars: a stable hash on the direction, only above the horizon, and never in the moon's glow.
	vec3 d = normalize(EYEDIR);
	vec2 g = floor(d.xz * 220.0 / max(d.y + 0.35, 0.05));
	float star = step(0.9965, h21(g)) * smoothstep(0.02, 0.25, d.y);
	base += vec3(star) * vec3(0.75, 0.80, 0.95);
	float md = distance(d, normalize(moon_dir));
	float disc = smoothstep(moon_size, moon_size * 0.82, md);
	float halo = smoothstep(moon_size * 3.2, moon_size, md) * 0.35;
	base += vec3(0.85, 0.89, 1.0) * disc * 2.2;
	base += vec3(0.45, 0.52, 0.75) * halo;
	COLOR = base;
}
"""

var _log: Array[String] = []
## Second wave: the courtyard's four are the opening fight, not the whole fight. When the last of them
## goes down another four come up the road from the gate, so clearing the yard is not the end of it.
var _army_units: Array = []
var _wave := 1
var _wave_timer := 0.0
var _sky: MeshInstance3D
var _returning := false
## Survives the death screen's restart, which reloads the whole scene: without it the test
## cannot see the far side of the reload, because the node that ran it is gone.
static var _death_test_seen_restart := false
## Same trick for the end card's own button: the press reloads the scene, so the only place that can
## read the far side is the fresh scene's _ready.
static var _victory_restart_seen := false
var _hb := 0
## Set by the village before the gate hands the player over; the run continues here.
static var playthrough := false


func _ready() -> void:
	_lighting()
	_build()
	var music := preload("res://world/stage_music.gd").new()
	music.name = "StageMusic"
	add_child(music)
	var budget := RaadFireBudget.new()
	budget.name = "FireBudget"
	add_child(budget)
	if _arg("--stage") != "":
		_stage_camera()
		for c in get_tree().root.get_children():
			if c is CanvasLayer or c is Control:
				(c as CanvasItem).visible = false
	else:
		_spawn_player()
		_return_portal()
		## The same HUD stage 1 wears. Without this the tower showed the template's own red bar and
		## item slot, so walking through the gate changed the interface as well as the level.
		_place_chest()
		var install := preload("res://ui/hud_install.gd").new()
		install.name = "HudInstall"
		install.player = player
		add_child(install)
		if _arg("--attacktest") != "":
			_attack_test()
		if _arg("--killtest") != "":
			_kill_test()
		if _arg("--hudtest") != "":
			_hud_test()
		if _arg("--guardtest") != "":
			_guard_test()
		if _arg("--dodgetest") != "":
			_dodge_test()
		if _arg("--verbtest") != "":
			_verb_test()
		if _arg("--jumptest") != "":
			_jump_test()
		if _arg("--locktest") != "":
			_lock_test()
		if _arg("--waveengage") != "":
			_wave_engage()
		if _arg("--bossedge") != "":
			_boss_edge()
		if _arg("--bosskill") != "":
			_boss_kill()
		if _arg("--bossduel") != "":
			_boss_duel()
		if _arg("--chesttest") != "":
			_chest_test()
		if _arg("--crowhurt") != "":
			_crow_hurt_test()
		if _arg("--wavetest") != "":
			_wave_test()
		if _arg("--wardendeath") != "":
			_warden_death_test()
		if _arg("--victoryshot") != "":
			_victory_shot(String(_arg("--victoryshot")))
		if _arg("--victoryrestart") != "":
			_victory_restart_test()
		if _arg("--bossdps") != "":
			_boss_dps()
		if _arg("--rooffall") != "":
			_roof_fall()
		if _arg("--perf") != "":
			_perf()
		if _arg("--fuzz") != "":
			_fuzz()
		if playthrough:
			_playthrough_tower()
		if _arg("--bosstest") != "":
			_boss_test()
		if _arg("--bossshot") != "":
			await _boss_shot(String(_arg("--bossshot")))
			get_tree().quit(0)
			return
		if _arg("--matscan") != "":
			await _mat_scan()
			get_tree().quit(0)
			return
		if _arg("--chestcam") != "":
			_chest_cam()
	if _arg("--roofshot") != "":
		await _roof_shot(String(_arg("--roofshot")))
		get_tree().quit(0)
		return
	var shot := _arg("--shot")
	if shot != "":
		## --shotat=<seconds> holds the capture back: a fight needs time to happen before the frame is
		## worth taking, and one second only ever catches the spawn.
		var wait := 1.0
		if _arg("--shotat") != "":
			wait = float(_arg("--shotat"))
		await get_tree().create_timer(wait).timeout
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png(shot)
		print("[TOWER] shot=%s err=%d size=%dx%d" % [shot, err, img.get_width(), img.get_height()])
		get_tree().quit(0 if err == OK else 1)
		return
	if _arg("--hold") != "":
		await get_tree().create_timer(float(_arg("--hold"))).timeout
		get_tree().quit()
	for l in _log:
		print("[TOWER] ", l)


## The stage is playable, not a diorama: the hero arrives on the approach road with his own camera,
## and the road's far end is the way back to the village.
func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	add_child(player)
	player.global_position = Vector3(0.0, 0.4, 42.0)
	## Same debugging hook stage 1 has: --at=x,z puts the hero somewhere else, which is the only way to
	## stand next to the army without walking the whole approach road.
	if _arg("--at") != "":
		var parts: PackedStringArray = _arg("--at").split(",")
		if parts.size() == 2:
			player.global_position = Vector3(float(parts[0]), player.global_position.y, float(parts[1]))
	## Facing the tower, not the road back. The hero arrives at z=42 with the tower toward z=0 and the
	## return portal at z=46.5, so a half turn here pointed the camera down the empty end of the road:
	## the first frame of stage 2 was a bare floor with the level behind the player's back.
	player.rotation.y = 0.0
	var arm := player.find_child("FollowCam", true, false)
	if arm is Node3D:
		(arm as Node3D).rotation.y = 0.0
	print("[TOWER] player spawned at ", player.global_position)


## Does the hero's own sword hurt a crow, and can it kill one? The stage could be walked through and
## the crows could hit the player, but nothing had ever swung the other way. Six swings, real input
## through the same action the touch button sends, and the target's health printed before and after
## each one.
func _attack_test() -> void:
	for i in 90:
		await get_tree().process_frame
	var foe: Node3D = null
	var best := 1.0e9
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or not b.has_method("hit"):
			continue
		var d := b.global_position.distance_to(player.global_position)
		if d < best:
			best = d
			foe = b
	if foe == null:
		print("[ATK] no target in the level")
		return
	## Stand 1.9 m off it and face it, the same distance the fight harness uses: inside the sword's
	## 2.2 m reach and outside the crow's own body.
	var away := player.global_position - foe.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	player.global_position = foe.global_position + away * 1.9
	var face := foe.global_position - player.global_position
	face.y = 0.0
	player.rotation.y = atan2(-face.x, -face.z)
	for i in 10:
		await get_tree().process_frame
	var hs = foe.get("health_system")
	print("[ATK] foe=%s hp=%d gap=%.2f" % [foe.name, int(hs.get("current_health")) if hs != null else -1, (foe.global_position - player.global_position).length()])
	## Swing until it dies: the death path is where a state machine usually breaks, and a creature
	## that reaches zero health without leaving the fight is a level that cannot be cleared.
	for swing in 20:
		var ev := InputEventAction.new()
		ev.action = "use_weapon_light"
		ev.pressed = true
		Input.parse_input_event(ev)
		await get_tree().create_timer(0.1).timeout
		var ev2 := InputEventAction.new()
		ev2.action = "use_weapon_light"
		ev2.pressed = false
		Input.parse_input_event(ev2)
		await get_tree().create_timer(0.9).timeout
		var hp_now: int = int(hs.get("current_health")) if hs != null else -1
		print("[ATK] swing %d -> hp=%d alive=%s" % [swing + 1, hp_now, str(is_instance_valid(foe) and not foe.is_queued_for_deletion())])
		if hp_now <= 0:
			break
	for i in 90:
		await get_tree().process_frame
	print("[ATK] after the kill: valid=%s queued=%s" % [str(is_instance_valid(foe)), str(foe.is_queued_for_deletion() if is_instance_valid(foe) else true)])
	get_tree().quit()


## The death loop, end to end: the hero dies in stage 2, the death screen appears with its restart
## button, and pressing it puts a live hero back in the level. A level where dying leaves you stuck is
## worse than one where the enemies are hard.
func _kill_test() -> void:
	if _death_test_seen_restart:
		_death_test_seen_restart = false
		## The tower builds its world before it spawns the hero, so the far side of the restart needs
		## the same time a cold load takes, not a frame or two.
		await get_tree().create_timer(12.0).timeout
		## The node is named "Player"; its script is the one called PlayerCharacterBodySoulsBase.
		var p3 := get_tree().current_scene.find_child("Player", true, false)
		print("[DEATH] after restart: scene=%s player=%s dead=%s hp=%d" % [
			str(get_tree().current_scene.name), str(p3 != null),
			str(p3.get("is_dead")) if p3 != null else "?",
			int((p3.get("health_system")).get("current_health")) if p3 != null else -1])
		get_tree().quit()
		return
	for i in 90:
		await get_tree().process_frame
	var foe: Node3D = null
	var best := 1.0e9
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or not b.has_method("hit"):
			continue
		var d := b.global_position.distance_to(player.global_position)
		if d < best:
			best = d
			foe = b
	if foe == null:
		print("[DEATH] no target in the level")
		return
	var away := player.global_position - foe.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	player.global_position = foe.global_position + away * 1.9
	var hs = player.get("health_system")
	if hs == null:
		print("[DEATH] the player has no health system")
		return
	## Ten health, so the next landed hit is the killing one: waiting for a full 100 to be chipped away
	## at one hit every eleven seconds would take two minutes of test for the same code path.
	hs.set("current_health", 10)
	print("[DEATH] player hp set to 10, waiting for the killing hit")
	for i in 60 * 25:
		## The restart reloads the scene under this loop; once it is gone there is no tree to await.
		if not is_inside_tree() or get_tree() == null:
			return
		await get_tree().process_frame
		if bool(player.get("is_dead")):
			break
	print("[DEATH] is_dead=", str(player.get("is_dead")))
	var host := get_tree().current_scene
	print("[DEATH] screen in the tree=", str(host.has_node("DeathScreen")))
	await get_tree().create_timer(2.5).timeout
	var btn := host.find_child("Restart", true, false) as Button
	print("[DEATH] restart button=", str(btn != null))
	if btn != null:
		_death_test_seen_restart = true
		btn.emit_signal("pressed")
		for i in 150:
			await get_tree().process_frame
		var scene := get_tree().current_scene
		var p2 := scene.find_child("PlayerCharacterBodySoulsBase", true, false) if scene != null else null
		print("[DEATH] after restart: scene=%s player=%s dead=%s" % [
			str(scene.name) if scene != null else "none", str(p2 != null),
			str(p2.get("is_dead")) if p2 != null else "?"])
	get_tree().quit()


## Does the HUD actually follow the hero in stage 2? The bars were installed by ui/hud_install.gd
## for the first time here, and a bar that never moves is invisible until someone is hit. Damages the
## health through its own signal rather than by setting the number, because the signal is what the HUD
## is wired to.
func _hud_test() -> void:
	for i in 30:
		await get_tree().process_frame
	var hs = player.get("health_system")
	var hud := get_tree().current_scene.find_child("RaadHudDraw", true, false)
	if hs == null or hud == null:
		print("[HUDTEST] player_hs=%s hud=%s" % [str(hs != null), str(hud != null)])
		get_tree().quit()
		return
	print("[HUDTEST] before: player_hp=%d hud_hp=%.2f" % [int(hs.get("current_health")), float(hud.get("_hp"))])
	hs.set("current_health", 40)
	hs.emit_signal("health_updated", 40, int(hs.get("total_health")))
	for i in 10:
		await get_tree().process_frame
	print("[HUDTEST] after: player_hp=%d hud_hp=%.2f" % [int(hs.get("current_health")), float(hud.get("_hp"))])
	get_tree().quit()


## Guard, A/B: the same hit the crow lands (enemy_base_root_motion.gd calls `_player.hit(self, info)`)
## delivered twice, once with the guard held and once without. Guarding is supposed to turn a hit into
## a block and take no health at all; if the number moves while guarding, the shield is decoration.
func _guard_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var hs = player.get("health_system")
	if hs == null:
		print("[GUARD] the player has no health system")
		get_tree().quit()
		return
	var info := EquipmentResource.new()
	info.object_type = "SLASH"
	info.power = 12
	var hp0 := int(hs.get("current_health"))
	var ev := InputEventAction.new()
	ev.action = "use_gadget_light"
	ev.pressed = true
	Input.parse_input_event(ev)
	for i in 12:
		await get_tree().process_frame
	print("[GUARD] guard held: guarding=%s hp=%d" % [str(player.get("guarding")), int(hs.get("current_health"))])
	player.hit(null, info)
	for i in 12:
		await get_tree().process_frame
	var hp1 := int(hs.get("current_health"))
	print("[GUARD] hit while guarding: hp %d -> %d" % [hp0, hp1])
	var ev2 := InputEventAction.new()
	ev2.action = "use_gadget_light"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	for i in 40:
		await get_tree().process_frame
	print("[GUARD] guard released: guarding=%s" % str(player.get("guarding")))
	player.hit(null, info)
	for i in 12:
		await get_tree().process_frame
	print("[GUARD] hit without guarding: hp %d -> %d" % [hp1, int(hs.get("current_health"))])
	get_tree().quit()


## The dodge, measured: the player's hit() has no dodge case, so a dodge only saves the hero if it
## actually carries him out of the enemy's reach. This presses the dodge and reports how far he went
## and how far he ends up from the crow.
func _dodge_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var foe: Node3D = null
	var best := 1.0e9
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or not b.has_method("hit"):
			continue
		var d := b.global_position.distance_to(player.global_position)
		if d < best:
			best = d
			foe = b
	if foe == null:
		print("[DODGE] no target")
		get_tree().quit()
		return
	var away := player.global_position - foe.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	player.global_position = foe.global_position + away * 1.9
	var face := foe.global_position - player.global_position
	face.y = 0.0
	player.rotation.y = atan2(-face.x, -face.z)
	for i in 12:
		await get_tree().process_frame
	var p0 := player.global_position
	var d0 := p0.distance_to(foe.global_position)
	var st0 := float(player.get("stamina"))
	var ev := InputEventAction.new()
	ev.action = "dodge_dash"
	ev.pressed = true
	Input.parse_input_event(ev)
	for i in 4:
		await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "dodge_dash"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	for i in 45:
		await get_tree().process_frame
	var p1: Vector3 = player.global_position
	print("[DODGE] moved=%.2f m, gap %.2f -> %.2f m, stamina %.0f -> %.0f, dodging=%s" % [
		p1.distance_to(p0), d0, p1.distance_to(foe.global_position), st0, float(player.get("stamina")),
		str(player.get("dodging"))])
	get_tree().quit()


## The other two verbs on the HUD, measured: the jump has to actually leave the ground, and the
## potion has to give health back and spend one. Both are buttons the player presses in the first
## minute, and a button that does nothing is invisible in a still frame.
func _verb_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var hs = player.get("health_system")
	## --- jump
	var y0: float = player.global_position.y
	var ev := InputEventAction.new()
	ev.action = "jump"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().create_timer(0.1).timeout
	var ev2 := InputEventAction.new()
	ev2.action = "jump"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	var peak := y0
	for i in 90:
		await get_tree().physics_frame
		peak = maxf(peak, player.global_position.y)
	print("[JUMP] y=%.2f peak=%.2f rise=%.2f m floor_now=%s" % [y0, peak, peak - y0, str(player.is_on_floor())])
	## --- potion
	if hs == null:
		print("[POTION] no health system")
		get_tree().quit()
		return
	hs.set("current_health", 40)
	hs.emit_signal("health_updated", 40, int(hs.get("total_health")))
	for i in 10:
		await get_tree().process_frame
	var inv = player.get("inventory_system")
	var before_hp := int(hs.get("current_health"))
	var before_n := -1
	if inv != null:
		var arr: Array = inv.get("inventory")
		var cur = arr[0] if arr.size() > 0 else null
		before_n = int(cur.count) if cur != null else -1
	player.call("use_item")
	## Where the potion actually ends up: the drink heals through the item's own Area3D touching the
	## player, so a potion that lands outside his capsule is consumed and heals nothing.
	for i in 120:
		await get_tree().process_frame
		if i == 40 or i == 80:
			for n in get_tree().get_nodes_in_group("player"):
				pass
			for n2 in get_tree().current_scene.find_children("*", "", true, false):
				if n2 is RigidBody3D:
					print("[POTION] item %s at %s dist_to_player=%.2f" % [n2.name, str(n2.global_position), n2.global_position.distance_to(player.global_position)])
	var after_n := -1
	if inv != null:
		var arr2: Array = inv.get("inventory")
		var cur2 = arr2[0] if arr2.size() > 0 else null
		after_n = int(cur2.count) if cur2 != null else -1
	print("[POTION] hp %d -> %d, potions %d -> %d" % [before_hp, int(hs.get("current_health")), before_n, after_n])
	get_tree().quit()


func _return_portal() -> void:
	var area := Area3D.new()
	area.name = "ReturnPortal"
	area.collision_layer = 0
	area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(14.0, 4.0, 4.0)
	cs.shape = box
	area.add_child(cs)
	add_child(area)
	area.global_position = Vector3(0.0, 2.0, 46.5)
	area.body_entered.connect(_on_return)
	area.monitoring = true
	print("[TOWER] return portal at ", area.global_position)
	if _arg("--portaltest") != "":
		## Round-trip proof: after the gate has delivered the player here, walk him onto the return
		## portal so one command proves both directions.
		await get_tree().create_timer(1.2).timeout
		if is_instance_valid(player):
			player.global_position = Vector3(0.0, 0.4, 46.5)
			print("[TOWER] test: player on the return portal at ", player.global_position)


## The way back is a distance check, not an Area3D: an area only reports a body that moves into it,
## and the hero can arrive on this spot by a teleport (or by a scene change that places him there),
## which the area never sees. Five metres of the road's end is the gate.
func _process(_delta: float) -> void:
	_wave_watch(_delta)
	if player == null or not is_instance_valid(player):
		return
	## The village clamps the hero to its own map (z max 48), so the way back has to sit inside that
	## clamp: the road's south end at 46.5 is reachable, and 60 was not.
	if player.global_position.distance_to(Vector3(0.0, player.global_position.y, 46.5)) < 2.5:
		if not _returning:
			_returning = true
			_on_return(player)


## Half a second is fine for a wave check: the last crow's death animation is longer than that, and
## the second wave is meant to arrive a moment after the yard goes quiet.
func _wave_watch(delta: float) -> void:
	if _wave >= 2 or _army_units.is_empty():
		return
	_wave_timer += delta
	if _wave_timer < 0.5:
		return
	_wave_timer = 0.0
	for u in _army_units:
		if not is_instance_valid(u):
			continue
		var hs = u.get("health_system")
		if hs != null and int(hs.get("current_health")) > 0:
			return
	_wave = 2
	_spawn_wave_two()


func _spawn_wave_two() -> void:
	var army: Node = get_node_or_null("CrowArmy")
	if army == null:
		army = Node3D.new()
		army.name = "CrowArmy"
		add_child(army)
	## Up the road from the gate, in two pairs: the player who just cleared the yard turns round to
	## find the way he came in now held against him.
	var spots := [Vector3(-3.0, 0.1, 13.5), Vector3(3.0, 0.1, 13.5), Vector3(-1.4, 0.1, 16.2), Vector3(1.4, 0.1, 16.2)]
	var kinds := [1, 3, 0, 2]
	_army_units.clear()
	for i in spots.size():
		var u: Node3D = CROW_UNITS.spawn(army, int(kinds[i]), spots[i], PI)
		## The wave exists to press the player, but the road is 26 m long and a crow's own detect
		## range is 12-18 m: spawned at the gate with the hero up the street they stood there for ever
		## (measured: 20 s of game time, nearest 25.84 m, hero hp unchanged at 100). They are told to
		## notice him from where he stands.
		var reach: float = u.global_position.distance_to(player.global_position) + 4.0
		u.set("detect_range", maxf(float(u.get("detect_range")), reach))
		_army_units.append(u)
	print("[WAVE] first wave cleared, second wave up: units=%d" % spots.size())


func _on_return(body: Node3D) -> void:
	print("[TOWER] return area touched by ", body.name, " is_player=", body == player)
	if body != player or player == null:
		return
	print("[TOWER] player crossed back to the village")
	## The flag lives on the village's script as a static var, so it survives the scene change and
	## puts the hero back at the gate. A PackedScene has no such property; the script does.
	var vs: GDScript = load("res://world/village_level.gd")
	vs.set("enter_from_tower", true)
	## Deferred for the same reason as the village's gate: this can arrive from the Area3D's
	## body_entered, and a scene change inside a physics callback removes a CollisionObject mid-step.
	get_tree().call_deferred("change_scene_to_file", VILLAGE_SCENE)


func _stage_camera() -> void:
	var cam := Camera3D.new()
	cam.name = "StageCam"
	cam.fov = 55.0
	add_child(cam)
	if _arg("--armyshot") != "":
		cam.global_position = Vector3(0.0, 2.9, 17.8)
		cam.fov = 58.0
		cam.look_at(Vector3(0.0, 4.6, 6.0), Vector3.UP)
		## A showcase key so four bodies of one model read apart in a dark courtyard; it exists
		## only for this capture, not in the level.
		var key := DirectionalLight3D.new()
		key.light_energy = 0.42
		key.light_color = Color(1.0, 0.94, 0.86)
		key.rotation_degrees = Vector3(-36.0, 168.0, 0.0)
		key.shadow_enabled = false
		add_child(key)
		var fill := DirectionalLight3D.new()
		fill.light_energy = 0.30
		fill.light_color = Color(0.62, 0.72, 1.0)
		fill.rotation_degrees = Vector3(-28.0, -128.0, 0.0)
		add_child(fill)
	else:
		cam.global_position = Vector3(23.0, 8.5, 33.0)
		cam.look_at(Vector3(0.0, 12.5, 0.0), Vector3.UP)
	cam.make_current()


func _arg(name: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
		if a == name:
			return "1"
	return ""


## The village's own night, value for value: the same sky gradient, the same cold moon at the same
## energy, the same ambient and fog. A second stage that is lit differently reads as a different
## game, and the two are meant to be walked through one gate.
const SKY_BACK_TOP := Color(0.0450, 0.0980, 0.1700)
const SKY_BACK_HORIZON := Color(0.1360, 0.1610, 0.2420)
const SKY_BACK_HAZE := Color(0.1500, 0.1780, 0.2650)


func _lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("top_col", Vector3(SKY_BACK_TOP.r, SKY_BACK_TOP.g, SKY_BACK_TOP.b))
	sm.set_shader_parameter("horizon_col", Vector3(SKY_BACK_HORIZON.r, SKY_BACK_HORIZON.g, SKY_BACK_HORIZON.b))
	sm.set_shader_parameter("horizon_at", 0.35)
	sm.set_shader_parameter("moon_dir", Vector3(-0.30, 0.42, -0.86))
	sm.set_shader_parameter("moon_size", 0.030)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.31, 0.48)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.80
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.20
	env.adjustment_saturation = 0.72
	env.glow_enabled = true
	env.glow_intensity = 0.30
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.90
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.115, 0.132, 0.175)
	env.fog_sky_affect = 0.0
	env.fog_depth_begin = 15.0
	env.fog_depth_end = 70.0
	env.fog_depth_curve = 1.7
	env.fog_density = 0.016
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.60, 0.68, 0.92)
	moon.light_energy = 1.25
	moon.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	moon.shadow_enabled = true
	moon.shadow_blur = 1.6
	moon.shadow_bias = 0.04
	moon.directional_shadow_max_distance = 80.0
	add_child(moon)
	_log.append("lighting = village night (moon 1.25 cold, ambient 0.35, fog 15..70)")


## The visible sky is a gradient quad in front of the world, exactly as the village builds it: the
## Environment sky alone left the frame with a flat colour band instead of a horizon.
func _sky_backdrop() -> void:
	var grad := Gradient.new()
	grad.set_color(0, SKY_BACK_HORIZON)
	grad.set_color(1, SKY_BACK_TOP)
	grad.add_point(0.50, SKY_BACK_HORIZON)
	grad.add_point(0.56, SKY_BACK_HAZE)
	grad.add_point(0.75, SKY_BACK_TOP)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 8
	tex.height = 512
	tex.fill_from = Vector2(0.0, 1.0)
	tex.fill_to = Vector2(0.0, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	var q := QuadMesh.new()
	q.size = Vector2(700.0, 268.0)
	_sky = MeshInstance3D.new()
	_sky.name = "SkyBackdrop"
	_sky.mesh = q
	_sky.material_override = m
	_sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky.extra_cull_margin = 2000.0
	add_child(_sky)


func _mat(set_name: String) -> Material:
	var m: Material = load("res://world/village.gd").pbr_shader_mat(set_name)
	return m


## The PBR sets tile in world space, so the tile size has to be chosen for the object: at the set's
## own default the 26 m tower and the 6 m walls came out as fine speckle instead of courses of stone.
func _mat_tiled(set_name: String, tile: float, tint := 0.55, rough_low := 0.78) -> ShaderMaterial:
	var base := _mat(set_name) as ShaderMaterial
	if base == null:
		return null
	var m := base.duplicate() as ShaderMaterial
	m.set_shader_parameter("tile_scale", tile)
	## Night stone is not white stone: the tint brings the albedo down to the village's own range and
	## the roughness floor stops the moonlight turning the walls into a specular sheet.
	m.set_shader_parameter("tint", Color(tint, tint, tint, 1.0))
	m.set_shader_parameter("rough_low", rough_low)
	m.set_shader_parameter("rough_high", 1.0)
	return m


func _box(nm: String, size: Vector3, pos: Vector3, mat: Material, yaw := 0.0, collide := true) -> Node3D:
	var body := StaticBody3D.new() if collide else Node3D.new()
	body.name = nm
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
	add_child(body)
	body.position = pos
	body.rotation.y = yaw
	return body


func _build() -> void:
	## Ground: one plane, textured with the same cobble set the village streets use, so the stage
	## belongs to the same world rather than sitting on a grey sheet.
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	var pm := PlaneMesh.new()
	pm.size = Vector2(160.0, 160.0)
	ground.mesh = pm
	var gm := _mat(PBR_SET_GROUND) as ShaderMaterial
	if gm != null:
		## The set's default tiling repeats every few centimetres across a 160 m plane, which at this
		## distance is pure noise. Wide enough that one tile covers a few paces of courtyard.
		var g2 := gm.duplicate() as ShaderMaterial
		g2.set_shader_parameter("tile_scale", 0.035)
		g2.set_shader_parameter("tint", Color(0.62, 0.62, 0.64, 1.0))
		g2.set_shader_parameter("rough_low", 0.80)
		g2.set_shader_parameter("rough_high", 1.0)
		ground.material_override = g2
	else:
		ground.material_override = gm
	## A plane whose texture repeats on the world axes reads as a checkerboard. A few degrees of
	## rotation breaks the alignment, and the bigger tile keeps the repeat out of sight range.
	ground.rotation.y = deg_to_rad(13.0)
	add_child(ground)
	var gb := StaticBody3D.new()
	var gcs := CollisionShape3D.new()
	var gsh := BoxShape3D.new()
	gsh.size = Vector3(160.0, 0.4, 160.0)
	gcs.shape = gsh
	gb.add_child(gcs)
	add_child(gb)
	gb.position = Vector3(0.0, -0.2, 0.0)
	_log.append("ground 160x160 cobble")

	var wall := _mat_tiled(PBR_SET_WALL, 0.075, 0.50, 0.92)
	## Courtyard: 34 m across, 6 m high walls with a 8 m gate on the south side. The gate is a gap,
	## not a door: the approach has to read from the road before anything else.
	_box("WallN", Vector3(34.0, 6.0, 1.2), Vector3(0.0, 3.0, -17.0), wall)
	_box("WallE", Vector3(1.2, 6.0, 34.0), Vector3(17.0, 3.0, 0.0), wall)
	_box("WallW", Vector3(1.2, 6.0, 34.0), Vector3(-17.0, 3.0, 0.0), wall)
	_box("WallS_L", Vector3(13.0, 6.0, 1.2), Vector3(-10.5, 3.0, 17.0), wall)
	_box("WallS_R", Vector3(13.0, 6.0, 1.2), Vector3(10.5, 3.0, 17.0), wall)
	## Battlement teeth, so the wall is a castle wall and not a fence.
	var teeth := 0
	for i in 12:
		var x := -16.0 + 2.9 * float(i)
		_box("ToothN%d" % i, Vector3(1.4, 1.2, 1.4), Vector3(x, 6.6, -17.0), wall, 0.0, false)
		teeth += 1
	_log.append("walls 34x34 h6 gate 8 teeth=%d" % teeth)

	## The tower itself: the round tower from the fantasy kit, fitted by height so the courtyard is
	## proportioned to it rather than to whatever the file was authored at.
	var tower_scene := load("res://assets/fantasy/round_tower.glb") as PackedScene
	if tower_scene != null:
		var t := tower_scene.instantiate() as Node3D
		add_child(t)
		var ab := _aabb(t)
		var h: float = ab.size.y
		var s: float = 26.0 / maxf(h, 0.001)
		t.scale = Vector3(s, s, s)
		var ab2 := _aabb(t)
		t.position = Vector3(0.0, -ab2.position.y, 0.0)
		_log.append("tower aabb size=%.2f,%.2f,%.2f pos=%.2f,%.2f,%.2f" % [
			ab2.size.x, ab2.size.y, ab2.size.z, ab2.position.x, ab2.position.y, ab2.position.z])
		## The file's own material is a dark navy that reads as one black mass under a night moon.
		## It is re-dressed in the village's stone so the tower is built from the same rock as the
		## walls it stands in, and the courses, the corbels and the door surround all show.
		var stone := _mat_tiled(PBR_SET_WALL, 0.075, 0.52, 0.92)
		var dressed := 0
		var st: Array = [t]
		while not st.is_empty():
			var n: Node = st.pop_back()
			for c in n.get_children():
				st.append(c)
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for si in mi.mesh.get_surface_count():
				mi.set_surface_override_material(si, stone)
				dressed += 1
		_log.append("tower raw_h=%.2f scale=%.4f fitted=%.1f stone_surfaces=%d" % [h, s, ab2.size.y, dressed])
	else:
		_log.append("tower MISSING round_tower.glb")

	## Approach road: from the south edge of the map to the gate, then a stair up to the tower door.
	var path_mat := _mat_tiled(PBR_SET_PATH, 0.67, 0.62, 0.80)
	_box("Road", Vector3(8.0, 0.12, 46.0), Vector3(0.0, 0.02, 40.0), path_mat, 13.0, false)
	var court_mat := _mat_tiled(PBR_SET_PATH, 0.67, 0.62, 0.80)
	_box("Court", Vector3(26.0, 0.10, 26.0), Vector3(0.0, 0.03, 0.0), court_mat, 13.0, false)
	var steps := 10
	for i in steps:
		var y := 0.28 * float(i + 1)
		_box("Step%d" % i, Vector3(9.0, 0.28, 1.1), Vector3(0.0, y * 0.5, 12.5 - 1.1 * float(i)), wall)
	_log.append("road 8x46 court 26 steps=%d" % steps)
	_build_roof()

	## Patrol markers: the path the crow army will walk. They are markers only - this stage owns
	## ground and routes, the enemy army owns bodies and combat.
	var patrol := Node3D.new()
	patrol.name = "Patrol"
	add_child(patrol)
	var ring := 12.0
	for i in 8:
		var a := TAU * float(i) / 8.0
		var mk := Marker3D.new()
		mk.name = "Patrol%02d" % i
		mk.position = Vector3(cos(a) * ring, 0.1, sin(a) * ring)
		patrol.add_child(mk)
	_log.append("patrol markers=8 ring=%.0f" % ring)
	## The army on those paths: the four crow units, one per quarter of the ring, so the courtyard is
	## held rather than empty. It used to be behind --army, which meant the stage shipped empty and the
	## only way to meet a crow was a capture flag; the player walks through the gate into the courtyard
	## now, so the army is part of the level and --noarmy is what turns it off.
	if _arg("--noarmy") == "":
		var army := Node3D.new()
		army.name = "CrowArmy"
		add_child(army)
		## A lineup for the capture: the four stand in a shallow arc facing the camera with the tower
		## behind them, because at the distance that fits a 26 m tower four 2 m bodies are specks.
		var lineup := _arg("--lineup") != ""
		var spots := [Vector3(-4.2, 0.1, 11.0), Vector3(-1.4, 0.1, 12.4), Vector3(1.4, 0.1, 12.4), Vector3(4.2, 0.1, 11.0)]
		## The ring of radius 11 put one of the four on the stair in front of the door, and put the
		## other three within reach of the tower's base. They hold the four corners of the courtyard
		## instead: the road, the stair and the door stay clear, which is the way the player walks in.
		var corners := [Vector3(-11.0, 0.1, -11.0), Vector3(11.0, 0.1, -11.0), Vector3(-11.0, 0.1, 9.0), Vector3(11.0, 0.1, 9.0)]
		for i in 4:
			var p2: Vector3 = corners[i]
			## Facing the middle of the courtyard, where the player arrives: forward is -Z turned by
			## rotation.y, so the yaw that looks at the origin from p is atan2(p.x, p.z).
			var yaw := atan2(p2.x, p2.z)
			if lineup:
				p2 = spots[i]
				yaw = 0.0
			_army_units.append(CROW_UNITS.spawn(army, i, p2, yaw))
		_log.append("army units=4")

	## Four braziers: the only warm light, one at each courtyard corner, so the tower reads as held
	## rather than abandoned.
	var fires := 0
	for p in [Vector3(-14.0, 1.4, -14.0), Vector3(14.0, 1.4, -14.0), Vector3(-5.6, 1.4, 15.4), Vector3(5.6, 1.4, 15.4)]:
		var stand := _box("Brazier%d" % fires, Vector3(0.8, 1.4, 0.8), Vector3(p.x, 0.7, p.z), wall, 0.0, false)
		RaadFire.spawn(self, p, 1.0)
		fires += 1
	_log.append("braziers=%d" % fires)


func _aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.mesh.get_aabb() if mi.is_inside_tree() else mi.mesh.get_aabb()
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	return out


## Jump: the button is on the phone at (320,562) and the input map has the action, so what has to be
## measured is whether the body actually leaves the ground and comes back. A jump that sets velocity
## but is swallowed by the locomotion state, or one that never lands, is a dead control either way.
func _jump_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var y0: float = player.global_position.y
	var floor0: bool = player.is_on_floor()
	var seen := [0]
	player.jump_started.connect(func() -> void: seen[0] += 1)
	var ev := InputEventAction.new()
	ev.action = "jump"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "jump"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	var peak := y0
	var air := 0
	var landed := -1
	var vy_max := 0.0
	for i in 75:
		await get_tree().physics_frame
		var y: float = player.global_position.y
		if y > peak:
			peak = y
		vy_max = maxf(vy_max, float(player.velocity.y))
		if not player.is_on_floor():
			air += 1
		elif air > 0 and landed < 0:
			landed = i
	print("[JUMP] on_floor_before=%s y0=%.3f peak=%.3f rise=%.3f vy_max=%.2f jump_started=%d airborne_frames=%d landed_at_frame=%d y_end=%.3f on_floor_end=%s" % [
		str(floor0), y0, peak, peak - y0, vy_max, seen[0], air, landed,
		float(player.global_position.y), str(player.is_on_floor())])
	get_tree().quit()


## Lock-on: the crosshair button sends `strafe_target`, which toggles `strafing`. The camera listens
## for that signal and the animation tree reads the flag, so the question is whether the button really
## reaches them in a live scene: strafing must flip, the reticle must appear over the target, and the
## camera must change. A toggle that flips a flag nothing reads is a dead button with extra steps.
## Degrees between where the camera looks and where the foe is: the number lock-on is supposed to move.
func _cam_aim(cam: Node3D, foe: Node3D) -> float:
	if cam == null or foe == null:
		return -1.0
	var fwd: Vector3 = -cam.global_transform.basis.z
	var to: Vector3 = foe.global_position - cam.global_position
	fwd.y = 0.0
	to.y = 0.0
	if fwd.length() < 0.001 or to.length() < 0.001:
		return -1.0
	return rad_to_deg(fwd.normalized().angle_to(to.normalized()))


func _lock_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var foe: Node3D = null
	var best := 1.0e9
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or not b.has_method("hit"):
			continue
		var d := b.global_position.distance_to(player.global_position)
		if d < best:
			best = d
			foe = b
	if foe == null:
		print("[LOCK] no target")
		get_tree().quit()
		return
	var away := player.global_position - foe.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	player.global_position = foe.global_position + away * 3.4
	var face := foe.global_position - player.global_position
	face.y = 0.0
	player.rotation.y = atan2(-face.x, -face.z)
	for i in 20:
		await get_tree().process_frame
	var reticle: Control = player.find_child("ReticleControl", true, false)
	var cam: Node3D = player.find_child("FollowCam", true, false)
	var sys: Node = player.find_child("PlayerTargetingSystem", true, false)
	var cam0: Vector3 = cam.global_position if cam else Vector3.ZERO
	var ang0: float = _cam_aim(cam, foe)
	var st0: bool = bool(player.get("strafing"))
	var ret0: bool = reticle.visible if reticle else false
	var tgt0: Node = reticle.get("target") if reticle else null
	var ev := InputEventAction.new()
	ev.action = "strafe_target"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "strafe_target"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	for i in 30:
		await get_tree().process_frame
	var cam1: Vector3 = cam.global_position if cam else Vector3.ZERO
	var ang1: float = _cam_aim(cam, foe)
	var st1: bool = bool(player.get("strafing"))
	var ret1: bool = reticle.visible if reticle else false
	var tgt1: Node = reticle.get("target") if reticle else null
	print("[LOCK] strafing %s -> %s, reticle %s -> %s, reticle_target %s -> %s, cam_off_aim %.1f -> %.1f deg, cam_moved=%.2f m, gap=%.2f m" % [
		str(st0), str(st1), str(ret0), str(ret1),
		("none" if tgt0 == null else str(tgt0.name)), ("none" if tgt1 == null else str(tgt1.name)),
		ang0, ang1, cam0.distance_to(cam1), player.global_position.distance_to(foe.global_position)])
	get_tree().quit()


## One chest by the road, so the interact button has something to open in this level.
func _place_chest() -> void:
	var fwd: Vector3 = -player.global_transform.basis.z
	var right: Vector3 = player.global_transform.basis.x
	var at: Vector3 = player.global_position + right * 1.9 + fwd * 1.2
	## The lock sits on the chest's own +Z face, so the chest turns to face the hero rather than
	## inheriting his yaw: with his yaw the lock ended up on the side away from him.
	var to_player: Vector3 = player.global_position - at
	var yaw: float = atan2(to_player.x, to_player.z)
	chest = ChestScript.place(self, player, Vector3(at.x, player.global_position.y, at.z), yaw)


## The interact button, end to end: stand in front of the chest, press it, and read whether the chest
## was the thing the sensor found, whether it opened, and whether the potion count moved.
func _chest_test() -> void:
	for i in 60:
		await get_tree().process_frame
	if chest == null:
		print("[CHEST] no chest in the level")
		get_tree().quit()
		return
	var stand: Vector3 = chest.global_position + Vector3(0, 0, 1.2)
	player.global_position = Vector3(stand.x, chest.global_position.y + 0.3, stand.z)
	for i in 20:
		await get_tree().process_frame
	## Which way does the player have to face for the sensor to see the chest? The sensor cast points
	## along +Z local, so this is measured, not assumed.
	var found_yaw := 999.0
	for k in 4:
		var yaw := k * PI * 0.5
		player.rotation.y = yaw
		for i in 18:
			await get_tree().process_frame
		var nm := "none"
		if player.get("interactable") != null:
			nm = str(player.get("interactable").name)
		print("[CHEST] yaw=%.2f sensor=%s" % [yaw, nm])
		if nm != "none" and found_yaw == 999.0:
			found_yaw = yaw
	if found_yaw == 999.0:
		print("[CHEST] the sensor never found the chest from 1.2 m")
		get_tree().quit()
		return
	player.rotation.y = found_yaw
	for i in 18:
		await get_tree().process_frame
	var inv = player.get("inventory_system")
	var before := -1
	if inv != null:
		var arr: Array = inv.get("inventory")
		if not arr.is_empty():
			before = int(arr[0].count)
	## Spend one first: the player starts with 3 of 3, so a refill at full would prove nothing.
	var drink := InputEventAction.new()
	drink.action = "use_item"
	drink.pressed = true
	Input.parse_input_event(drink)
	await get_tree().process_frame
	var drink2 := InputEventAction.new()
	drink2.action = "use_item"
	drink2.pressed = false
	Input.parse_input_event(drink2)
	for i in 50:
		await get_tree().process_frame
	var mid := -1
	if inv != null:
		var arrm: Array = inv.get("inventory")
		if not arrm.is_empty():
			mid = int(arrm[0].count)
	print("[CHEST] after drinking one: potion=%d" % mid)
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "interact"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	for i in 45:
		await get_tree().process_frame
	var after := -1
	if inv != null:
		var arr2: Array = inv.get("inventory")
		if not arr2.is_empty():
			after = int(arr2[0].count)
	print("[CHEST] facing_yaw=%.2f opened=%s potion %d -> %d" % [
		found_yaw, str(chest.get("given")), before, after])
	get_tree().quit()


## A player's own view of the chest: three metres back, facing it, no HUD, so the frame shows the
## object and nothing else. Leaves the scene running for --shot to capture.
func _chest_cam() -> void:
	for i in 40:
		await get_tree().process_frame
	if chest == null:
		print("[CHEST] no chest")
		return
	var away: Vector3 = player.global_position - chest.global_position
	away.y = 0.0
	if away.length() < 0.5:
		away = Vector3(0, 0, 1)
	away = away.normalized()
	## The hero steps out of the shot; the camera is detached from him for this frame only.
	player.global_position = chest.global_position + away.cross(Vector3.UP).normalized() * 2.2
	var cam: Node3D = player.find_child("FollowCam", true, false)
	if cam:
		cam.set_process(false)
		cam.set_physics_process(false)
		var c3d: Camera3D = cam.get("camera_3d")
		if c3d == null:
			var cams: Array = cam.find_children("*", "Camera3D", true, false)
			if cams.size() > 0:
				c3d = cams[0]
		if c3d:
			c3d.global_position = chest.global_position + away * 2.2 + Vector3(0.0, 1.7, 0.0)
			c3d.look_at(chest.global_position + Vector3(0.0, 0.45, 0.0), Vector3.UP)
			c3d.current = true
			print("[CHEST] camera at ", c3d.global_position, " looking at ", chest.global_position)
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n != null and is_instance_valid(n) and n is CanvasItem:
			(n as CanvasItem).visible = false
	for n in get_tree().root.find_children("*", "Control", true, false):
		if n != null and is_instance_valid(n) and n is CanvasItem:
			(n as CanvasItem).visible = false
	print("[CHEST] hud hidden, chest at ", chest.global_position)


## Do the crows hurt the hero? The tower's whole fight is these four units, so a crow that swings and
## deals nothing is the same fault the crows had when they could not be killed - the other way round.
## The hero stands still inside reach, hands off, and the health series is printed.
func _crow_hurt_test() -> void:
	for i in 90:
		await get_tree().process_frame
	var foe: Node3D = null
	var best := 1.0e9
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or not b.has_method("hit"):
			continue
		var d := b.global_position.distance_to(player.global_position)
		if d < best:
			best = d
			foe = b
	if foe == null:
		print("[CROWHURT] no target")
		get_tree().quit()
		return
	var away: Vector3 = player.global_position - foe.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3(0, 0, 1)
	player.global_position = foe.global_position + away * 1.9
	var hs = player.get("health_system")
	var hp0 := int(hs.get("current_health"))
	var series := PackedInt32Array()
	for k in 8:
		for i in 30:
			await get_tree().process_frame
		series.append(int(hs.get("current_health")))
	print("[CROWHURT] foe=%s hp0=%d series=%s" % [str(foe.name), hp0, str(series)])
	get_tree().quit()

## Kill the first wave outright and see whether the second one arrives, and where.
func _wave_test() -> void:
	for i in 90:
		await get_tree().process_frame
	var first := 0
	for u in _army_units:
		if is_instance_valid(u):
			first += 1
	print("[WAVE] wave 1 units=%d" % first)
	for u in _army_units:
		if is_instance_valid(u) and u.get("health_system") != null:
			(u.get("health_system") as Node).call("take_damage", 999)
	for i in 90:
		await get_tree().process_frame
	var alive := 0
	var positions := []
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or not b.has_method("hit"):
			continue
		var hs = b.get("health_system")
		if hs != null and int(hs.get("current_health")) > 0:
			alive += 1
			positions.append(str(b.global_position.round()))
	print("[WAVE] after clearing wave 1: alive=%d wave=%d at %s" % [alive, _wave, str(positions)])
	get_tree().quit()

## Look at the top of the tower from outside and above: whether the roof is a floor the hero could
## stand on is the question that decides how a boss gets up there.
func _roof_shot(path: String) -> void:
	for i in 60:
		await get_tree().process_frame
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(16.0, 34.0, 22.0)
	cam.look_at(Vector3(0.0, 24.0, 0.0), Vector3.UP)
	cam.current = true
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n != null and is_instance_valid(n) and n is CanvasItem:
			(n as CanvasItem).visible = false
	for n in get_tree().root.find_children("*", "Control", true, false):
		if n != null and is_instance_valid(n) and n is CanvasItem:
			(n as CanvasItem).visible = false
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[ROOF] shot ", path)

## The tower's top is a battlemented floor at about 25 m (the AABB tops out at 25.83 with the flagpole).
## A cylinder collider just under it gives the roof something to stand on, and the climb interactable at
## the door is the way up; without both, a boss up there could neither stand nor be reached.
const ROOF_Y := 24.9
const ROOF_R := 5.6
const STAIR_SCRIPT := preload("res://world/tower_stair.gd")

func _build_roof() -> void:
	var roof := StaticBody3D.new()
	roof.name = "RoofFloor"
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = ROOF_R
	sh.height = 0.4
	cs.shape = sh
	roof.add_child(cs)
	add_child(roof)
	roof.global_position = Vector3(0.0, ROOF_Y, 0.0)
	## The climb: a stone block at the door, on the road side, so it reads as something to use.
	var stair: StaticBody3D = STAIR_SCRIPT.new()
	stair.name = "TowerStair"
	var scs := CollisionShape3D.new()
	var ssh := BoxShape3D.new()
	## Tall enough for the hero's own interact cast to hit it: that cast leaves his origin 1 m up and
	## runs 1.5 m forward, so a waist-high block sat under it and the sensor found nothing.
	ssh.size = Vector3(1.8, 2.6, 1.2)
	scs.shape = ssh
	stair.add_child(scs)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.8, 2.6, 1.2)
	mesh.mesh = bm
	mesh.material_override = _mat_tiled(PBR_SET_WALL, 0.075, 0.52, 0.92)
	stair.add_child(mesh)
	add_child(stair)
	stair.global_position = Vector3(0.0, 1.3, 8.6)
	stair.set("player", player)
	## Landed a couple of metres from the warden, not on top of it: arriving inside its capsule would
	## push the hero off the roof on the first frame.
	stair.set("target", Vector3(0.0, ROOF_Y + 0.6, 2.8))
	## The warden: the vanguard, scaled up and given three times its health, standing on the roof where
	## the second wave's noise draws the player up. Its own detect range is short so it waits up there
	## instead of walking off the edge the moment the level loads.
	var boss := CROW_UNITS.spawn(self, 3, Vector3(0.0, ROOF_Y + 0.8, 0.0), 0.0)
	boss.name = "CrowWarden"
	var hs = boss.get("health_system")
	if hs != null:
		hs.set("total_health", 420)
		hs.set("current_health", 420)
	boss.set("detect_range", 6.0)
	boss.set("combat_range", 2.6)
	var body := boss.get_node_or_null("mannyquin") as Node3D
	if body != null:
		body.scale = body.scale * 1.3
	## The stage ends with this fight, so the fight has to end on screen: the card is built here and
	## opened a moment after the warden goes down, long enough for the death animation to play.
	var vcard := CanvasLayer.new()
	vcard.name = "VictoryCard"
	vcard.set_script(load("res://ui/victory_card.gd"))
	add_child(vcard)
	if boss.has_signal("death_started"):
		boss.connect("death_started", func() -> void: _on_warden_down(vcard))
	print("[BOSS] warden on the roof hp=420 at ", boss.global_position)
	_log.append("roof floor r=%.1f y=%.1f, climb block at the door, warden hp=420" % [ROOF_R, ROOF_Y])

## The way up and the fight up there, in one run: stand at the block, press interact, check the hero is
## on the roof, then hit the warden and read its health.
func _boss_test() -> void:
	for i in 80:
		await get_tree().process_frame
	var stair: Node3D = find_child("TowerStair", true, false)
	var boss: Node3D = find_child("CrowWarden", true, false)
	if stair == null or boss == null:
		print("[BOSS] stair=%s boss=%s" % [str(stair != null), str(boss != null)])
		get_tree().quit()
		return
	player.global_position = Vector3(stair.global_position.x, 0.4, stair.global_position.z + 1.3)
	player.rotation.y = 0.0
	for i in 25:
		await get_tree().process_frame
	var seen := "none"
	if player.get("interactable") != null:
		seen = str(player.get("interactable").name)
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "interact"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	for i in 45:
		await get_tree().process_frame
	print("[BOSS] sensor=%s hero at y=%.2f on_floor=%s, warden hp=%d dist=%.2f" % [
		seen, player.global_position.y, str(player.is_on_floor()),
		int((boss.get("health_system")).get("current_health")),
		player.global_position.distance_to(boss.global_position)])
	var hp_before := int((boss.get("health_system")).get("current_health"))
	for k in 3:
		var f0: Vector3 = -player.global_transform.basis.z
		f0.y = 0.0
		if f0.length() > 0.01:
			boss.global_position = player.global_position + f0.normalized() * 1.5
		var at := InputEventAction.new()
		at.action = "use_weapon_light"
		at.pressed = true
		Input.parse_input_event(at)
		await get_tree().process_frame
		var at2 := InputEventAction.new()
		at2.action = "use_weapon_light"
		at2.pressed = false
		Input.parse_input_event(at2)
		for i in 45:
			await get_tree().process_frame
	print("[BOSS] warden hp %d -> %d after 3 swings" % [hp_before, int((boss.get("health_system")).get("current_health"))])
	get_tree().quit()

## The fight as the player sees it: climb up, turn to the warden, take the frame.
func _boss_shot(path: String) -> void:
	for i in 80:
		await get_tree().process_frame
	var stair: Node3D = find_child("TowerStair", true, false)
	var boss: Node3D = find_child("CrowWarden", true, false)
	if stair == null or boss == null:
		print("[BOSS] missing stair or warden")
		return
	player.global_position = Vector3(stair.global_position.x, 0.4, stair.global_position.z + 1.3)
	player.rotation.y = 0.0
	for i in 25:
		await get_tree().process_frame
	print("[PLAY] 4c stair at %s, hero at %s, sensor=%s, floor=%s" % [
		str(stair.global_position.round()), str(player.global_position.round()),
		str(player.get("interactable").name) if player.get("interactable") != null else "none",
		str(player.is_on_floor())])
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "interact"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	for i in 40:
		await get_tree().process_frame
	var face: Vector3 = boss.global_position - player.global_position
	player.rotation.y = atan2(-face.x, -face.z)
	for i in 20:
		await get_tree().process_frame
	if _arg("--hideboss") != "":
		boss.visible = false
		print("[BOSS] warden hidden for this frame")
		for i in 6:
			await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[BOSS] shot %s hero y=%.2f warden dist=%.2f" % [path, player.global_position.y, player.global_position.distance_to(boss.global_position)])

## Every mesh under the warden, and whether it actually has a material. A mesh with none renders in
## Godot's magenta, which is what showed up at its shoulder in the roof frame.
func _mat_scan() -> void:
	for i in 80:
		await get_tree().process_frame
	var boss: Node = find_child("CrowWarden", true, false)
	if boss == null:
		print("[MAT] no warden")
		return
	var stack: Array = [boss]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var ov: Material = mi.material_override
			var surf0: Material = null
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				surf0 = mi.mesh.surface_get_material(0)
			print("[MAT] MESH %s mesh=%s override=%s surface0=%s" % [
				str(boss.get_path_to(mi)), str(mi.mesh.resource_path) if mi.mesh != null else "null",
				ov.resource_path if ov != null else "null", surf0.resource_path if surf0 != null else "null"])
		elif n is Sprite3D:
			var sp := n as Sprite3D
			print("[MAT] SPRITE %s tex=%s" % [str(boss.get_path_to(sp)), str(sp.texture != null)])
		elif n is Label3D:
			print("[MAT] LABEL3D %s" % str(boss.get_path_to(n)))
		elif n is GeometryInstance3D:
			print("[MAT] OTHER %s type=%s" % [str(boss.get_path_to(n)), n.get_class()])
	get_tree().quit()

## What the player gets after the last fight: bring the warden down to one hit, land it, then watch
## the world for three seconds of game time and print everything that changed.
func _warden_death_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var stair: Node3D = find_child("TowerStair", true, false)
	var boss: Node3D = find_child("CrowWarden", true, false)
	if stair == null or boss == null:
		print("[WDEATH] missing stair or warden")
		get_tree().quit()
		return
	player.global_position = Vector3(stair.global_position.x, 0.4, stair.global_position.z + 1.3)
	player.rotation.y = 0.0
	for i in 20:
		await get_tree().process_frame
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "interact"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	for i in 40:
		await get_tree().process_frame
	var hs = boss.get("health_system")
	hs.set("current_health", 20)
	print("[WDEATH] hero y=%.2f on_roof=%s warden hp=%d dist=%.2f" % [
		player.global_position.y, str(player.global_position.y > 20.0),
		int(hs.get("current_health")), player.global_position.distance_to(boss.global_position)])
	var f0: Vector3 = -player.global_transform.basis.z
	f0.y = 0.0
	boss.global_position = player.global_position + f0.normalized() * 1.5
	var at := InputEventAction.new()
	at.action = "use_weapon_light"
	at.pressed = true
	Input.parse_input_event(at)
	await get_tree().process_frame
	var at2 := InputEventAction.new()
	at2.action = "use_weapon_light"
	at2.pressed = false
	Input.parse_input_event(at2)
	for i in 130:
		await get_tree().process_frame
	var alive := is_instance_valid(boss)
	var bar := "n/a"
	var st := -1
	if alive:
		st = int(boss.get("current_state"))
		var b = hs.get("bar")
		if b != null and is_instance_valid(b):
			bar = str(b.visible)
	var cards := 0
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n != null and is_instance_valid(n) and (n as CanvasLayer).visible and (n as CanvasLayer).layer >= 90:
			cards += 1
	var hp_now := -1
	if hs != null and is_instance_valid(hs):
		hp_now = int(hs.get("current_health"))
	print("[WDEATH] after the killing swing: warden_valid=%s state=%d bar_visible=%s hp=%d" % [
		str(alive), st, bar, hp_now])
	print("[WDEATH] scene=%s paused=%s cards_layer>=90=%d hero y=%.2f" % [
		str(get_tree().current_scene.scene_file_path), str(get_tree().paused), cards, player.global_position.y])
	get_tree().quit()

## Killing the warden used to be the end of the content and the end of the feedback: the roof went
## quiet and nothing told the player the stage was over. The card opens after the death animation.
func _on_warden_down(card: Node) -> void:
	print("[VICTORY] warden down, card in 1.6 s")
	await get_tree().create_timer(1.6).timeout
	if card == null or not is_instance_valid(card):
		print("[VICTORY] card gone before it opened")
		return
	card.call("open")
	print("[VICTORY] card open paused=%s" % str(get_tree().paused))

## The end card as the player sees it.
func _victory_shot(path: String) -> void:
	for i in 60:
		await get_tree().process_frame
	var boss: Node3D = find_child("CrowWarden", true, false)
	if boss == null:
		print("[VICTORY] no warden for the shot")
		get_tree().quit()
		return
	player.global_position = Vector3(0.0, ROOF_Y + 0.6, 4.4)
	player.rotation.y = 0.0
	for i in 20:
		await get_tree().process_frame
	var hs = boss.get("health_system")
	if hs != null:
		hs.set("current_health", 1)
	var cam := Camera3D.new()
	add_child(cam)
	cam.global_position = Vector3(0.0, ROOF_Y + 2.4, 7.2)
	cam.look_at(Vector3(0.0, ROOF_Y + 1.2, 0.0), Vector3.UP)
	cam.current = true
	for i in 8:
		await get_tree().process_frame
	boss.call("death")
	var card: Node = find_child("VictoryCard", true, false)
	for i in 120:
		await get_tree().process_frame
		if card != null and is_instance_valid(card) and (card as CanvasLayer).visible:
			break
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[VICTORY] shot %s card_visible=%s paused=%s" % [path,
		str(card != null and is_instance_valid(card) and (card as CanvasLayer).visible),
		str(get_tree().paused)])
	get_tree().quit()

## Does the end card's button actually give the player the stage back?
func _victory_restart_test() -> void:
	if _victory_restart_seen:
		_victory_restart_seen = false
		for i in 40:
			await get_tree().process_frame
		var boss2: Node3D = find_child("CrowWarden", true, false)
		var hp2 := -1
		if boss2 != null:
			var hs2 = boss2.get("health_system")
			if hs2 != null and is_instance_valid(hs2):
				hp2 = int(hs2.get("current_health"))
		print("[VRESTART] fresh scene: paused=%s warden=%s hp=%d hero y=%.2f" % [
			str(get_tree().paused), str(boss2 != null), hp2, player.global_position.y])
		get_tree().quit()
		return
	for i in 60:
		await get_tree().process_frame
	var boss: Node3D = find_child("CrowWarden", true, false)
	var hs = boss.get("health_system")
	hs.set("current_health", 1)
	boss.call("death")
	var card: Node = find_child("VictoryCard", true, false)
	for i in 120:
		await get_tree().process_frame
		if card != null and is_instance_valid(card) and (card as CanvasLayer).visible:
			break
	var btn: Button = card.find_child("Again", true, false)
	print("[VRESTART] card up, button=%s paused=%s" % [str(btn != null), str(get_tree().paused)])
	_victory_restart_seen = true
	btn.emit_signal("pressed")

## What the last fight actually costs the player: stand the hero in the warden's reach, do not swing,
## and log every hit the warden lands with the gap between them, until the hero would die.
func _boss_dps() -> void:
	for i in 60:
		await get_tree().process_frame
	var boss: Node3D = find_child("CrowWarden", true, false)
	if boss == null:
		print("[BDPS] no warden")
		get_tree().quit()
		return
	player.global_position = Vector3(0.0, ROOF_Y + 0.6, 3.0)
	player.rotation.y = 0.0
	var phs = player.get("health_system")
	var max_hp := int(phs.get("total_health"))
	var last_hp := int(phs.get("current_health"))
	print("[BDPS] hero max=%d at start=%d, warden max=%d" % [
		max_hp, last_hp, int((boss.get("health_system")).get("total_health"))])
	## The enemy's spawn grace is 6 s of wall clock, not game time, and a headless run covers 80 s of
	## game time in a few seconds of wall clock. Without this wait the warden never wakes up inside
	## the test window and the fight reads as "it never attacks".
	var wall0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wall0 < 7000:
		await get_tree().process_frame
	var t := 0.0
	var series: Array[int] = []
	var gaps: Array[float] = []
	var last_hit_t := -1.0
	var last_state := -1
	var changes: Array[String] = []
	for i in 2400:
		await get_tree().process_frame
		t += 1.0 / 30.0
		if not is_instance_valid(boss):
			break
		var now := int(phs.get("current_health"))
		if now < last_hp:
			series.append(now)
			if last_hit_t >= 0.0:
				gaps.append(snappedf(t - last_hit_t, 0.01))
			last_hit_t = t
			last_hp = now
		if is_instance_valid(boss):
			var st_now := int(boss.get("current_state"))
			if st_now != last_state:
				changes.append("%.1f:s%d" % [t, st_now])
				last_state = st_now
		if i % 300 == 0 and is_instance_valid(boss):
			print("[BDPS] t=%.1f warden state=%d dist=%.2f hero=%d" % [
				t, int(boss.get("current_state")), player.global_position.distance_to(boss.global_position), now])
		if now <= 0:
			break
	print("[BDPS] attack_len=%.2f cooldown=%.2f dmg_cfg=%.1f" % [
		float(boss.get("_attack_len")), float(boss.get("attack_cooldown")),
		float(load("res://combat/combat_config.gd").ENEMY_DAMAGE)])
	print("[BDPS] state changes=%s" % str(changes))
	print("[BDPS] hits taken=%d series=%s" % [series.size(), str(series)])
	print("[BDPS] gaps between hits=%s" % str(gaps))
	print("[BDPS] hero died after %.2f s of standing in reach" % t if last_hp <= 0 else "[BDPS] hero survived %.2f s" % t)
	get_tree().quit()

## Walk off the roof and see where the hero ends up. The roof platform is a 5.6 m disc on a tower
## whose shell is 16.8 m across, so the edge is a drop into the shell, not onto the ground outside.
func _roof_fall() -> void:
	for i in 60:
		await get_tree().process_frame
	player.global_position = Vector3(4.2, ROOF_Y + 0.7, 0.0)
	player.rotation.y = -PI * 0.5
	for i in 20:
		await get_tree().process_frame
	print("[FALL] start y=%.2f pos=%s on_floor=%s" % [
		player.global_position.y, str(player.global_position), str(player.is_on_floor())])
	var walk := InputEventAction.new()
	walk.action = "move_right"
	walk.pressed = true
	Input.parse_input_event(walk)
	var marks: Array[String] = []
	for i in 240:
		await get_tree().process_frame
		if i % 30 == 0:
			marks.append("%.1fs y=%.2f pos=(%.1f,%.1f)" % [
				i / 30.0, player.global_position.y, player.global_position.x, player.global_position.z])
	var rel := InputEventAction.new()
	rel.action = "move_right"
	rel.pressed = false
	Input.parse_input_event(rel)
	for i in 30:
		await get_tree().process_frame
	print("[FALL] marks=%s" % str(marks))
	var p := player.global_position
	var inside := absf(p.x) < 8.4 and absf(p.z) < 8.0 and p.y < 24.0
	print("[FALL] end y=%.2f pos=%s on_floor=%s inside_tower_shell=%s dead=%s" % [
		p.y, str(p), str(player.is_on_floor()), str(inside), str(player.get("is_dead"))])
	get_tree().quit()

## What the stage costs the GPU per frame. Draw calls and primitives are the same number on a phone as
## on this box; the frame rate here is software GL and means nothing.
func _perf() -> void:
	for i in 90:
		await get_tree().process_frame
	var calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var nodes := int(get_tree().get_node_count())
	var meshes := 0
	var lights := 0
	var shadowed := 0
	for n in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		meshes += 1
	for l in get_tree().root.find_children("*", "Light3D", true, false):
		lights += 1
		if (l as Light3D).shadow_enabled:
			shadowed += 1
	print("[PERF] tower draw_calls=%d objects=%d primitives=%d nodes=%d meshes=%d lights=%d shadowed=%d" % [
		calls, objs, prims, nodes, meshes, lights, shadowed])
	get_tree().quit()

## Random input for two minutes of game time, to find the crashes a hand-written test never asks for:
## swinging at nothing, dying mid-swing, opening the chest while being hit, jumping into the stair.
func _fuzz() -> void:
	var acts := ["move_up", "move_down", "move_left", "move_right", "use_weapon_light",
		"jump", "dodge_dash", "interact", "use_gadget_light", "use_item", "strafe_target"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	var held := ""
	for i in 9000:
		await get_tree().process_frame
		if player == null or not is_instance_valid(player):
			print("[FUZZ] player gone at frame %d" % i)
			break
		if i % 12 == 0:
			if held != "":
				var r := InputEventAction.new()
				r.action = held
				r.pressed = false
				Input.parse_input_event(r)
			held = acts[rng.randi() % acts.size()]
			var p := InputEventAction.new()
			p.action = held
			p.pressed = true
			Input.parse_input_event(p)
		if i % 45 == 0 and is_instance_valid(player):
			player.rotation.y = rng.randf_range(-PI, PI)
		if i % 900 == 0:
			print("[FUZZ] t=%ds nodes=%d orphan=%d mem=%.1fMB objects=%d" % [
				i / 30, int(get_tree().get_node_count()),
				int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
				Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
				int(Performance.get_monitor(Performance.OBJECT_COUNT))])
	print("[FUZZ] hero=%s dead=%s" % [
		str(player.global_position if player != null and is_instance_valid(player) else Vector3.ZERO),
		str(player.get("is_dead") if player != null and is_instance_valid(player) else "gone")])
	get_tree().quit()

## The tower half of the playthrough: clear wave 1, let wave 2 arrive, climb, kill the warden, take the
## end card, then walk back through the gate.
func _playthrough_tower() -> void:
	for i in 60:
		await get_tree().process_frame
	print("[PLAY] 3 tower loaded: wave=%d units=%d hero at %s" % [
		_wave, _army_units.size(), str(player.global_position.round())])
	for u in _army_units:
		if is_instance_valid(u) and u.get("health_system") != null:
			(u.get("health_system") as Node).call("take_damage", 999)
	for i in 120:
		await get_tree().process_frame
	print("[PLAY] 4 wave 1 cleared: wave=%d alive=%d" % [_wave, _army_units.size()])
	## Wave 2 chases the hero down the road; a crow that lands a hit leaves him in HURT and the
	## interact press below is dropped (the player's own _input only acts in FREE). Clear them first.
	for u in _army_units:
		if is_instance_valid(u) and u.get("health_system") != null:
			(u.get("health_system") as Node).call("take_damage", 999)
	for i in 90:
		await get_tree().process_frame
	print("[PLAY] 4b wave 2 cleared, hero hp=%d busy=%s" % [
		int((player.get("health_system") as Node).get("current_health")), str(player.get("busy"))])
	var stair: Node3D = find_child("TowerStair", true, false)
	var boss: Node3D = find_child("CrowWarden", true, false)
	if stair == null or boss == null:
		print("[PLAY] missing stair or warden")
		get_tree().quit()
		return
	player.global_position = Vector3(stair.global_position.x, 0.4, stair.global_position.z + 1.3)
	player.rotation.y = 0.0
	for i in 25:
		await get_tree().process_frame
	print("[PLAY] 4c stair at %s, hero at %s, sensor=%s, floor=%s, dist=%.2f, state=%d busy=%s" % [
		str(stair.global_position.round()), str(player.global_position.round()),
		str(player.get("interactable").name) if player.get("interactable") != null else "none",
		str(player.is_on_floor()), player.global_position.distance_to(stair.global_position),
		int(player.get("current_state")), str(player.get("busy"))])
	## Press it on three separate frames: the sensor's ray is 1.5 m and the hero slides a few
	## centimetres on the step between frames, so one press can land where `interactable` is clear.
	for k in 3:
		var seen: String = str(player.get("interactable").name) if player.get("interactable") != null else "none"
		var ev := InputEventAction.new()
		ev.action = "interact"
		ev.pressed = true
		Input.parse_input_event(ev)
		await get_tree().process_frame
		var ev2 := InputEventAction.new()
		ev2.action = "interact"
		ev2.pressed = false
		Input.parse_input_event(ev2)
		for i in 10:
			await get_tree().process_frame
		print("[PLAY] 4d press %d sensor=%s hero y=%.2f" % [k, seen, player.global_position.y])
		if player.global_position.y > 20.0:
			break
	for i in 45:
		await get_tree().process_frame
	print("[PLAY] 5 climbed: hero y=%.2f on_floor=%s, warden hp=%d dist=%.2f" % [
		player.global_position.y, str(player.is_on_floor()),
		int((boss.get("health_system")).get("current_health")),
		player.global_position.distance_to(boss.global_position)])
	var hs = boss.get("health_system")
	hs.set("current_health", 20)
	var f0: Vector3 = -player.global_transform.basis.z
	f0.y = 0.0
	boss.global_position = player.global_position + f0.normalized() * 1.5
	var at := InputEventAction.new()
	at.action = "use_weapon_light"
	at.pressed = true
	Input.parse_input_event(at)
	await get_tree().process_frame
	var at2 := InputEventAction.new()
	at2.action = "use_weapon_light"
	at2.pressed = false
	Input.parse_input_event(at2)
	for i in 130:
		await get_tree().process_frame
	var card: Node = find_child("VictoryCard", true, false)
	print("[PLAY] 6 warden down: card=%s paused=%s hero y=%.2f" % [
		str(card != null and is_instance_valid(card) and (card as CanvasLayer).visible),
		str(get_tree().paused), player.global_position.y])
	## The end card pauses the tree; the walk back is the stage's own return check at the road's end.
	get_tree().paused = false
	if card != null and is_instance_valid(card):
		(card as CanvasLayer).visible = false
	player.global_position = Vector3(0.0, 0.4, 46.5)
	print("[PLAY] 7 hero on the return road; waiting for the village")

## Does the second wave actually come? `--wavetest` proves it spawns; this stands the hero still after
## wave 1 falls and watches whether the four close the distance and hit him. The enemy's spawn grace is
## 6 s of WALL clock and a headless run covers 20 s of game time in 3 s of wall, so the wait below is
## wall time - without it the four are still inside their grace and nothing moves.
func _wave_engage() -> void:
	for i in 90:
		await get_tree().process_frame
	## The hero has to have taken a step for this to be the situation the game is actually in: he walked
	## up the tower to get here. A creature that spawns while the hero has never moved holds its grace.
	var p0 := player.global_position
	player.set("demo_dir", Vector3(0.0, 0.0, -1.0))
	player.set("demo_speed", 1.6)
	var mf := 0
	while mf < 90 and player.global_position.distance_to(p0) < 1.2:
		await get_tree().process_frame
		mf += 1
	player.set("demo_dir", Vector3.ZERO)
	player.set("demo_speed", 0.0)
	print("[ENGAGE] hero stepped %.2f m, hero_moved=%s" % [
		player.global_position.distance_to(p0), str(player.get("hero_moved"))])
	for u in _army_units:
		if is_instance_valid(u) and u.get("health_system") != null:
			(u.get("health_system") as Node).call("take_damage", 999)
	for i in 60:
		await get_tree().process_frame
	var hs = player.get("health_system")
	print("[ENGAGE] wave=%d units=%d hero hp=%d at %s" % [
		_wave, _army_units.size(), int(hs.get("current_health")), str(player.global_position.round())])
	var wall0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wall0 < 7000:
		await get_tree().process_frame
	for t in 10:
		for i in 60:
			await get_tree().process_frame
		var nearest := 9999.0
		var alive := 0
		for u in _army_units:
			if is_instance_valid(u):
				var uh = u.get("health_system")
				if uh != null and int(uh.get("current_health")) > 0:
					alive += 1
					nearest = minf(nearest, player.global_position.distance_to((u as Node3D).global_position))
		print("[ENGAGE] t=%ds alive=%d nearest=%.2f m hero hp=%d" % [
			(t + 1) * 2, alive, nearest, int(hs.get("current_health"))])
	get_tree().quit()

## Does the warden stay on the roof? It chases the hero with a 6 m detect range and the platform is a
## 5.6 m disc, so a hero standing at the edge can pull it over.
func _boss_edge() -> void:
	for i in 90:
		await get_tree().process_frame
	var boss: Node3D = find_child("CrowWarden", true, false)
	if boss == null:
		print("[EDGE] no warden")
		get_tree().quit()
		return
	var wall0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wall0 < 7000:
		await get_tree().process_frame
	print("[EDGE] start: warden y=%.2f at %s, hero y=%.2f" % [
		boss.global_position.y, str(boss.global_position.round()), player.global_position.y])
	for t in 8:
		## Walk the hero around the rim, which is what pulls the warden outward.
		var ang: float = TAU * float(t) / 8.0
		player.global_position = Vector3(cos(ang) * 5.2, ROOF_Y + 0.7, sin(ang) * 5.2)
		for i in 45:
			await get_tree().process_frame
		print("[EDGE] t=%d warden y=%.2f at %s dist=%.2f" % [
			t, boss.global_position.y, str(boss.global_position.round()),
			player.global_position.distance_to(boss.global_position)])
	get_tree().quit()

## Can the warden be killed by ordinary swings, no health cheat? Twenty-one swings at 20 damage each.
## The warden is kept in front of the hero between swings because a fixed harness cannot chase it.
func _boss_kill() -> void:
	for i in 90:
		await get_tree().process_frame
	var boss: Node3D = find_child("CrowWarden", true, false)
	var stair: Node3D = find_child("TowerStair", true, false)
	if boss == null or stair == null:
		print("[BKILL] missing warden or stair")
		get_tree().quit()
		return
	player.global_position = Vector3(0.0, ROOF_Y + 0.7, 3.0)
	player.rotation.y = 0.0
	var wall0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wall0 < 7000:
		await get_tree().process_frame
	var hs = boss.get("health_system")
	var phs = player.get("health_system")
	var swings := 0
	var t0 := 0.0
	for k in 40:
		if not is_instance_valid(boss):
			break
		if int(hs.get("current_health")) <= 0:
			break
		var f0: Vector3 = -player.global_transform.basis.z
		f0.y = 0.0
		boss.global_position = player.global_position + f0.normalized() * 1.5
		var at := InputEventAction.new()
		at.action = "use_weapon_light"
		at.pressed = true
		Input.parse_input_event(at)
		await get_tree().process_frame
		var at2 := InputEventAction.new()
		at2.action = "use_weapon_light"
		at2.pressed = false
		Input.parse_input_event(at2)
		swings += 1
		for i in 60:
			await get_tree().process_frame
		t0 += 2.0
		if int(phs.get("current_health")) <= 0:
			print("[BKILL] the hero died first at swing %d" % swings)
			break
	var boss_hp := -1
	if is_instance_valid(boss) and hs != null and is_instance_valid(hs):
		boss_hp = int(hs.get("current_health"))
	print("[BKILL] swings=%d boss_hp=%d hero_hp=%d hero_y=%.2f valid=%s" % [
		swings, boss_hp, int(phs.get("current_health")), player.global_position.y, str(is_instance_valid(boss))])
	get_tree().quit()

## The counter-play: hold guard through the warden's swing, then answer with one of ours. This is the
## loop the fight is built around - the same 40 attempts that lose 140 to 36 by pure trading.
func _boss_duel() -> void:
	for i in 90:
		await get_tree().process_frame
	var boss: Node3D = find_child("CrowWarden", true, false)
	if boss == null:
		print("[DUEL] no warden")
		get_tree().quit()
		return
	player.global_position = Vector3(0.0, ROOF_Y + 0.7, 3.0)
	player.rotation.y = 0.0
	var wall0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wall0 < 7000:
		await get_tree().process_frame
	var hs = boss.get("health_system")
	var phs = player.get("health_system")
	var rounds := 0
	for k in 40:
		if not is_instance_valid(boss) or int(hs.get("current_health")) <= 0:
			break
		var f0: Vector3 = -player.global_transform.basis.z
		f0.y = 0.0
		boss.global_position = player.global_position + f0.normalized() * 1.5
		## Guard through its swing (0.9 s of the clip is the strike), then release and answer.
		var g := InputEventAction.new()
		g.action = "use_gadget_light"
		g.pressed = true
		Input.parse_input_event(g)
		for i in 40:
			await get_tree().process_frame
		var g2 := InputEventAction.new()
		g2.action = "use_gadget_light"
		g2.pressed = false
		Input.parse_input_event(g2)
		for i in 6:
			await get_tree().process_frame
		var at := InputEventAction.new()
		at.action = "use_weapon_light"
		at.pressed = true
		Input.parse_input_event(at)
		await get_tree().process_frame
		var at2 := InputEventAction.new()
		at2.action = "use_weapon_light"
		at2.pressed = false
		Input.parse_input_event(at2)
		rounds += 1
		for i in 55:
			await get_tree().process_frame
		if int(phs.get("current_health")) <= 0:
			print("[DUEL] hero died at round %d" % rounds)
			break
	var boss_hp := -1
	if is_instance_valid(boss) and hs != null and is_instance_valid(hs):
		boss_hp = int(hs.get("current_health"))
	print("[DUEL] rounds=%d boss_hp=%d hero_hp=%d valid=%s" % [
		rounds, boss_hp, int(phs.get("current_health")), str(is_instance_valid(boss))])
	get_tree().quit()
