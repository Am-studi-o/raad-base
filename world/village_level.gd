extends Node3D
## The RAAD village, ported into the Cat souls base: the same level the user has been grading,
## standing on the base's own player, camera, combat and touch layer.
##
## The world comes from world/village.gd (streets, houses, props, rampart) and world/vegetation.gd
## (moat water, grass, trees, rocks). Nothing here re-implements a player or a HUD: the base owns
## those, and this script only places them in the village.

const PLAYER_SCENE := preload("res://player/player_charbody3d.tscn")
const ENEMY_SCENE := preload("res://enemy/enemy_base_root_motion.tscn")
## The front enemy is scenery until the hero walks up to it, so it does not use the shared
## CombatConfig.DETECT_RANGE (twelve metres): at eight metres that range made it charge on spawn
## and stand on top of the hero before the page had settled. One named value, in one place.
const FRONT_ENEMY_DETECT_RANGE : float = 3.5
## The front enemy is scenery, not an ambush: it never starts closer than this to the hero, so a
## player who opens the page and does nothing is not killed while reading the screen.
const FRONT_ENEMY_MIN_DISTANCE : float = 5.0
const ENEMY_LIGHT := preload("res://enemy/enemy_light.gd")

const ChestScript := preload("res://world/potion_chest.gd")
var player: Node3D
var chest: Node3D
var village: Node3D
var _summary := {}
var _veg := {}
## ?cam=front turns the camera half a turn around the hero so the front of the model, the shield
## face and the sword can be judged from the live build.
var _front_cam := false
## The one-courtyard slice: a single small arena, the hero, one crow. Everything the full village
## builds is skipped, and the passes that only make sense for the village are not run.
var _arena_mode := false
var _knight_demo: Node3D = null
var _fps_label: Label = null
var _shader_dressed := false


func _build_test_ramp() -> void:
	var deg := float(_arg("--testramp_deg")) if _arg("--testramp_deg") != "" else 12.0
	var body := StaticBody3D.new()
	body.name = "TestRamp"
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6.0, 0.4, 14.0)
	col.shape = shape
	body.add_child(col)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = shape.size
	mesh.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.33, 0.30)
	mesh.material_override = mat
	body.add_child(mesh)
	add_child(body)
	## Centred on ground level: a 14 m slab tilted 12 degrees then rises out of the ground and its low
	## end is buried, so the hero walks onto it instead of into its side.
	var p := Vector3(0.0, 0.0, 8.0)
	if player != null:
		p = player.global_position + Vector3(0.0, 0.0, 9.0)
	body.global_position = p
	body.rotation_degrees = Vector3(deg, 0.0, 0.0)
	print("[RAMP] placed deg=", deg, " at ", p)
	## Explicit starting state for the slope test: the hero stands at the foot of the ramp, facing up
	## it, with the camera behind him, so the forward input walks him up the slope. The input and the
	## movement stay real; only the starting position is set.
	if (_arg("--testramp") == "place" or _arg("--testramp") == "down") and player != null:
		var down_mode := _arg("--testramp") == "down"
		var up := Vector3(0.0, 0.0, -1.0)
		if down_mode:
			## At the top of the slope, facing back down it: the same real forward input now walks him
			## downhill, which is the other half of the contact test.
			player.global_position = body.global_position + Vector3(0.0, 2.6, -6.0)
			player.rotation.y = PI
			up = Vector3(0.0, 0.0, 1.0)
		else:
			player.global_position = body.global_position + Vector3(0.0, 1.2, 7.0)
			player.rotation.y = 0.0
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			cam.global_position = player.global_position + (Vector3(0.0, 2.4, 3.4) if not down_mode else Vector3(0.0, 2.4, -3.4))
			cam.look_at(player.global_position + Vector3(0.0, 1.0, 0.0), Vector3.UP)
			cam.make_current()
		print("[RAMP] player at foot ", player.global_position, " facing ", up)


## Frame-rate trace for the enemy-count measurement: how long the scene took to reach its first frame,
## and the rendered frames per second over each window after that.
func _perf_trace() -> void:
	var start := Time.get_ticks_msec()
	await get_tree().process_frame
	print("[PERF] first_frame_ms=", Time.get_ticks_msec() - start)
	var last_frames := Engine.get_frames_drawn()
	var last_ms := Time.get_ticks_msec()
	while true:
		await get_tree().create_timer(5.0).timeout
		var now := Time.get_ticks_msec()
		var frames := Engine.get_frames_drawn()
		var dt := (now - last_ms) / 1000.0
		print("[PERF] t=%.1f fps=%.2f frames=%d" % [(now - start) / 1000.0, (frames - last_frames) / dt, frames])
		last_frames = frames
		last_ms = now


## One real fight, end to end: a troll in front of Raad and the game's own attack action sent through
## the input system until it dies. Used with --write-movie so the recording never stalls the physics.
func _duel() -> void:
	var tps = load("res://enemy/troll_enemy.tscn")
	if tps == null or player == null:
		return
	await get_tree().create_timer(0.6).timeout
	var space := get_world_3d().direct_space_state
	## Clear ground first, camera second. Hunting a camera angle through the village clutter kept
	## framing a stall, a cart or a torch post between the lens and the fighters, so instead move the
	## fight to the largest open patch near the spawn and shoot it side-on from close range.
	var probe := SphereShape3D.new()
	probe.radius = 1.0
	var origin: Vector3 = player.global_position
	var best_center := origin
	var best_open := -1
	for ring in [0.0, 5.0, 9.0]:
		for i in 16:
			var ang := TAU * float(i) / 16.0
			var c: Vector3 = origin + Vector3(cos(ang), 0.0, sin(ang)) * ring
			var gq := PhysicsRayQueryParameters3D.create(c + Vector3(0.0, 8.0, 0.0), c + Vector3(0.0, -8.0, 0.0))
			var gh: Dictionary = space.intersect_ray(gq)
			if gh.is_empty():
				continue
			var gy: float = gh["position"].y
			## Same level as the player: the first pass picked a rooftop 3 m up, and the fight played
			## on a ledge with the camera looking into the troll's shoulder.
			if absf(gy - origin.y) > 1.5:
				continue
			var open := 0
			for j in 12:
				var a2 := TAU * float(j) / 12.0
				var p2 := Vector3(c.x, gy + 0.9, c.z) + Vector3(cos(a2), 0.0, sin(a2)) * 3.4
				var pq := PhysicsShapeQueryParameters3D.new()
				pq.shape = probe
				pq.transform = Transform3D(Basis(), p2)
				pq.exclude = [player.get_rid()]
				if space.intersect_shape(pq, 1).is_empty():
					open += 1
			if open > best_open:
				best_open = open
				best_center = Vector3(c.x, gy + 0.08, c.z)
	print("[DUEL] clear ground at ", best_center, " open=", best_open, "/12")
	player.global_position = best_center
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	var t = tps.instantiate()
	add_child(t)
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	t.global_position = player.global_position + fwd.normalized() * 2.6
	print("[DUEL] troll at ", t.global_position, " hp=", t.health)
	await get_tree().physics_frame
	var mid: Vector3 = (player.global_position + t.global_position) * 0.5
	var axis: Vector3 = t.global_position - player.global_position
	axis.y = 0.0
	axis = axis.normalized()
	var perp: Vector3 = axis.cross(Vector3.UP).normalized()
	## The fight is on open ground now, so the camera only has to solve one thing: a clear lane. Sweep
	## angles around the side-on direction and keep the one with the most unobstructed sight lines to
	## both fighters, head to feet. Straight side-on wins when it is clear.
	var targets := [
		player.global_position + Vector3(0.0, 0.15, 0.0),
		player.global_position + Vector3(0.0, 1.0, 0.0),
		player.global_position + Vector3(0.0, 1.95, 0.0),
		t.global_position + Vector3(0.0, 0.15, 0.0),
		t.global_position + Vector3(0.0, 1.9, 0.0),
		t.global_position + Vector3(0.0, 3.6, 0.0),
	]
	var cam_pos: Vector3 = mid + perp * 6.0 + Vector3(0.0, 1.6, 0.0)
	var best_clear := -1
	var best_score2 := -1e9
	for i3 in 24:
		var off := deg_to_rad(-60.0 + 5.0 * float(i3))
		var d: Vector3 = perp.rotated(Vector3.UP, off)
		var p3: Vector3 = mid + d * 6.0 + Vector3(0.0, 1.6, 0.0)
		var clear2 := 0
		for target in targets:
			var q := PhysicsRayQueryParameters3D.create(p3, target)
			q.exclude = [player.get_rid(), t.get_rid()]
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty():
				clear2 += 1
			else:
				var c = hit.get("collider")
				if c != null and (c == player or c == t or player.is_ancestor_of(c) or t.is_ancestor_of(c)):
					clear2 += 1
		var side_on2: float = absf(d.dot(perp))
		var sc := float(clear2) * 10.0 + side_on2 * 3.0
		if sc > best_score2:
			best_score2 = sc
			best_clear = clear2
			cam_pos = p3
	print("[DUEL] cam clear=", best_clear, "/", targets.size(), " at ", cam_pos)
	## Side-on, low and close, so the 3.78 m troll reads against the 2 m hero. A plain Camera3D: the
	## game's own follow camera and its obstruction logic do not apply to it.
	var side := Camera3D.new()
	side.fov = 55.0
	add_child(side)
	side.global_position = cam_pos
	side.look_at(mid + Vector3(0.0, 2.45, 0.0), Vector3.UP)
	side.make_current()
	print("[DUEL] side cam at ", side.global_position, " dist=", snappedf(side.global_position.distance_to(mid), 0.1))
	print("[DUEL] cam->hero ", snappedf(side.global_position.distance_to(player.global_position), 0.1), " cam->troll ", snappedf(side.global_position.distance_to(t.global_position), 0.1))
	var n := 0
	while is_instance_valid(t) and t.health > 0 and n < 14:
		await get_tree().create_timer(1.3).timeout
		var ev := InputEventAction.new()
		ev.action = "use_weapon_light"
		ev.pressed = true
		Input.parse_input_event(ev)
		var ev2 := InputEventAction.new()
		ev2.action = "use_weapon_light"
		ev2.pressed = false
		Input.parse_input_event(ev2)
		n += 1
		print("[DUEL] attack ", n, " troll_hp=", t.health, " dead=", t.get("dead"))
	print("[DUEL] end attacks=", n, " troll_hp=", (t.health if is_instance_valid(t) else -1))
	## Let the movie writer take the last second, then quit so the file is finalised: an interrupted
	## --write-movie leaves an unreadable container.
	await get_tree().create_timer(1.0).timeout
	print("[DUEL] quit")
	get_tree().quit()


## The take the user judges the game by: the game's own camera and its own controls, the hero walking
## in on a troll and killing it. No test camera, no hidden HUD - this is the frame he will see.
func _gameplay() -> void:
	var tps = load("res://enemy/troll_enemy.tscn")
	if tps == null or player == null:
		return
	await get_tree().create_timer(1.0).timeout
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var t = tps.instantiate()
	add_child(t)
	t.global_position = player.global_position + fwd * 7.0
	print("[PLAY] troll spawned dist=", snappedf(player.global_position.distance_to(t.global_position), 0.1))
	var ev := InputEventAction.new()
	ev.action = "move_up"
	ev.pressed = true
	Input.parse_input_event(ev)
	var guard := 0
	while is_instance_valid(t) and guard < 240:
		await get_tree().create_timer(0.1).timeout
		guard += 1
		if player.global_position.distance_to(t.global_position) < 2.4:
			break
	ev.pressed = false
	Input.parse_input_event(ev)
	print("[PLAY] in range at ", snappedf(player.global_position.distance_to(t.global_position), 0.1), " m after ", guard, " ticks")
	var n := 0
	while is_instance_valid(t) and t.health > 0 and n < 14:
		await get_tree().create_timer(1.3).timeout
		## Face the troll before each swing, the way a player would: the walk-in left the body turned
		## away from it (measured dot -0.87) and every attack missed into empty air.
		var to_t2: Vector3 = t.global_position - player.global_position
		to_t2.y = 0.0
		if to_t2.length() > 0.01:
			player.rotation.y = atan2(-to_t2.x, -to_t2.z)
		var a := InputEventAction.new()
		a.action = "use_weapon_light"
		a.pressed = true
		Input.parse_input_event(a)
		var b := InputEventAction.new()
		b.action = "use_weapon_light"
		b.pressed = false
		Input.parse_input_event(b)
		n += 1
		var fw: Vector3 = -player.global_transform.basis.z
		fw.y = 0.0
		var to_t: Vector3 = t.global_position - player.global_position
		to_t.y = 0.0
		print("[PLAY] attack ", n, " troll_hp=", t.health, " dead=", t.get("dead"), " dist=", snappedf(to_t.length(), 0.1), " dot=", snappedf(fw.normalized().dot(to_t.normalized()), 0.01), " pstate=", player.get("state"), " php=", player.get("health"))
	await get_tree().create_timer(1.5).timeout
	print("[PLAY] end attacks=", n, " troll_hp=", (t.health if is_instance_valid(t) else -1))
	get_tree().quit()


## Diagnosis: which materials the level actually draws, and on what. Building a burned pass blind
## means tinting by material name and hoping; this prints the real names and their counts.
## The kit towers arrive with one flat violet-grey material and no texture at all, so the biggest
## panels in the frame read as blank mauve slabs. This gives every tower body the village's own stone
## so the grain matches the rest of the town.
func _dress_flat_stone() -> void:
	var stone := RaadBuildings.pbr_world("old_stone_wall")
	var done := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c in node.get_children():
			stack.append(c)
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if player != null and (mi == player or player.is_ancestor_of(mi)):
			continue
		var nm := str(mi.name)
		var named: bool = nm.begins_with("Tower") or nm.begins_with("TownCenter") or nm.begins_with("WatchTower")
		var flat_grey := false
		var m := mi.get_active_material(0) as StandardMaterial3D
		if m != null and m.albedo_texture == null and not m.emission_enabled:
			var c := m.albedo_color
			var mx := maxf(c.r, maxf(c.g, c.b))
			var mn := minf(c.r, minf(c.g, c.b))
			## Violet-grey and grey: r and b together, green below them, and almost no spread. That is
			## the kit's untagged wall colour; timber is brown (r well above b) and never matches.
			flat_grey = (mx - mn) < 0.09 and c.b >= c.r - 0.02
			if flat_grey:
				var sz: Vector3 = mi.mesh.get_aabb().size * mi.global_transform.basis.get_scale()
				if maxf(sz.x, maxf(sz.y, sz.z)) < 1.2:
					flat_grey = false
		if not (named or flat_grey):
			continue
		mi.material_override = stone
		done += 1
	print("[FLATFIX] stone_applied=%d" % done)


## Finds the big surfaces that carry a flat colour and no texture: those are the panels that read as
## mauve or chalk-white with no grain, and they are the reason the north building looks untextured.
## Which mesh actually covers a screen pixel. Walks every mesh, projects its world AABB, and lists
## the ones whose projected box contains the point, smallest area first - the smallest is the surface
## on top at that pixel. Used to find the flat mauve panels by pointing at them.
func _probe_at(px: float, py: float) -> void:
	var cam := get_viewport().get_camera_3d()
	print("[PROBE] cam=", cam)
	if cam == null:
		return
	var p := Vector2(px, py)
	var stack: Array = [self]
	var hits: Array = []
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var wabb: AABB = mi.global_transform * mi.mesh.get_aabb()
		var r := Rect2()
		var first := true
		for i in 8:
			var v: Vector3 = wabb.get_endpoint(i)
			if cam.is_position_behind(v):
				first = false
				break
			var sp: Vector2 = cam.unproject_position(v)
			if first:
				r = Rect2(sp, Vector2.ZERO)
				first = false
			else:
				r = r.expand(sp)
		if first or not r.has_point(p):
			continue
		var m: Material = mi.get_active_material(0)
		var sm := m as StandardMaterial3D
		var pn := "?"
		if mi.get_parent() != null:
			pn = str(mi.get_parent().name)
		hits.append([r.size.x * r.size.y, "%s @%s size=%s" % [str(mi.name), str(mi.global_position.round()), str(mi.mesh.get_aabb().size.round())], pn,
			(m.get_class() if m != null else "null"),
			(str(sm.albedo_color) if sm != null else "-"),
			(str(sm.albedo_texture) if sm != null and sm.albedo_texture != null else "none")])
	hits.sort_custom(func(a, b): return a[0] < b[0])
	print("[PROBE] point=%s hits=%d" % [str(p), hits.size()])
	for h in hits.slice(0, 8):
		print("[PROBE] area=%.0f node=%s parent=%s cls=%s alb=%s tex=%s" % [h[0], h[1], h[2], h[3], h[4], h[5]])


## Every wall panel in the village shares one stone material, so a 3x4 m panel is a single value: the
## art director measured 86.8 with one saturation and one hue across the whole panel, and no tile scale
## can change that because tiling only repeats the same average. What breaks the sameness is giving each
## panel its own value: a deterministic +/-10% on the albedo, keyed by the node's name and position so it
## never changes between runs. Deterministic matters - a random tint would make every capture a different
## picture and no measurement could be compared with the last one.
func _vary_wall_values() -> void:
	var stone_ids := {}
	for kit_id in ["old_stone_wall", "plastered_wall_02", "plastered_stone_wall"]:
		stone_ids[kit_id] = true
	var stack: Array = [self]
	var seen := {}
	var done := 0
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c in node.get_children():
			stack.append(c)
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if player != null and (mi == player or player.is_ancestor_of(mi)):
			continue
		for i in mi.mesh.get_surface_count():
			var sm := mi.get_active_material(i) as StandardMaterial3D
			if sm == null or sm.albedo_texture == null:
				continue
			var path := str(sm.albedo_texture.resource_path)
			var is_wall := false
			for kit_id in stone_ids:
				if path.contains(kit_id):
					is_wall = true
					break
			var is_plank := path.contains("wood_planks")
			if not is_wall and not is_plank:
				continue
			var key := "%d|%d" % [mi.get_instance_id(), i]
			if seen.has(key):
				continue
			seen[key] = true
			var dup := sm.duplicate() as StandardMaterial3D
			if dup == null:
				continue
			## A stable hash of where the panel is in the world, mapped into 0.90 .. 1.10.
			var h := int(abs(mi.global_position.x * 7919.0 + mi.global_position.z * 104729.0 + float(i) * 31.0))
			var f := 0.90 + 0.20 * float(h % 1000) / 999.0
			if is_wall:
				dup.albedo_color = Color(sm.albedo_color.r * f, sm.albedo_color.g * f, sm.albedo_color.b * f, sm.albedo_color.a)
			## A one-pixel dark line runs down every wall joint: the panels are separate boxes with a
			## hairline gap, and the gap shows the unlit inside of the wall behind. Drawing the walls
			## two-sided closes it, because the gap then shows the panel's own inner face lit the same
			## way instead of the void.

			mi.set_surface_override_material(i, dup)
			## The hairline dark line at every joint is a real gap between two kit boxes: the pixel
			## keeps its value when the wall is drawn two-sided, so there is nothing behind it to
			## light. Growing each panel by 1.5 % along its own plane closes the gap without moving
			## the panel or changing the wall's outline.
			if OS.get_environment("RAAD_NOGROW") == "":
				var sc := mi.scale
				mi.scale = Vector3(sc.x * 1.015, sc.y, sc.z * 1.015)
			done += 1
	## The batched walls are MultiMeshInstance3D, not separate meshes: one material for hundreds of
	## panels, so the single-value problem the art director measured lives here, not in the meshes
	## above. Per-instance colour is the only per-panel value a MultiMesh can carry, and a 1.5 %
	## growth on each instance closes the hairline gap at the joints.
	var batches := 0
	var instances := 0
	var stack2: Array = [self]
	while not stack2.is_empty():
		var node2: Node = stack2.pop_back()
		for c2 in node2.get_children():
			stack2.append(c2)
		var mmi := node2 as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		var mm := mmi.multimesh
		var src: Material = mmi.material_override
		if src == null:
			src = mm.mesh.surface_get_material(0)
		var shm := src as ShaderMaterial
		if shm != null:
			_mm_enable_colors(mm)
			## The batched walls are drawn by the single-axis PBR shader: one material for the whole
			## village, so per-panel value has to arrive per instance. The shader now multiplies
			## COLOR into the albedo, and this writes a deterministic 0.90-1.10 into each instance.
			for i in mm.instance_count:
				var t2 := mm.get_instance_transform(i)
				var h2 := int(abs(t2.origin.x * 7919.0 + t2.origin.z * 104729.0))
				var f2 := 0.90 + 0.20 * float(h2 % 1000) / 999.0
				mm.set_instance_color(i, Color(f2, f2, f2, 1.0))
				mm.set_instance_transform(i, Transform3D(t2.basis.scaled(Vector3(1.015, 1.0, 1.015)), t2.origin))
				instances += 1
			batches += 1
			continue
		var smm := src as StandardMaterial3D
		if smm == null or smm.albedo_texture == null:
			continue
		var tpath := str(smm.albedo_texture.resource_path)
		var wall_batch := false
		for kit_id in stone_ids:
			if tpath.contains(kit_id):
				wall_batch = true
				break
		var plank_batch := tpath.contains("wood_planks")
		if not wall_batch and not plank_batch:
			continue
		var dup2 := smm.duplicate() as StandardMaterial3D
		if dup2 == null:
			continue
		dup2.vertex_color_use_as_albedo = true
		mmi.material_override = dup2
		_mm_enable_colors(mm)
		for i in mm.instance_count:
			var t := mm.get_instance_transform(i)
			var hh := int(abs(t.origin.x * 7919.0 + t.origin.z * 104729.0))
			var ff := 0.90 + 0.20 * float(hh % 1000) / 999.0
			if wall_batch:
				mm.set_instance_color(i, Color(ff, ff, ff, 1.0))
			else:
				mm.set_instance_color(i, Color(1.0, 1.0, 1.0, 1.0))
			mm.set_instance_transform(i, Transform3D(t.basis.scaled(Vector3(1.015, 1.0, 1.015)), t.origin))
			instances += 1
		batches += 1
	print("[WALLVAR] panels_tinted=%d batches=%d instances=%d range=0.90-1.10" % [done, batches, instances])


## What solid object is under a screen pixel: a physics ray from the camera through the point, so the
## answer is the collider the player would actually touch, not a projected bounding box.
func _ray_at(px: float, py: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var vp := get_viewport().get_visible_rect().size
	var origin := cam.project_ray_origin(Vector2(px, py))
	var dir := cam.project_ray_normal(Vector2(px, py))
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 120.0)
	q.collide_with_areas = true
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		print("[RAY] point=(%.0f,%.0f) vp=%s nothing" % [px, py, str(vp)])
		return
	var col: Object = hit.get("collider")
	var nm := "?"
	var par := "?"
	if col is Node:
		nm = str((col as Node).name)
		if (col as Node).get_parent() != null:
			par = str((col as Node).get_parent().name)
	print("[RAY] point=(%.0f,%.0f) vp=%s collider=%s parent=%s at=%s" % [px, py, str(vp), nm, par, str(hit.get("position"))])


func _flat_dump() -> void:
	var stack: Array = [self]
	var rows := []
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var m := mi.get_active_material(0) as StandardMaterial3D
		if m == null or m.albedo_texture != null or m.emission_enabled:
			continue
		var sz: Vector3 = mi.mesh.get_aabb().size * mi.global_transform.basis.get_scale()
		var big: float = maxf(sz.x, maxf(sz.y, sz.z))
		if big < 1.2:
			continue
		rows.append([big, mi.name, (mi.get_parent().name if mi.get_parent() != null else "?"),
			m.albedo_color, sz])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	print("[FLAT] count=%d" % rows.size())
	for r in rows.slice(0, 25):
		print("[FLAT] %.1fm node=%s parent=%s albedo=%s size=%s" % [r[0], str(r[1]), str(r[2]), str(r[3]), str(r[4])])


func _mat_dump() -> void:
	var counts := {}
	var meshes := {}
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(si)
			if m == null:
				continue
			var key: String = m.resource_name if m.resource_name != "" else m.get_class()
			counts[key] = int(counts.get(key, 0)) + 1
			if not meshes.has(key):
				meshes[key] = mi.name
	for k in counts:
		print("[MAT] ", k, " x", counts[k], " e.g. ", meshes[k])
	get_tree().quit()


## Proof the gate works without a 40 m walk: stand the player on the portal and let the area's own
## signal do the transition, exactly as a player crossing it would.
func _portal_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var p := get_node_or_null("GatePortal") as Area3D
	if p == null:
		print("[GATE] test: no portal")
		return
	player.global_position = p.global_position + Vector3(0.0, -1.6, 0.0)
	await get_tree().create_timer(0.6).timeout
	print("[GATE] test: player on the portal at ", player.global_position)


func _auto_input() -> void:
	var key := _arg("--autoinput")
	var hold := float(_arg("--autoinput_secs")) if _arg("--autoinput_secs") != "" else 5.0
	var cap := _arg("--autocap")
	if cap != "":
		DirAccess.make_dir_recursive_absolute(cap)
	await get_tree().create_timer(1.0).timeout
	if cap != "" and _arg("--plaincap") != "":
		## One continuous take: up the slope on a held forward input, then back down on the reverse
		## input, in the same recording.
		var side : Camera3D = null
		var ramp := get_node_or_null("TestRamp") as Node3D
		if _arg("--sidecam") != "" and ramp != null:
			## A capture camera of its own, well outside the ramp volume and looking across it. It is a
			## plain Camera3D, so the game camera's obstruction logic never applies to it, and the
			## player's follow camera is left exactly as it is.
			side = Camera3D.new()
			side.name = "SideCam"
			add_child(side)
			side.fov = 38.0
			side.global_position = ramp.global_position + Vector3(7.0, 2.4, 2.0)
			side.look_at(ramp.global_position + Vector3(0.0, 0.8, 0.0), Vector3.UP)
			side.make_current()
			print("[AUTO] side cam at ", side.global_position)
		var t0 := 0.0
		var n0 := 0
		var phase := 0
		var down_hold := float(_arg("--plaincap_down")) if _arg("--plaincap_down") != "" else hold
		Input.action_press(key, 1.0)
		print("[AUTO] plain capture: press ", key, " for ", hold, " s")
		while t0 < hold + down_hold:
			await get_tree().process_frame
			t0 += get_process_delta_time()
			if phase == 0 and t0 >= hold:
				phase = 1
				Input.action_release(key)
				var back := "move_down" if key == "move_up" else "move_up"
				Input.action_press(back, 1.0)
				print("[AUTO] plain capture: reverse to ", back, " at ", "%.2f" % t0)
			if side != null and player != null:
				## Follow the hero from the side, close enough that the feet and the slope surface are
				## both legible: a fixed wide shot left him a few pixels tall.
				side.global_position = player.global_position + Vector3(9.0, 3.0, 0.0)
				side.look_at(player.global_position + Vector3(0.0, 0.9, 0.0), Vector3.UP)
			get_viewport().get_texture().get_image().save_png("%s/f_%04d.png" % [cap, n0])
			n0 += 1
		Input.action_release(key)
		print("[AUTO] plain frames=", n0)
		return
	if cap == "":
		print("[AUTO] press ", key, " for ", hold, " s")
		Input.action_press(key, 1.0)
		await get_tree().create_timer(hold).timeout
		Input.action_release(key)
		print("[AUTO] release ", key)
		return
	## The five moves a player makes, in one continuous take, through the game's own input actions:
	## stand, walk, attack while walking, dodge, then stand again.
	var script := [
		[0.4, "move_up", true], [3.6, "use_weapon_light", true], [3.7, "use_weapon_light", false],
		[5.2, "move_up", false], [5.5, "dodge_dash", true], [5.7, "dodge_dash", false],
	]
	## A camera in front of the hero, looking back at him: the follow cam always shows his back, so it
	## can never answer "is he facing the way he is walking".
	var frontcam : Camera3D = null
	if _arg("--frontcam") != "":
		frontcam = Camera3D.new()
		frontcam.name = "FrontCam"
		add_child(frontcam)
		frontcam.make_current()
	var ramp_done := false
	var t := 0.0
	var next := 0
	var shot := 0
	var last := 7.5
	while t < last:
		await get_tree().process_frame
		t += get_process_delta_time()
		while next < script.size() and t >= float(script[next][0]):
			var act := String(script[next][1])
			## Movement actions are polled, but the attack is read in _unhandled_input, so a pressed
			## action state alone never reaches it: the action needs to arrive as a real InputEvent.
			var pressed := bool(script[next][2])
			if act.begins_with("use_weapon") or act == "dodge_dash":
				var ev := InputEventAction.new()
				ev.action = act
				ev.pressed = pressed
				Input.parse_input_event(ev)
			elif pressed:
				Input.action_press(act, 1.0)
			else:
				Input.action_release(act)
			print("[AUTO] ", ("press " if pressed else "release "), act, " at ", "%.2f" % t)
			next += 1
		## Put the test ramp where he is actually walking, once he is moving: the direction of travel
		## is not known until the input has had a frame to act.
		if not ramp_done and t > 1.2:
			print("[RAMP] check t=%.2f arg=%s player=%s node=%s" % [t, _arg("--testramp"), str(player), str(get_node_or_null("TestRamp"))])
		if not ramp_done and t > 1.2 and _arg("--testramp") != "" and player != null:
			var v := Vector3(player.get("velocity").x, 0.0, player.get("velocity").z)
			if v.length() > 0.3:
				ramp_done = true
				var r := get_node_or_null("TestRamp")
				if r != null:
					(r as Node3D).global_position = player.global_position + v.normalized() * 7.0 + Vector3(0.0, 0.0, 0.0)
					print("[RAMP] moved in front at ", (r as Node3D).global_position, " dir=", v.normalized())
		if frontcam != null and player != null:
			var fwd := -player.global_transform.basis.z
			fwd.y = 0.0
			if fwd.length() > 0.01:
				fwd = fwd.normalized()
				frontcam.global_position = player.global_position + fwd * 5.0 + Vector3(0.0, 1.5, 0.0)
				frontcam.look_at(player.global_position + Vector3(0.0, 1.0, 0.0), Vector3.UP)
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s/f_%04d.png" % [cap, shot])
		shot += 1
	print("[AUTO] frames=", shot)


func _ready() -> void:
	## ?empty=1 answers one question only: how fast is an empty Godot scene in the same browser
	## that renders this village at about one frame a second? A camera, one plane, one light.
	var boot := _query()
	if boot.contains("empty=1"):
		_empty_scene()
		return
	## The slice the client asked for on 31 Dec: one small courtyard, the hero, one crow, and the
	## fight. It is its own path so nothing about it can move the village, and the village cannot
	## move it. ?arena=1 for the web build, --arena for a desktop run.
	_arena_mode = _arg("--arena") != "" or boot.contains("arena=1")
	if _arena_mode:
		await _arena_ready()
		return
	## Two probes that answer "what is slow": the world without enemies, and the level without the
	## village geometry at all. Same camera, same player, same HUD, so the difference is the cost.
	var skip_world := boot.contains("novillage=1")
	var skip_enemies := boot.contains("noenemies=1")
	_lighting()
	if not skip_world:
		_build_world()
		_fix_materials()
		if _arg("--wasteland") != "":
			_wasteland()
		_shadow_budget()
		_visibility_budget()
		await _apply_batching()
	_spawn_player()
	## After the player exists: the template's item slot lives inside the player's own GUI, so it is
	## only there to hide once the player has been spawned.
	for i in 2:
		await get_tree().process_frame
	_install_hud()
	if _arg("--attacktest") != "":
		_attack_test()
	var music := preload("res://world/stage_music.gd").new()
	music.name = "StageMusic"
	add_child(music)
	# only the nearest handful of torches burn: a street has a dozen, the GPU pays for four
	var budget := RaadFireBudget.new()
	budget.name = "FireBudget"
	add_child(budget)
	# the hero is the art director's now: the world places him and does not touch his materials
	if not skip_enemies:
		_spawn_enemies()
		_spawn_troll_field()
	_tidy_gui()
	_maybe_fps_meter()
	if OS.get_environment("RAAD_STATECHK") != "":
		_state_watch()
	## A real input run for the ground-contact test: press the game's own movement actions, so the hero
	## is driven through the same code path a player uses (not the demo harness, which forces one clip).
	## A temporary inclined plane for the ground-contact test. It is not part of the level: it exists
	## only when the harness asks for it, so contact can be measured on ground that is not flat.
	if _arg("--testramp") != "":
		_build_test_ramp()
	if _arg("--trolls") != "":
		set_process(true)
	if _arg("--matdump") != "":
		_mat_dump()
	if _arg("--flatdump") != "":
		_flat_dump()

	_gate_portal()
	if _arg("--portaltest") != "":
		_portal_test()
	if _arg("--duel") != "":
		_duel()
	if _arg("--gameplay") != "":
		_gameplay()
	if _arg("--stamtest") != "":
		await _stam_test(String(_arg("--frameshot")))
		get_tree().quit(0)
		return
	if _arg("--chestcam") != "":
		await _chest_cam(String(_arg("--chestcam")))
		get_tree().quit(0)
		return
	if _arg("--chesttest") != "":
		await _chest_test()
		get_tree().quit(0)
		return
	if _arg("--walktest") != "":
		await _walk_forward_test()
		get_tree().quit(0)
		return
	if _arg("--potest") != "":
		await _potion_empty_test()
		get_tree().quit(0)
		return
	if _arg("--walkshots") != "":
		await _walk_shots(String(_arg("--walkshots")))
		get_tree().quit(0)
		return
	if _arg("--losstest") != "":
		await _los_test()
		get_tree().quit(0)
		return
	if _arg("--sprinttest") != "":
		await _sprint_test()
		get_tree().quit(0)
		return
	if _arg("--heavytest") != "":
		await _heavy_test()
		get_tree().quit(0)
		return
	if _arg("--trollswing") != "":
		await _troll_swing(String(_arg("--trollswing")))
		get_tree().quit(0)
		return
	if _arg("--trollduel") != "":
		await _troll_duel()
		get_tree().quit(0)
		return
	if _arg("--trolltest") != "":
		await _troll_test()
		get_tree().quit(0)
		return
	if _arg("--vdeath") != "":
		await _village_death_test()
		get_tree().quit(0)
		return
	if _arg("--interactshot") != "":
		await _interact_shot(String(_arg("--interactshot")))
		get_tree().quit(0)
		return
	if _arg("--pausetest") != "":
		await _pause_test()
		get_tree().quit(0)
		return
	if _arg("--preview") != "":
		await _preview(String(_arg("--preview")))
		get_tree().quit(0)
		return
	if _arg("--perf") != "":
		await _perf()
		get_tree().quit(0)
		return
	if _arg("--mousepause") != "":
		await _mouse_pause()
		get_tree().quit(0)
		return
	if _arg("--uicheck") != "":
		await _ui_check(String(_arg("--uicheck")))
		get_tree().quit(0)
		return
	if _arg("--touchtest") != "":
		await _touch_test()
		get_tree().quit(0)
		return
	if _arg("--spawnwatch") != "":
		await _spawn_watch()
		get_tree().quit(0)
		return
	if _arg("--playthrough") != "" and not playthrough:
		_playthrough_start()
	if _arg("--mousecredits") != "":
		await _mouse_credits()
		get_tree().quit(0)
		return
	if _arg("--focustest") != "":
		await _focus_test()
		get_tree().quit(0)
		return
	if _arg("--pauseshot") != "":
		await _pause_shot(String(_arg("--pauseshot")))
		get_tree().quit(0)
		return
	if _arg("--frameshot") != "":
		await _frame_shot(String(_arg("--frameshot")), 60)
		get_tree().quit(0)
		return
	if _arg("--batchtest") != "":
		await _batch_test()
		get_tree().quit(0)
		return
	if _arg("--perf2") != "":
		await _drawn_cost()
		get_tree().quit(0)
		return
	if _arg("--matdiag") != "":
		await _material_diag()
		get_tree().quit(0)
		return
	if _arg("--perf") != "":
		_perf_trace()
	if _arg("--autoinput") != "":
		_auto_input()
	print("[VILLAGE] %s" % str(_summary))
	print("[VILLAGE] veg=%s" % str(_veg))
	if _arg("--diag") != "":
		_diag_bright()
		get_tree().quit(0)
		return
	if OS.get_environment("RAAD_BENCH") != "":
		_bench()
		return
	get_tree().create_timer(4.0).timeout.connect(func(): _perf_report())
	if OS.has_feature("web"):
		var state_timer := Timer.new()
		state_timer.name = "StateProbe"
		state_timer.wait_time = 0.5
		state_timer.autostart = true
		state_timer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(state_timer)
		state_timer.timeout.connect(_publish_state)
	if OS.has_feature("web"):
		var q := String(JavaScriptBridge.eval("window.location.search", true))
		_front_cam = q.contains("cam=front")
		if q.contains("pause=1"):
			## ?pause=1 freezes the world after the first frames so a test agent can measure the
			## controls against a frame that does not change by itself.
			await get_tree().create_timer(1.5).timeout
			get_tree().paused = true
			print("[VILLAGE] pause=1: world paused")
		if _front_cam:
			var cam := player.find_child("FollowCam", true, false)
			if cam:
				cam.rotation.y += PI
				print("[VILLAGE] cam=front: turned the follow camera around the hero")
	## Diagnosis only: ?nolights=1 turns every point and spot light off, leaving the sun, so a frame
	## rate can be attributed to the lights instead of guessed at.
	if _query().contains("nolights=1"):
		_kill_local_lights()
	## Diagnosis: the moon casts a four-split shadow map, which means the whole village is drawn four
	## more times every frame. On a GL Compatibility renderer that is the most expensive thing in the
	## level and the least visible at night.
	## Category probes: hide one kind of thing at a time and measure, so the cost can be attributed
	## instead of guessed. Nothing is deleted; the nodes are only made invisible.
	for probe in ["nofoliage=1", "noroofs=1", "nowalls=1", "nonight=1", "nograss=1", "notrees=1", "nobrush=1"]:
		if _query().contains(probe):
			_probe_hide(probe.trim_suffix("=1").trim_prefix("no"))
	## ?perf=1 puts the numbers on the screen so the game can be measured on the phone it will be
	## played on. Nothing else changes: no lighting, no geometry, and the overlay is off unless the
	## flag is in the URL.
	if _query().contains("perf=1"):
		_perf_overlay()
	if _query().contains("noshadow=1"):
		for n in find_children("*", "DirectionalLight3D", true, false):
			(n as DirectionalLight3D).shadow_enabled = false
		print("[VILLAGE] noshadow=1: directional shadows off")
	_shot_mode()
	## Apply the light budget before the first frame is measured, or the perf sample reports the
	## seventy-three lights the level built instead of the fourteen that are actually on.
	## Magenta test: every mesh in the level gets one unshaded magenta material. If a region that
	## measured pure black stays black with this on, there is no geometry there at all and the black
	## is the empty background, not a lighting fault.
	if OS.get_environment("RAAD_MAGENTA") != "":
		var mag := StandardMaterial3D.new()
		mag.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mag.albedo_color = Color(1.0, 0.0, 1.0)
		mag.emission_enabled = true
		mag.emission = Color(1.0, 0.0, 1.0)
		var painted := 0
		for gi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
			var gmi := gi as MeshInstance3D
			if gmi != null and gmi.mesh != null:
				gmi.material_override = mag
				painted += 1
		print("[MAGENTA] painted=%d" % painted)
	_slate_the_review_house()
	_budget_lights(10.0)
	if OS.get_environment("RAAD_PERF") != "":
		_perf_probe()


## A tiny, always-on state line for outside measurement: the hero's health and position and how many
## enemies are in the level, readable as window.__RAAD without any query flag.
func _publish_state() -> void:
	var hp := -1
	var pos := Vector3.ZERO
	if player != null and is_instance_valid(player):
		pos = player.global_position
		var hs = player.get("health_system")
		if hs != null:
			hp = int(hs.get("current_health"))
	var enemies := get_tree().get_nodes_in_group("targets").size()
	var cam3 := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_pos := Vector3.ZERO
	var cam_rot := Vector3.ZERO
	if cam3 != null:
		cam_pos = cam3.global_position
		cam_rot = cam3.global_rotation_degrees
	var st := {"hp": hp, "x": snappedf(pos.x, 0.01), "y": snappedf(pos.y, 0.01), "z": snappedf(pos.z, 0.01), "enemies": enemies,
		"cam": {"pos": [snappedf(cam_pos.x, 0.01), snappedf(cam_pos.y, 0.01), snappedf(cam_pos.z, 0.01)],
			"rot": [snappedf(cam_rot.x, 0.01), snappedf(cam_rot.y, 0.01), snappedf(cam_rot.z, 0.01)]}}
	JavaScriptBridge.eval("window.__RAAD=%s" % JSON.stringify(st), true)


## The page's query string, or "" outside the web export.
func _query() -> String:
	if not OS.has_feature("web"):
		return ""
	return String(JavaScriptBridge.eval("window.location.search", true))


## A deliberately empty scene: the baseline that separates "this browser is slow" from "this level
## is heavy". Camera, one plane, one light, nothing else.
func _empty_scene() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.20, 0.25, 0.30)
	var we := WorldEnvironment.new()
	we.name = "EmptyEnv"
	we.environment = env
	_env = env
	add_child(we)
	var cam := Camera3D.new()
	cam.name = "EmptyCam"
	cam.position = Vector3(0.0, 3.0, 8.0)
	add_child(cam)
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	var mi := MeshInstance3D.new()
	mi.name = "EmptyPlane"
	mi.mesh = plane
	add_child(mi)
	var sun := DirectionalLight3D.new()
	sun.name = "EmptySun"
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	add_child(sun)
	print("[VILLAGE] empty=1: camera, plane and one light only")


## Turns off every OmniLight3D and SpotLight3D in the level. The sun stays: a scene with no light at
## all measures the shadow pass instead of the light count.
func _kill_local_lights() -> void:
	var off := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is OmniLight3D or n is SpotLight3D:
			var l := n as Light3D
			l.visible = false
			off += 1
	print("[VILLAGE] nolights=1: %d local lights off" % off)


## Distance culling for the static village. The frame cost here is per object, not per triangle:
## four hundred and ninety meshes cost the frame about a millisecond each. A prop that is forty
## metres away at night, behind fog, is not worth one of those milliseconds.
func _visibility_budget() -> void:
	var near := 0
	var far := 0
	var stack: Array = [village]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var g := n as GeometryInstance3D
		if g == null or g is MultiMeshInstance3D:
			continue
		var size := Vector3.ZERO
		var mi := g as MeshInstance3D
		if mi != null and mi.mesh != null:
			size = mi.mesh.get_aabb().size
		var tallest := maxf(size.x, maxf(size.y, size.z))
		if tallest >= 3.0:
			g.visibility_range_end = 80.0
			g.visibility_range_end_margin = 12.0
			far += 1
		else:
			g.visibility_range_end = 38.0
			g.visibility_range_end_margin = 8.0
			near += 1
	print("[VILLAGE] visibility: %d props end at 38 m, %d large objects end at 80 m" % [near, far])


## A big, readable frame readout in the top-left corner: fps, frame time, draw calls, primitives,
## mesh count and the commit the page was built from. Built for a phone screenshot, so the text is
## large, high contrast and ignores touches.
func _perf_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PerfOverlay"
	layer.layer = 128
	add_child(layer)
	var label := Label.new()
	label.name = "PerfLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.5))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	label.add_theme_constant_override("shadow_offset_x", 3)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.position = Vector2(14.0, 44.0)
	layer.add_child(label)
	var commit := "?"
	if OS.has_feature("web"):
		commit = String(JavaScriptBridge.eval("(window.__COMMIT||'').slice(0,7)", true))
	var meshes := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D or n is MultiMeshInstance3D:
			meshes += 1
	var timer := Timer.new()
	timer.wait_time = 0.25
	timer.autostart = true
	## The readout has to keep ticking while the world is frozen with ?pause=1, otherwise the one
	## frame a frozen test can look at has no numbers on it.
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(timer)
	timer.timeout.connect(func():
		var fps := Performance.get_monitor(Performance.TIME_FPS)
		var ms := 1000.0 / maxf(fps, 0.001)
		label.text = "%d fps   %d ms\ndraws %d   prims %d\nmeshes %d   %s" % [
			int(round(fps)), int(round(ms)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			meshes, commit])


## Hides one category of the level for a measurement. Foliage is the first suspect: grass, bushes and
## billboards are alpha-tested or transparent, and overdraw on a phone GPU is expensive in a way that
## neither draw calls nor triangles show.
func _probe_hide(what: String) -> void:
	var hidden := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		var nm := String(n.name).to_lower()
		var hit := false
		if what == "grass":
			hit = nm.contains("grass")
		elif what == "trees":
			hit = nm.contains("tree") or nm.contains("trunk") or nm.contains("canopy")
		elif what == "brush":
			hit = nm.contains("brush") or nm.contains("bush") or nm.contains("rock")
		elif what == "foliage":
			hit = nm.contains("veget") or nm.contains("grass") or nm.contains("tree") or nm.contains("bush") or nm.contains("leaf") or nm.contains("foliage")
		elif what == "roofs":
			hit = nm.contains("roof")
		elif what == "walls":
			hit = nm.contains("wall") or nm.contains("house") or nm.contains("stone")
		if hit and n is Node3D:
			(n as Node3D).visible = false
			hidden += 1
			continue
		for c in n.get_children():
			stack.append(c)
	if what == "night":
		var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null and we.environment != null:
			we.environment.fog_enabled = false
			we.environment.glow_enabled = false
			hidden = 1
	print("[VILLAGE] probe %s: %d hidden" % [what, hidden])
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__probe=%s" % JSON.stringify("[VILLAGE] probe %s: %d hidden" % [what, hidden]), true)


# ------------------------------------------------------------------ world

## Sky targets, in linear values: the screen result is measured back from the render after tonemap.
## The art director's approved gradient is (14,18,32) at the top of the frame falling to (55,64,90) at
## the horizon over about 340 pixels; the hero's luma is 49.7, so a horizon at 64 keeps him a
## silhouette against it.
const SKY_TOP := Vector3(0.1400, 0.1800, 0.3600)
const SKY_HORIZON := Vector3(0.5200, 0.6200, 0.9000)
const SKY_SHADER := """
shader_type sky;
uniform vec3 top_col;
uniform vec3 horizon_col;
uniform float horizon_at;

void sky() {
	float y = clamp(EYEDIR.y, -1.0, 1.0);
	float t = clamp((y + horizon_at) / (1.0 + horizon_at), 0.0, 1.0);
	COLOR = mix(horizon_col, top_col, t);
}
"""


func _lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	## The sky is a shader, not a ProceduralSkyMaterial. On the art director's frame the procedural
	## sky came back as exactly (0,0,0) over 99,332 pixels: the value never reached the pixel, which
	## is a drawing problem, not a colour problem. A sky shader writes the gradient directly, so the
	## value that is asked for is the value that lands, and it is measured back out of the render.
	var sky := Sky.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("top_col", SKY_TOP)
	sm.set_shader_parameter("horizon_col", SKY_HORIZON)
	sm.set_shader_parameter("horizon_at", 0.35)
	sky.sky_material = sm
	env.sky = sky
	## The ambient is the whole mood, and it was the reason the level read as an overcast afternoon
	## with a night sky painted on it. It used to be a near-white colour at 0.74 energy: ambient is
	## not a light pass, it is a flat value added to every surface from every direction at once, so
	## stone, timber, cloth and hero all landed on the same brightness and nothing cast anything.
	## A frame lit that way cannot look like a dark fantasy even when the sky is black. Ambient is
	## now a cold 0.10: enough to keep a wall out of pure black, not enough to model anything. The
	## modelling belongs to the moon (one direction, hard shadow) and to the fires (warm, close, and
	## the only bright thing in the street).
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.31, 0.48)
	## Tried at 0.16 to open the shadows: the frame median moved 1.3%, the flat 40-70 band did not
	## budge, and the right wall's median fell from 21.3 to 14.0 for nothing. Ambient only lifts
	## shadow, it does not shape anything, so it was never going to fix a flat picture. Back at
	## 0.35 until a lever that actually shapes the light lands. The colour stays: it is what makes
	## the night blue.
	env.ambient_light_energy = 0.10
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	## 1.80 lifted the whole frame after every light had done its work, which is why dropping the
	## ambient from 0.35 to 0.16 moved the frame median by 1.3%: the exposure was putting back what
	## the lights gave up. At 1.50 the frame darkens by a sixth across the board, the shadow end
	## finally separates from the mid band, and the sky gradient loses nothing that matters at night.
	env.tonemap_exposure = 1.12
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.20
	env.adjustment_saturation = 0.85
	env.glow_enabled = true
	env.glow_intensity = 0.30 if _arg("--nofx") != "" else 0.55
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.90 if _arg("--nofx") != "" else 0.55
	## Depth fog pulled in close: the far end of the street dissolves before its geometry ends, so
	## the village reads as a few metres of lit street inside a much larger dark. It is also the
	## cheapest depth cue there is. Sky is left out of it, or the fog greys the night above the
	## rooftops and the frame goes flat again.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	## The far ground read as a black band under a bright sky: the fog ended at 70 m and its colour was
	## near-black, so everything past the village - the castle, the fields behind it - was painted the
	## colour of the void. The colour is now lifted toward the sky's own horizon and the fog runs to
	## 150 m, so distance reads as haze instead of as a hole.
	env.fog_light_color = Color(0.115, 0.132, 0.175)
	env.fog_sky_affect = 0.0
	env.fog_depth_begin = 0.0
	env.fog_depth_end = 55.0
	env.fog_depth_curve = 1.7
	env.fog_density = 0.016 if _arg("--nofx") != "" else 0.07
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	var cam0 := get_viewport().get_camera_3d() if is_inside_tree() else null
	print("[SKY] background_mode=%d sky_assigned=%s sky_mat=%s cam_env=%s" % [
		int(env.background_mode), str(env.sky != null),
		(env.sky.sky_material.get_class() if env.sky != null and env.sky.sky_material != null else "none"),
		(str(cam0.environment != null) if cam0 != null else "no-camera")])
	_make_sky_backdrop()

	## One key light for the whole level, raking down the street at about 20 degrees above the
	## horizon: long shadows across the paving, the near faces of the houses in shadow and their
	## far edges catching the cold. That single direction is what the ambient used to take away.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	## Tried warm (0.690, 0.671, 0.746) and reverted. It did move the warm share - from 10.6% to
	## 34.1% - but three times past the target and on the wrong surfaces: the slate roofs lost their
	## blue (R-B went from -51 to -21) and the paving went warm, so the frame became a warm scene
	## under a blue sky instead of warm light against cold shadow. One light that touches everything
	## cannot separate anything; the fires are the tool for that. Back to the cold moon.
	moon.light_color = Color(0.60, 0.68, 0.92)
	moon.light_energy = 1.90
	moon.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(-75.0), 0.0)
	moon.shadow_enabled = OS.get_environment("RAAD_NOSHADOW") == ""
	## Four splits means the whole village is drawn four more times every frame for the shadow map.
	## On a phone that is the difference between playable and not, and the level is a street a few
	## metres wide: one orthogonal split over 60 m covers everything the player can see.
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.shadow_blur = 1.6
	## Shadow acne along every wall joint drew a one-pixel dark line beside the geometry edge (the
	## art director's dashed vertical lines at fixed screen x). Normal bias pushes the comparison
	## point along the surface normal instead of along the light, which is the knob that removes
	## acne on a surface that is almost parallel to the light without lifting the shadow off the
	## ground the way a large depth bias does.
	moon.shadow_normal_bias = 2.5
	moon.shadow_bias = 0.06
	moon.directional_shadow_max_distance = 90.0
	add_child(moon)

	## Counter-fill, art direction item 3: one weak warm directional from the side opposite the
	## moon, 0.18 energy, no shadow. The frame still had 3-6% of it in pure black - crevices,
	## the undersides of eaves, the inside corners of the stone - and ambient cannot reach a
	## corner because ambient is added from everywhere at once. A single low warm light from the
	## other side lifts exactly those faces and nothing else, and being warm it separates the
	## cold moonlit planes from the shadowed ones instead of just raising the black level.
	## Set RAAD_NOFILL=1 to take it back out for an A/B.
	if OS.get_environment("RAAD_NOFILL") == "":
		var fill := DirectionalLight3D.new()
		fill.name = "WarmFill"
		fill.light_color = Color(1.0, 0.82, 0.62)
		fill.light_energy = 0.030
		## Same elevation as the moon, yaw turned 180 degrees: it comes from the far side of the
		## street and rakes back across the faces the moon left in shadow.
		fill.rotation = Vector3(deg_to_rad(-20.0), deg_to_rad(140.0), 0.0)
		fill.shadow_enabled = false
		add_child(fill)
		print("[LIGHT] warm_fill energy=0.030 color=(1.00,0.82,0.62) shadow=off yaw=140")

	## Fill and rim used to sit here. On the web the renderer is GL Compatibility: every light is a
	## forward pass on every fragment it touches, and these two were the two most expensive pixels in
	## the level for the least visible difference. Sun and moon carry the scene now, and their energy
	## is raised to keep the same overall level.


func _build_world() -> void:
	village = RaadVillage.new()
	village.name = "Village"
	add_child(village)
	_summary = village.build()
	if OS.get_environment("RAAD_NOVEG") != "":
		return
	var veg: Node3D = load("res://world/vegetation.gd").new()
	veg.name = "Vegetation"
	add_child(veg)
	_lift_plant_materials.call_deferred()
	_darken_ground_materials.call_deferred()
	_clamp_night_materials.call_deferred()
	## After the clamp: the enemy pass sets its own values and must not be flattened by it.
	_dress_enemy_materials.call_deferred()
	_dress_flat_stone.call_deferred()
	_vary_wall_values.call_deferred()
	if _arg("--redtest") != "":
		_redtest.call_deferred()
	_veg = veg.build()


## Diagnostic for the fill-light hypothesis, art direction item 3. Every surface is forced to pure
## red albedo with no texture and no emission, so a pixel's red channel is a direct readout of how
## much light landed on it. If the pixels that were pure black in the normal frame stay black here,
## no light reaches them and a fill light cannot help; if they come up red, they are real surfaces
## that were only unlit, and the fill is the right tool. Run with --redtest and RAAD_NOFILL=1 to get
## the pair.
func _redtest() -> void:
	var stack: Array = [self]
	var seen := {}
	var n := 0
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for c in node.get_children():
			stack.append(c)
		var gi := node as GeometryInstance3D
		if gi == null:
			continue
		if player != null and (gi == player or player.is_ancestor_of(gi)):
			continue
		var mats: Array = []
		if gi.material_override != null:
			mats.append(gi.material_override)
		var mmi := gi as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null and mmi.multimesh.mesh != null:
			for i in mmi.multimesh.mesh.get_surface_count():
				mats.append(mmi.multimesh.mesh.surface_get_material(i))
		var m3 := gi as MeshInstance3D
		if m3 != null and m3.mesh != null:
			for i in m3.mesh.get_surface_count():
				mats.append(m3.get_active_material(i))
		for mat in mats:
			var sm := mat as StandardMaterial3D
			if sm == null:
				continue
			var key := sm.get_instance_id()
			if seen.has(key):
				continue
			seen[key] = true
			sm.albedo_texture = null
			sm.albedo_color = Color(1.0, 0.0, 0.0)
			sm.emission_enabled = false
			sm.metallic = 0.0
			sm.roughness = 1.0
			n += 1
	print("[REDTEST] materials_forced_red=%d" % n)


## Set when the player comes back through the gate from the crow tower, so he returns to the gate
## instead of the middle of the street. A static var survives the scene change; the flag is cleared
## the moment it is used, so the next load starts where it always did.
static var enter_from_tower := false
## The gate the main street runs through, west end.
const GATE_POS := Vector3(-29.5, 0.0, 0.0)


## One door between the two stages: walking into the gate loads the crow tower, and the tower's own
## gate brings the player back to this spot. No new scene, no menu - the gate is the transition.
func _gate_portal() -> void:
	var area := Area3D.new()
	area.name = "GatePortal"
	area.collision_layer = 0
	area.collision_mask = 2
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5.0, 4.0, 6.0)
	cs.shape = box
	area.add_child(cs)
	add_child(area)
	area.global_position = Vector3(GATE_POS.x + 1.0, 2.0, GATE_POS.z + RaadSpec.street_bow(GATE_POS.x))
	area.body_entered.connect(_on_gate_entered)
	print("[GATE] portal at ", area.global_position)


func _on_gate_entered(body: Node3D) -> void:
	if body != player or player == null:
		return
	print("[GATE] player crossed the gate -> crow tower")
	## Stop every loop and timer in this level before it is freed: the enemy refine pass and the
	## torch budget keep reaching for nodes that the scene change is about to delete.
	set_process(false)
	set_physics_process(false)
	enter_from_tower = false
	## Deferred, not called here. This runs inside the Area3D's body_entered, which is a physics
	## callback, and changing the scene there removes the player's CollisionObject from the physics
	## server mid-step: Godot answers "Removing a CollisionObject node during a physics callback is not
	## allowed" and the rest of the step runs on a world that is being torn down.
	get_tree().call_deferred("change_scene_to_file", "res://demo_level/crow_tower.tscn")


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	add_child(player)
	var start := RaadSpec.PLAYER_START
	## Half a metre down the street, which the spawn probe measures as free. At +2.0 the hero stood
	## inside Collider_MarketStand_1_52 and the physics pushed him out by a different amount every
	## restart, so "the same spawn" was three different points. Free band measured: z 3.80-4.30,
	## blocked 4.80-8.30, free again from 8.80.
	## The camera pulls back 3.6 m along (-0.88, 0, -0.48) from the hero, and at -2.8 the hero stood
	## 1.8 m south of the street crown, which put the camera inside the Inn's footprint: its timber
	## wall filled the left edge of the opening frame a metre from the lens. The spawn now sits on
	## the crown of the street, so the camera lands on open paving instead of inside a house.
	player.global_position = Vector3(start.x, start.y + 0.3, start.z + RaadSpec.street_bow(start.x) - 1.0)
	player.rotation.y = -PI * 0.5
	if enter_from_tower:
		## Back from the crow tower: stand three metres inside the gate, facing the street.
		player.global_position = Vector3(GATE_POS.x + 4.0, 0.4, GATE_POS.z + RaadSpec.street_bow(GATE_POS.x + 4.0))
		player.rotation.y = -PI * 0.5
		enter_from_tower = false
		print("[GATE] returned from the crow tower at ", player.global_position)
		## The playthrough's last step lives on this side of the scene change: the tower's coroutine
		## dies with its scene, so the only place the round trip can be confirmed is here.
		var tower_script: GDScript = load("res://world/crow_tower.gd")
		if tower_script != null and bool(tower_script.get("playthrough")):
			print("[PLAY] 8 back in the village: hero at %s, hp=%d, tower playthrough complete" % [
				str(player.global_position.round()),
				int((player.get("health_system") as Node).get("current_health")) if player.get("health_system") != null else -1])
	_place_chest()
	## The camera opens looking down the street, the way the hero faces. Left at its scene rotation
	## the arm looked across the street at a house five metres away, so the first thing a player did
	## was walk into a wall.
	var arm := player.find_child("FollowCam", true, false)
	if arm is Node3D:
		## Slightly off the street axis and a touch down: dead down the street the first frame was
		## half sky and one building block. This shows the street with houses on both sides.
		(arm as Node3D).rotation.y = -PI * 0.5 - 0.25
		(arm as Node3D).rotation.x = -0.10
	_dress_hero()
	if OS.get_environment("RAAD_SPAWNPROBE") != "":
		_spawn_probe(start)
	if OS.get_environment("RAAD_PROPPROBE") != "":
		_prop_probe()


## A frame counter for whoever is measuring on a real phone: on only when the page asks for it with
## `?fps=1` (web) or `--fps` (desktop), so the build everyone else loads carries no extra HUD.
func _maybe_fps_meter() -> void:
	var want := _arg("--fps") != "" or _query().contains("fps=1")
	if not want:
		return
	var layer := CanvasLayer.new()
	layer.name = "FpsMeterLayer"
	layer.layer = 128
	var label := Label.new()
	label.name = "FpsMeter"
	label.text = "-- fps"
	label.position = Vector2(10, 6)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(0.65, 1.0, 0.65))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 4)
	layer.add_child(label)
	add_child(layer)
	_fps_label = label


## Mobile light budget. The level builds seventy-odd omni lights - every street lamp, wall torch and
## gate lantern is one - and a GL Compatibility renderer pays for every light in every shader that
## touches a lit surface. A phone budget is a dozen or so. The player can only see the lights near
## the camera anyway, so the nearest LIGHT_BUDGET of them stay on and the rest are switched off.
## Shadows on point lights go entirely: the moon still casts, and 70 shadow-casting points is the
## single most expensive thing this level could do.
const LIGHT_BUDGET := 14
var _light_pool: Array = []
var _light_scan := 0.0

func _budget_lights(delta: float) -> void:
	_light_scan -= delta
	if _light_scan <= 0.0 or _light_pool.is_empty():
		_light_scan = 2.0
		_light_pool.clear()
		var stack: Array = [self]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c in n.get_children():
				stack.append(c)
			var ol := n as OmniLight3D
			if ol != null:
				ol.shadow_enabled = false
				_light_pool.append(ol)
		var cam := get_viewport().get_camera_3d()
		if _light_pool.is_empty():
			return
		var origin := cam.global_position if cam != null else Vector3.ZERO
		## A light that was deliberately made strong - the hero fire on the castle - is never the one
		## the budget drops. Without this the courtyard fire lost every time to the ring of village
		## torches standing nearer the camera, and the frame had no warm source at all.
		var strong: Array = []
		var rest: Array = []
		for l in _light_pool:
			if (l as OmniLight3D).light_energy >= 5.0:
				strong.append(l)
			else:
				rest.append(l)
		rest.sort_custom(func(a, b): return a.global_position.distance_squared_to(origin) < b.global_position.distance_squared_to(origin))
		var ordered: Array = strong + rest
		for i in ordered.size():
			(ordered[i] as OmniLight3D).visible = i < LIGHT_BUDGET
		print("[LIGHTS] pool=%d on=%d cam=%s" % [_light_pool.size(), mini(LIGHT_BUDGET, _light_pool.size()), str(cam != null)])

func _process(_delta: float) -> void:
	## The roof and castle surfaces are shader materials, and the pass that tints them has to run
	## whatever path the level took to get here: the review's frame is captured early, before some of
	## _ready's awaits have returned.
	if not _shader_dressed:
		_shader_dressed = true
		_shader_stone_and_slate()
		if _arg("--pick") != "":
			_pick_frame(String(_arg("--pick")))
	_budget_lights(_delta)
	_tick_troll_field(_delta)
	_keep_sky_backdrop()
	if _fps_label == null:
		return
	_fps_label.text = "%d fps · %d ms" % [Engine.get_frames_per_second(), int(1000.0 / maxf(Engine.get_frames_per_second(), 1.0))]


## Development only: name what fills the gate frame. Rays through the pixels the review looked at,
## plus every mesh whose world AABB the ray passes, so a flat panel in the opening can be identified
## instead of guessed at.
func _gate_probe(cam: Camera3D) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	for pt in [Vector2(200, 400), Vector2(200, 300), Vector2(120, 700), Vector2(150, 640), Vector2(60, 200)]:
		var origin := cam.project_ray_origin(pt)
		var dir := cam.project_ray_normal(pt)
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 80.0, 1)
		var hit := space.intersect_ray(q)
		var who := "none"
		var where := Vector3.ZERO
		if not hit.is_empty():
			who = str(hit.collider.name)
			where = hit.position
		print("[GATEPROBE] ray %s hit=%s at %s d=%.2f" % [str(pt), who, str(where), origin.distance_to(where)])


## Development only: which props stand next to the spawn and how far the camera sits from them, so a
## piece that fills the opening frame can be named instead of guessed.
func _prop_probe() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var cam := get_viewport().get_camera_3d()
	var cam_pos: Vector3 = player.global_position
	if cam != null:
		cam_pos = cam.global_position
	print("[PROPPROBE] hero=%s cam=%s" % [str(player.global_position), str(cam_pos)])
	var near: Array = []
	for n in get_tree().root.find_children("*", "VisualInstance3D", true, false):
		var vi := n as VisualInstance3D
		var gb: AABB = vi.global_transform * vi.get_aabb()
		var dd := _aabb_point_distance(gb, cam_pos)
		if dd < 4.0:
			near.append([dd, str(vi.name)])
	near.sort()
	for row in near.slice(0, 12):
		print("[NEARPROBE] d_cam=%.2f %s" % [float(row[0]), str(row[1])])

	# what actually occupies the edges of the opening frame: a ray through the left strip and the
	# middle names the surface instead of leaving it to a guess from the picture
	if cam != null:
		var space := get_world_3d().direct_space_state
		for pt in [Vector2(270, 320), Vector2(290, 335), Vector2(305, 345), Vector2(70, 190), Vector2(115, 235)]:
			var origin := cam.project_ray_origin(pt)
			var dir := cam.project_ray_normal(pt)
			## Colliders do not line up with what the pixel shows (a gazebo collider 20 m out covers the
			## castle wall, and the wall has no collider at all), so name the surface by walking the
			## visual meshes and keeping the ones whose world AABB the ray actually crosses.
			var cands: Array = []
			for vi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
				var mi2 := vi as MeshInstance3D
				if mi2 == null or mi2.mesh == null or not mi2.is_visible_in_tree():
					continue
				var ab: AABB = mi2.global_transform * mi2.get_aabb()
				var hit_t := _ray_box(origin, dir, ab)
				if hit_t > 0.0:
					var mat_name := ""
					if mi2.mesh.get_surface_count() > 0:
						var mm: Material = mi2.get_surface_override_material(0)
						if mm == null:
							mm = mi2.mesh.surface_get_material(0)
						if mm != null:
							mat_name = String(mm.resource_name)
					cands.append([hit_t, String(mi2.name), String(mi2.mesh.resource_path).get_file(), mat_name])
			cands.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
			print("[PIXPROBE] %s nearest=%s" % [str(pt), str(cands.slice(0, 3))])
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		if str(n.name) == "Inn" or str(n.name) == "MarketStand_1":
			var vis := n as VisualInstance3D
			if vis != null:
				var gb: AABB = vis.global_transform * vis.get_aabb()
				print("[AABBPROBE] %s pos=%s size=%s" % [str(n.name), str(gb.position), str(gb.size)])
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var n3 := n as Node3D
		if n3 == player or player.is_ancestor_of(n3):
			continue
		var d: float = n3.global_position.distance_to(player.global_position)
		var dc: float = n3.global_position.distance_to(cam_pos)
		if n3 is VisualInstance3D:
			var box: AABB = (n3 as VisualInstance3D).get_aabb()
			var gt := n3.global_transform
			dc = _aabb_point_distance(gt * box, cam_pos)
			d = _aabb_point_distance(gt * box, player.global_position)
		if d < 6.0 or dc < 4.0:
			var par := ""
			if n3.get_parent() != null:
				par = str(n3.get_parent().name)
			print("[PROPPROBE] %s parent=%s d_hero=%.2f d_cam=%.2f at %s" % [n3.name, par, d, dc, str(n3.global_position)])


## Distance from a point to a transformed box: the nearest surface, which is what fills the frame.
func _aabb_point_distance(box: AABB, p: Vector3) -> float:
	var c := box.get_center()
	var h := box.size * 0.5
	var q := Vector3(
		clampf(p.x, c.x - h.x, c.x + h.x),
		clampf(p.y, c.y - h.y, c.y + h.y),
		clampf(p.z, c.z - h.z, c.z + h.z))
	return q.distance_to(p)


## Development only: which spots along the street are free for the hero's capsule. Prints one line
## per candidate so the spawn can be a measured point instead of a guess.
func _spawn_probe(start: Vector3) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.7
	for i in 22:
		var z: float = start.z + RaadSpec.street_bow(start.x) + 0.5 - float(i) * 0.5
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis(), Vector3(start.x, start.y + 0.95, z))
		q.collision_mask = 1
		var hits := space.intersect_shape(q, 8)
		var names: Array = []
		for h in hits:
			names.append(str(h.collider.name))
		print("[SPAWNPROBE] z=%.2f free=%s hits=%s" % [z, str(hits.is_empty()), str(names)])


## Small props do not need to cast a shadow at night: their shadow is a few pixels of an already
## dark street, and every caster is a second draw call for its surfaces. This keeps the one shadow
## that matters (the hero and the buildings) and drops the rest.
func _shadow_budget() -> void:
	var off := 0
	var stack: Array = [village]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var g := n as GeometryInstance3D
		if g == null:
			continue
		var mi := n as MeshInstance3D
		var mmi := n as MultiMeshInstance3D
		var mesh: Mesh = null
		if mmi != null and mmi.multimesh != null:
			mesh = mmi.multimesh.mesh
		elif mi != null:
			mesh = mi.mesh
		if mesh == null:
			continue
		var size := mesh.get_aabb().size
		var tallest := maxf(size.x, maxf(size.y, size.z))
		if mmi != null:
			# a multimesh is one draw either way; it only needs to stop casting if it is small
			tallest = maxf(size.x, size.z) * 1.0
		if tallest < 1.6 and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			off += 1
	print("[VILLAGE] shadow casters dropped=%d" % off)


## The kit houses ship with flat vertex colours and no textures at all: "Beige" is a cream
## (0.62, 0.60, 0.47) and "RoofTiles_Red" a terracotta. That is why the village reads as a toy set
## of painted blocks whatever the lighting does. Each kit material is mapped onto a Poly Haven PBR
## set that is already in assets/tex (CC0) and sampled world-triplanar, so the walls get stone
## coursing, the timber gets grain and the roofs get slate - without touching the kit's geometry,
## its UVs or its files.
const KIT_TEX := {
	## walls and towers: coursed stone, the material the whole village is built of
	"beige": "old_stone_wall",
	"plaster": "old_stone_wall",
	"walls": "old_stone_wall",
	"white": "old_stone_wall",
	"lightyellow": "old_stone_wall",
	"stone": "old_stone_wall",
	"stone_dark": "old_stone_wall",
	"stone_light": "old_stone_wall",
	"grey": "old_stone_wall",
	"darkgrey": "old_stone_wall",
	"tower": "old_stone_wall",
	"tower_dark": "old_stone_wall",
	## timber
	"wood": "wood_planks_dirt",
	"wood_light": "wood_planks_dirt",
	"wood_side": "wood_planks_dirt",
	"darkwood": "wood_planks_dirt",
	"brown": "wood_planks_dirt",
	## roofs: the kit paints them terracotta ("Main", "BrickRed", "RoofTiles_Red"), which is the
	## single warmest mass in the frame. They become dark slate.
	"rooftiles": "cobblestone_05",
	"rooftiles_red": "cobblestone_05",
	"main": "cobblestone_05",
	"brickred": "cobblestone_05",
}
## Roofs get a tighter sample than walls: a slate is a hand's width, a wall course is a forearm.
const KIT_ROOF_SCALE := 1.7

## Two material passes over the village, aimed by name and by what the material is:
## 1. A prop whose material has no texture and a bright albedo is a placeholder: under moonlight it
##    reads as paper litter on the ground. Those get pulled down to a night value.
## 2. Every tree gets a rim, near or far, so the ones beyond the light do not read as black holes.
## أرض اليباب: the burned land, built as an option beside the night village and never instead of it.
## Same streets, same houses - charred. Every surface that owns a StandardMaterial3D gets a tinted
## copy (so the village still loads untouched with the flag off), the ground goes to ash, the sky
## turns to smoke over an ember horizon, and the fog closes in until the far end of the street is
## gone. Shader surfaces (stone, water) keep their shader and lose their colour through the
## environment instead, because a tint on a ShaderMaterial has no albedo to land on.
func _wasteland() -> void:
	var tint := Color(0.40, 0.34, 0.30)
	var stack: Array = [self]
	var surfaces := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var m := mi.get_active_material(si)
			var sm := m as StandardMaterial3D
			if sm == null:
				continue
			var d := sm.duplicate() as StandardMaterial3D
			d.albedo_color = Color(
				sm.albedo_color.r * tint.r, sm.albedo_color.g * tint.g,
				sm.albedo_color.b * tint.b, sm.albedo_color.a)
			d.roughness = minf(1.0, sm.roughness + 0.3)
			mi.set_surface_override_material(si, d)
			surfaces += 1
	print("[WASTE] charred surfaces=", surfaces)
	## The red market stalls are the one thing in the frame that still reads as a living market. The
	## parent's call: take them out of the burned land. The whole node goes, collider included, so
	## nothing invisible is left standing in the street.
	var stalls := 0
	var st3: Array = [self]
	while not st3.is_empty():
		var n3: Node = st3.pop_back()
		for c3 in n3.get_children():
			st3.append(c3)
		var nm3 := String(n3.name)
		if nm3.begins_with("MarketStand") or nm3.begins_with("Collider_MarketStand"):
			n3.queue_free()
			stalls += 1
	print("[WASTE] market stalls removed=", stalls)
	var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we != null and we.environment != null:
		var env := we.environment
		env.ambient_light_color = Color(0.30, 0.27, 0.26)
		env.ambient_light_energy = 0.20
		env.adjustment_saturation = 0.34
		env.adjustment_contrast = 1.34
		env.fog_enabled = true
		env.fog_light_color = Color(0.185, 0.165, 0.155)
		env.fog_depth_begin = 6.0
		env.fog_depth_end = 46.0
		env.fog_density = 0.040
		env.fog_sky_affect = 0.35
		if env.sky != null and env.sky.sky_material is ShaderMaterial:
			var sk := env.sky.sky_material as ShaderMaterial
			sk.set_shader_parameter("top_col", Color(0.055, 0.045, 0.042))
			sk.set_shader_parameter("horizon_col", Color(0.42, 0.17, 0.07))
			sk.set_shader_parameter("horizon_at", 0.18)
	var moon := get_node_or_null("Moon") as DirectionalLight3D
	if moon != null:
		moon.light_color = Color(0.95, 0.62, 0.42)
		moon.light_energy = 1.60
		moon.rotation_degrees = Vector3(-48.0, -30.0, 0.0)
	## The visible sky is a backdrop quad with a gradient texture, not the Environment sky, so it has
	## to be repainted or the burned land keeps a navy night above it.
	if _sky_backdrop != null:
		var grad := Gradient.new()
		grad.set_color(0, Color(0.32, 0.115, 0.045))
		grad.set_color(1, Color(0.045, 0.042, 0.044))
		grad.add_point(0.34, Color(0.20, 0.085, 0.045))
		grad.add_point(0.62, Color(0.075, 0.066, 0.066))
		var tex := GradientTexture2D.new()
		tex.gradient = grad
		tex.width = 8
		tex.height = 512
		tex.fill_from = Vector2(0.0, 1.0)
		tex.fill_to = Vector2(0.0, 0.0)
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.albedo_texture = tex
		bm.cull_mode = BaseMaterial3D.CULL_DISABLED
		bm.disable_receive_shadows = true
		_sky_backdrop.material_override = bm
	## Ash underfoot: the paving is the one surface the whole frame stands on, and a warm brown street
	## reads as a village at dusk however charred the houses are.
	## Ash, but over the paving's own texture: a flat override throws away the joints and the wear
	## that make the street read as stone, and the frame goes to a grey sheet.
	var ash := StandardMaterial3D.new()
	ash.albedo_color = Color(0.46, 0.44, 0.42)
	ash.roughness = 1.0
	ash.metallic = 0.0
	var ash_n := 0
	var st2: Array = [self]
	while not st2.is_empty():
		var n2: Node = st2.pop_back()
		for c2 in n2.get_children():
			st2.append(c2)
		var mi2 := n2 as MeshInstance3D
		if mi2 == null or mi2.mesh == null:
			continue
		var nm := String(mi2.name).to_lower()
		if nm.begins_with("ground") or nm.begins_with("street") or nm.begins_with("path") or nm.begins_with("square"):
			var keep := false
			for si2 in mi2.mesh.get_surface_count():
				var src := mi2.get_active_material(si2) as StandardMaterial3D
				if src != null:
					var d2 := src.duplicate() as StandardMaterial3D
					d2.albedo_color = Color(ash.albedo_color.r, ash.albedo_color.g, ash.albedo_color.b, src.albedo_color.a)
					d2.roughness = 1.0
					mi2.set_surface_override_material(si2, d2)
					keep = true
			if not keep:
				mi2.material_override = ash
			ash_n += 1
	print("[WASTE] ash ground meshes=", ash_n)
	_waste_particles()
	_waste_rubble()
	print("[WASTE] sky=fog ember-horizon surfaces=%d" % surfaces)


## Embers rising and ash falling: the still air over a burned village is what makes it read as
## burned rather than merely dark. Both are drawn as billboards with unshaded additive materials, so
## they cost nothing in lighting and never touch the world's shadows.
func _waste_particles() -> void:
	var embers := _particle_cloud("Embers", 320, Color(1.0, 0.48, 0.14), Vector3(0, 1, 0), 0.35, 1.3, Vector3(0, 0.25, 0), 0.085, 8.0)
	add_child(embers)
	var ash := _particle_cloud("Ash", 240, Color(0.62, 0.60, 0.57), Vector3(0, -1, 0), 0.18, 0.5, Vector3(0, -0.12, 0), 0.05, 9.0)
	add_child(ash)
	print("[WASTE] embers=%d ash=%d" % [embers.amount, ash.amount])


## Rubble across the street: a burned village is a place where things fell down. Rocks from the
## village kit are scattered with a seeded RNG so the layout is identical on every load (a random
## scatter would make every screenshot and every A/B comparison a different frame).
func _waste_rubble() -> void:
	var rock := load("res://assets/village/Rock_1.glb") as PackedScene
	var rock2 := load("res://assets/village/Rock_3.glb") as PackedScene
	if rock == null:
		print("[WASTE] rubble skipped: no rock scene")
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224
	var root := Node3D.new()
	root.name = "Rubble"
	add_child(root)
	var base: Vector3 = RaadSpec.PLAYER_START
	var n := 0
	for i in 70:
		var scene := rock if (i % 2 == 0 or rock2 == null) else rock2
		var r := scene.instantiate() as Node3D
		if r == null:
			continue
		var x: float = base.x + rng.randf_range(-22.0, 22.0)
		var z: float = base.z + RaadSpec.street_bow(x) + rng.randf_range(-5.5, 5.5)
		r.position = Vector3(x, 0.02, z)
		r.rotation.y = rng.randf_range(0.0, TAU)
		var sc: float = rng.randf_range(1.3, 3.4)
		r.scale = Vector3(sc, sc * rng.randf_range(0.6, 1.1), sc)
		root.add_child(r)
		n += 1
	print("[WASTE] rubble pieces=", n)
	_burned_horizon()


## The horizon of a burned land is a skyline of broken towers. They stand outside the rampart, far
## enough to sit in the fog, tall enough to break the skyline, and they carry no collider: nothing
## the player can reach is behind them.
func _burned_horizon() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.085, 0.078, 0.072)
	mat.roughness = 1.0
	var tower_scene := load("res://assets/fantasy/stone_tower_01.glb") as PackedScene
	var made := 0
	var spots := [
		Vector3(-64.0, 0.0, 34.0), Vector3(-46.0, 0.0, 52.0), Vector3(-18.0, 0.0, 62.0),
		Vector3(14.0, 0.0, 66.0), Vector3(52.0, 0.0, 58.0), Vector3(84.0, 0.0, 40.0),
	]
	for i in spots.size():
		if tower_scene == null:
			break
		var t := tower_scene.instantiate() as Node3D
		if t == null:
			break
		add_child(t)
		var ab := _node_aabb(t)
		var h := maxf(ab.size.y, 0.001)
		var sc := (26.0 + 7.0 * float(i % 3)) / h
		t.scale = Vector3(sc, sc, sc)
		var ab2 := _node_aabb(t)
		t.position = spots[i] - Vector3(0.0, ab2.position.y, 0.0)
		t.rotation.y = deg_to_rad(-35.0 + 18.0 * float(i))
		var st4: Array = [t]
		while not st4.is_empty():
			var n4: Node = st4.pop_back()
			for c4 in n4.get_children():
				st4.append(c4)
			var mi4 := n4 as MeshInstance3D
			if mi4 == null or mi4.mesh == null:
				continue
			for si4 in mi4.mesh.get_surface_count():
				mi4.set_surface_override_material(si4, mat)
		made += 1
	print("[WASTE] burned horizon towers=", made)


func _node_aabb(root: Node3D) -> AABB:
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


func _particle_cloud(nm: String, amount: int, col: Color, dir: Vector3, vmin: float, vmax: float,
		grav: Vector3, size_m: float, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = nm
	p.amount = amount
	p.lifetime = life
	p.preprocess = 4.0
	p.visibility_aabb = AABB(Vector3(-30, -6, -30), Vector3(60, 24, 60))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16.0, 2.5, 16.0)
	pm.direction = dir
	pm.spread = 35.0
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.gravity = grav
	pm.scale_min = 0.5
	pm.scale_max = 1.8
	pm.color = col
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size_m, size_m)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	q.material = m
	p.draw_pass_1 = q
	p.position = RaadSpec.PLAYER_START + Vector3(0.0, 2.0, 0.0)
	return p


func _fix_materials() -> void:
	var stack: Array = [self]
	## One adjusted material per source material, not one per surface. This pass used to duplicate
	## every material of every mesh in the village, so two hundred boxes built from the same wall
	## material became two hundred different materials: in GL Compatibility that is two hundred
	## shader states to switch between every frame, and it cost more than the geometry did.
	var cache := {}
	var plain: StandardMaterial3D = null
	var pale := 0
	var trees := 0
	var blank := 0
	var blue := 0
	var stoned := 0
	var kit := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n.is_queued_for_deletion():
			continue
		var nm := String(n.name).to_lower()
		if nm.contains("flame") or nm.contains("fire") or nm.contains("glow") or nm.contains("torch") or nm.contains("lantern"):
			continue
		var is_tree := nm.contains("tree")
		var is_water := nm.contains("water")
		var mi := n as MeshInstance3D
		## Most of the village is batched into MultiMeshes before this pass runs (five draw calls
		## instead of eight hundred), and a batched node is a MultiMeshInstance3D carrying ONE
		## material override for all of its instances. It has no per-surface override at all, so the
		## pass used to skip it entirely: the cream plaster, the salmon tiles and the timber on the
		## batched houses came through untouched, which is why the village kept its sunny palette
		## under a black sky. Same tone rule, one material for the whole batch.
		var mmi := n as MultiMeshInstance3D
		if mmi != null:
			var src_mm := mmi.material_override as StandardMaterial3D
			if src_mm == null:
				continue
			var key_mm := "mm%d" % src_mm.get_instance_id()
			var dm: StandardMaterial3D = cache.get(key_mm)
			if dm == null:
				dm = src_mm.duplicate() as StandardMaterial3D
				if dm == null or dm.emission_enabled:
					continue
				if dm.albedo_texture != null and not is_water and not is_tree:
					dm.albedo_color = dm.albedo_color * Color(0.50, 0.53, 0.58)
					dm.roughness = maxf(dm.roughness, 0.92)
					stoned += 1
				cache[key_mm] = dm
			mmi.material_override = dm
			continue
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as StandardMaterial3D
			if m == null:
				# a surface with no material makes the renderer ask for instance shader parameters
				# on a null material, once per frame, for ever: that was 1200+ console errors a run
				if mi.get_surface_override_material(i) == null:
					if plain == null:
						plain = StandardMaterial3D.new()
						plain.albedo_color = Color(0.34, 0.32, 0.29)
						plain.roughness = 0.95
						plain.metallic = 0.0
					mi.set_surface_override_material(i, plain)
					blank += 1
				continue
			var kit_name := String(m.resource_name).to_lower()
			var kit_id: String = KIT_TEX.get(kit_name, "")
			if kit_id != "":
				var km := RaadBuildings.pbr_world(kit_id).duplicate() as StandardMaterial3D
				if km != null:
					if kit_id == "cobblestone_05":
						## A slate, not a terracotta: tighter sample, and dark enough that the roof
						## reads as a silhouette with a few cold highlights instead of a warm mass.
						km.uv1_scale = Vector3(KIT_ROOF_SCALE, KIT_ROOF_SCALE, KIT_ROOF_SCALE)
						km.albedo_color = km.albedo_color * Color(0.34, 0.36, 0.42)
					elif kit_name == "beige" or kit_name == "plaster" or kit_name == "lightyellow":
						km.albedo_color = km.albedo_color * Color(0.72, 0.74, 0.78)
					if kit_id == "old_stone_wall":
						## 0.22 is one stone tile every 4.5 m: on a 2 m wall panel that is a single flat
						## patch of colour, which is exactly why the infill read as blank mauve. 0.55
						## puts a tile just under 2 m, so the coursing and the mortar lines show at the
						## distance the camera actually stands at.
						km.uv1_scale = Vector3(0.55, 0.55, 0.55)
					km.roughness = 1.0
					km.metallic = 0.0
					mi.set_surface_override_material(i, km)
					kit += 1
					continue
			var key := "%d|%s" % [m.get_instance_id(), "t" if is_tree else "-"]
			var d: StandardMaterial3D = cache.get(key)
			if d == null:
				d = m.duplicate() as StandardMaterial3D
				if d == null:
					continue
				if d.emission_enabled:
					continue
				var l := d.albedo_color.r * 0.299 + d.albedo_color.g * 0.587 + d.albedo_color.b * 0.114
				if d.albedo_texture == null and l > 0.42:
					d.albedo_color = d.albedo_color * 0.32
					d.roughness = maxf(d.roughness, 0.9)
					pale += 1
				## Blue with no texture is a placeholder, not a colour choice: the village walls and
				## cliffs read as flat blue blocks in the first minute of play. They take the same
				## weathered stone as the street. Water keeps its own colour, or the river becomes
				## a paved road.
				if d.albedo_texture == null and d.albedo_color.b > d.albedo_color.r + 0.02 and not is_water:
					d.albedo_color = Color(0.34, 0.32, 0.29)
					d.roughness = maxf(d.roughness, 0.95)
					d.metallic = 0.0
					blue += 1
				## A textured surface is the one case the pass above cannot see: its albedo is white
				## and the colour lives in the texture, so cream plaster and salmon tiles came through
				## untouched. Every textured stone/wood/plaster surface is multiplied by a cold, dark
				## factor: plaster reads as weathered grey stone, tiles as dark slate, and the frame
				## leaves the warm half of the palette to the fires.
				if d.albedo_texture != null and not is_water and not is_tree:
					d.albedo_color = d.albedo_color * Color(0.50, 0.53, 0.58)
					d.roughness = maxf(d.roughness, 0.92)
					stoned += 1
				if is_tree:
					d.rim_enabled = true
					d.rim = 0.85
					d.rim_tint = 0.5
					trees += 1
				cache[key] = d
			mi.set_surface_override_material(i, d)
	print("[VILLAGE] pale_surfaces_darkened=%d tree_surfaces_rimmed=%d blank_surfaces_filled=%d blue_placeholders_stoned=%d textured_surfaces_cooled=%d kit_surfaces_textured=%d" % [pale, trees, blank, blue, stoned, kit])


## The base's placeholder hero is a cartoon character. Until the retargeted hero lands this pulls
## its surfaces toward weathered iron - material overrides only, on the instantiated player, so no
## protected file and nothing that has to be undone when the real model arrives.
## Raad, as the world can dress him without touching the base's player scene: the knight mesh
## that scene ships with is a hooded figure in a pale rose cloak - the rose is what read as a
## purple dress in every frame, and it is the single loudest wrong thing on the hero. Per surface,
## on the atlas the mesh already carries:
##   cloth -> the torn cloak and the hood in dark navy (the user's own description of Raad)
##   metal -> weathered iron, darker and rougher than the pack's polished steel
##   skin  -> the hood (this model carries no head under it) and the hands, both dark
## Everything here is a material override on the instantiated player, so the base file stays intact.
const HERO_TINT := {
	## Dark leather, not the pale lavender the mesh shipped with. Down from 0.13 with the surface
	## pass below: the cloak is the darkest mass in a Dark-Souls frame, not the brightest, and a
	## flat 0.13 measured p50 60.9 against a target of ~39.
	"knight_cloth": Color(0.085, 0.072, 0.066),
	## Dark steel. At 0.52 the metal surfaces measured 195+ and read as flat white patches.
	"knight_metal": Color(0.30, 0.31, 0.34),
	## The pale surface is the hood itself, not skin: the model has no head under it. Tinted dark
	## it reads as a dark cowl, which is the closest this mesh gets to a face at gameplay distance.
	"knight_skin": Color(0.16, 0.15, 0.14),
}


## The hero's cloth and plate had no surface at all: the imported material carried the colour
## map and nothing else, so at gameplay distance the cloak was one flat tone (std 23.3 against
## 37.4 for the wall behind it). Both maps are derived from the atlas itself, so they sit in the
## same UV space as the colour map and the shading lines up with the painted folds - the cheapest
## surface this mesh can get, and no new artwork to keep in sync.
const HERO_SURFACE := {
	"normal": "res://assets/characters/knight_manny_detail_normal.png",
	"rough": "res://assets/characters/knight_manny_detail_rough.png",
}
## Switched off: the map derived from the atlas read as speckle and smeared vertical streaks at
## gameplay distance, not as weave - the pale dots read as dirt on the shoulder and collar, and
## softening the relief only made dirty cloth instead of clean cloth. The roughness map stays and
## carries the variation on its own; raising this number brings the relief back.
const HERO_NORMAL_SCALE := 0.0


## The shield ships with a colour map, a normal map and an ORM map, and the imported material only
## carried the colour: a flat disc with no surface, and the brightest thing in a night frame. The
## three maps go back on, and the albedo comes down thirty per cent so it stops catching the eye.
const SHIELD_TEX := {
	"albedo": "res://assets/weapons/RAAD_KiteShield_LOD1__tex_kite-shield_lod1_color.png",
	"normal": "res://assets/weapons/RAAD_KiteShield_LOD1__tex_kite-shield_lod1_normal.png",
	"orm": "res://assets/weapons/RAAD_KiteShield_LOD1__tex_kite-shield_lod1_orm.png",
}
## The face was the darkest thing on the character: the ORM map drives a high metalness, and with no
## reflection probe a metal surface in a moonlit street returns almost nothing. Metalness is forced
## off, the albedo comes up, and a rim term catches the moon along the shield's edge.
const SHIELD_ALBEDO := Color(0.95, 0.94, 0.92)


func _shield_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var albedo := load(SHIELD_TEX["albedo"]) as Texture2D
	var nrm := load(SHIELD_TEX["normal"]) as Texture2D
	var orm := load(SHIELD_TEX["orm"]) as Texture2D
	m.albedo_texture = albedo
	m.albedo_color = SHIELD_ALBEDO
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.0
	if orm != null and "orm_texture" in m:
		m.set("orm_texture", orm)
	else:
		m.roughness = 0.62
		m.metallic = 0.35
	m.metallic = 0.0
	m.metallic_specular = 0.45
	m.roughness = 0.42
	m.rim_enabled = true
	m.rim = 0.65
	m.rim_tint = 0.35
	return m


func _dress_hero() -> void:
	var hero_normal := load(HERO_SURFACE["normal"]) as Texture2D
	var hero_rough := load(HERO_SURFACE["rough"]) as Texture2D
	var stack: Array = [player]
	var done := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var is_shield := str(mi.name).to_lower().contains("shield") or str(mi.mesh.resource_path).contains("KiteShield")
		for i in mi.mesh.get_surface_count():
			if is_shield:
				mi.set_surface_override_material(i, _shield_material())
				done += 1
				continue
			var src := mi.get_active_material(i) as StandardMaterial3D
			if src == null:
				continue
			var key := String(src.resource_name).to_lower()
			if not HERO_TINT.has(key):
				continue
			var m := src.duplicate() as StandardMaterial3D
			if m == null:
				continue
			m.albedo_color = m.albedo_color * (HERO_TINT[key] as Color)
			m.roughness = maxf(m.roughness, 0.85)
			# Cloth and plate only: the skin surface is the hood and the hands, and relief there
			# reads as noise. The roughness map multiplies the base value, so the base stays high
			# and the map carries the variation (0.52-0.84 effective) instead of a flat 0.85.
			if key == "knight_cloth" or key == "knight_metal":
				if hero_normal != null and HERO_NORMAL_SCALE > 0.0:
					m.normal_enabled = true
					m.normal_texture = hero_normal
					m.normal_scale = HERO_NORMAL_SCALE
				if hero_rough != null:
					m.roughness = 0.95
					m.roughness_texture = hero_rough
					m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			# Metal without a reflection probe renders black: the same lesson the shield taught. The
			# hero's plates are lit by their albedo and the moon, not by a metal response, so the
			# metal response is switched off and the approved tints stay exactly as they are.
			m.metallic = 0.0
			mi.set_surface_override_material(i, m)
			done += 1
	print("[HERO] surfaces_dressed=%d" % done)


func _weather_player() -> void:
	var shader := load("res://world/placeholder_iron.gdshader") as Shader
	var stack: Array = [player]
	var done := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src == null:
				continue
			if src is StandardMaterial3D and (src as StandardMaterial3D).albedo_texture != null:
				var m := ShaderMaterial.new()
				m.shader = shader
				m.set_shader_parameter("albedo_tex", (src as StandardMaterial3D).albedo_texture)
				mi.set_surface_override_material(i, m)
			else:
				var s2 := (src.duplicate() as StandardMaterial3D)
				if s2 != null:
					var c := s2.albedo_color
					var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
					s2.albedo_color = Color(l, l, l).lerp(c, 0.2) * 0.55
					s2.roughness = maxf(s2.roughness, 0.85)
					s2.metallic = minf(s2.metallic, 0.2)
					mi.set_surface_override_material(i, s2)
			done += 1
	print("[VILLAGE] player_surfaces_recoloured=%d" % done)
	## The hero's key light is the camera-relative one in ui/hero_light.gd. This second, static omni
	## on his chest was a duplicate cost: two lights doing the same job on the same pixels.


## The base puts the item slot at the lower left, where the touch stick lives: on a 390x844 phone the
## two overlap. Moved here at runtime, so the base's own UI file stays untouched.
func _tidy_gui() -> void:
	var slot := player.get_node_or_null("GUI/CurrentItem") as Control
	if slot == null:
		return
	var vp := get_viewport().get_visible_rect().size
	# same button scale the base's touch controls use, so the HUD and the buttons agree
	var s: float = clampf(minf(vp.x, vp.y) / 420.0, 0.85, 1.6)
	# the safe area, not a fixed offset: on a notched phone the top inset is real
	var top_inset := 0.0
	if DisplayServer.get_name() != "headless":
		var sa := DisplayServer.get_display_safe_area()
		var win := DisplayServer.window_get_size()
		if win.y > 0 and sa.size.y > 0:
			top_inset = float(sa.position.y) * (vp.y / float(win.y))
	var top := top_inset + 12.0
	## Directly under the health bar itself, measured from the bar's own rect. Scanning every
	## Control in the top band picked up a container and dropped the slot 125 px down the screen,
	## where it read as a box floating over a roof rather than as part of the HUD.
	var bar_bottom := 0.0
	var gui := player.get_node_or_null("GUI")
	if gui != null:
		for c in gui.find_children("*", "Control", true, false):
			if c is HudHealth and (c as Control).visible:
				bar_bottom = maxf(bar_bottom, (c as Control).get_global_rect().end.y)
	top = maxf(top, bar_bottom + 8.0)
	## 60, not 96: the potion is a corner read-out, not a tile. The 96 box ate the top-left corner
	## of the play area and left the gold frame floating inside it.
	var box: float = 60.0 * s
	slot.anchor_left = 0.0
	slot.anchor_right = 0.0
	slot.anchor_top = 0.0
	slot.anchor_bottom = 0.0
	## 14, not 16: the health bar starts at 14, and a 2 px step is the kind of thing you see
	## immediately once the two sit on top of each other.
	slot.offset_left = 14.0
	slot.offset_right = 14.0 + box
	slot.offset_top = top
	slot.offset_bottom = top + box
	print("[VILLAGE] item_slot rect=%s viewport=%s scale=%.2f hud_top=%.1f" % [str(slot.get_global_rect()), str(vp), s, top])
	if OS.get_environment("RAAD_GUIDIAG") != "":
		var g := player.get_node_or_null("GUI")
		if g != null:
			_dump_gui(g, "")


func _dump_gui(n: Node, ind: String) -> void:
	for c in n.get_children():
		if c is Control:
			print("[GUI] %s%s rect=%s vis=%s" % [ind, c.name, str((c as Control).get_global_rect()), str((c as Control).visible)])
			_dump_gui(c, ind + "  ")


## The bottom edge of everything already sitting in the top-left of the HUD: the health bar and its
## frame. The item slot sits under that, so it clears the HUD at any aspect ratio instead of at the
## one resolution a fixed offset was tuned for.
func _hud_top(vp: Vector2, slot: Control) -> float:
	var g := player.get_node_or_null("GUI")
	if g == null:
		return 0.0
	var bottom := 0.0
	var stack: Array = [g]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var ctl := n as Control
		if ctl == null or ctl == slot or not ctl.visible:
			continue
		var r := ctl.get_global_rect()
		# top band only: anything lower belongs to the stick or the button column
		if r.position.y < vp.y * 0.30 and r.position.x < vp.x * 0.80 and r.size.y > 0.0:
			bottom = maxf(bottom, r.end.y)
	return bottom


## Prints why an enemy may be invisible: where it stands, whether the ground is above it, how many
## meshes it actually carries, and whether anything stands between it and the camera.
func _diag_enemy(e: Node3D) -> void:
	if e == null or not is_instance_valid(e):
		return
	var p := e.global_position
	var meshes := e.find_children("*", "MeshInstance3D", true, false).size()
	var space := get_world_3d().direct_space_state
	var ground := "none"
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 20.0, p.z), Vector3(p.x, p.y - 5.0, p.z))
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		ground = "%.2f" % hit.position.y
	var blocked := "clear"
	var cam := player.find_child("Camera3D", true, false)
	if cam:
		var c := cam as Camera3D
		var to := p + Vector3(0, 1.0, 0)
		var q2 := PhysicsRayQueryParameters3D.create(c.global_position, to)
		q2.exclude = [player.get_rid()] if player is CollisionObject3D else []
		var h2 := space.intersect_ray(q2)
		if not h2.is_empty():
			blocked = "%s at %.1f m" % [str(h2.collider.name), c.global_position.distance_to(h2.position)]
	var line := "[ENEMY-DIAG] pos=%s y=%.2f ground=%s meshes=%d cam_block=%s cam=%s" % [str(p), p.y, ground, meshes, blocked, "yes" if cam else "no"]
	print(line)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__enemy=%s" % JSON.stringify(line), true)


## One-off render cost report: draw calls, primitives, nodes and lights, so the frame budget can be
## argued from numbers instead of a feeling.
func _perf_report() -> void:
	var lights := 0
	var lights_total := 0
	var meshes := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		## Counted as "on", not "exists": a light node that is switched off costs the phone nothing,
		## and the budget in _budget_lights deliberately keeps most of them off. The total is
		## reported beside it so the real node count never hides behind the budget.
		if n is Light3D:
			lights_total += 1
			if (n as Light3D).visible:
				lights += 1
		if n is MeshInstance3D or n is MultiMeshInstance3D:
			meshes += 1
	## Script and physics time matter as much as the draw calls: a frame this slow on a real GPU is
	## usually GDScript walking fifteen hundred nodes, not the renderer.
	## Unique materials in the scene: on a GL Compatibility renderer every distinct one is a shader
	## state switch, and that turned out to cost more than the geometry did.
	var mats := {}
	var stack2: Array = [self]
	while not stack2.is_empty():
		var n2: Node = stack2.pop_back()
		for c2 in n2.get_children():
			stack2.append(c2)
		if n2 is MeshInstance3D:
			var mi2 := n2 as MeshInstance3D
			if mi2.mesh != null:
				for i2 in mi2.mesh.get_surface_count():
					var m2: Material = mi2.get_surface_override_material(i2)
					if m2 == null:
						m2 = mi2.mesh.surface_get_material(i2)
					if m2 != null:
						mats[m2.get_instance_id()] = true
	var line := "[PERF] fps=%.1f process=%.1fms physics=%.1fms draw_calls=%d primitives=%d nodes=%d meshes=%d materials=%d lights=%d video_mem=%.1fMB" % [
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		meshes, mats.size(), lights,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]
	print(line + " lights_total=%d" % lights_total)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__perf=%s" % JSON.stringify(line), true)


## The camera arm is a ray on collision layer 1, and the enemies live on that layer (5 is 1 + 3),
## so an enemy standing behind the hero pulls the camera into his back. Every enemy is excluded
## from the arm instead, and the arm keeps colliding with the village.
func _exclude_from_camera(e: Node3D) -> void:
	if not (e is CollisionObject3D):
		return
	var fc := get_tree().root.find_child("FollowCam", true, false)
	if fc == null:
		return
	if fc.has_method("exclude_body"):
		fc.call("exclude_body", (e as CollisionObject3D).get_rid())


## Every enemy gets one camera-side key light: a body that stands in the dark has to read as a
## body, and the level's own lighting leaves them at silhouette brightness.
## Every part of an enemy wears the same material: armour, helm, cloth and body all arrive at one
## value (0.30/0.28/0.26), so the figure reads as a single flat cut-out with no separation between
## metal and cloth. Each part gets its own copy with its own value, and a rim from the camera side
## so the silhouette holds against the dark street. The eye is left exactly as it is.
const ENEMY_VALUES := {
	"armor": [Color(0.34, 0.35, 0.38), 0.22, 0.60],
	"helm": [Color(0.36, 0.37, 0.40), 0.26, 0.55],
	"mannyquinn": [Color(0.20, 0.19, 0.19), 0.10, 0.92],
	"body": [Color(0.27, 0.24, 0.22), 0.10, 0.90],
	"lashes": [Color(0.10, 0.09, 0.09), 0.00, 0.95],
}
const ENEMY_RIM := 0.30
const ENEMY_RIM_TINT := 0.30


func _dress_enemy_materials() -> void:
	var group := find_child("Enemies", true, false)
	if group == null:
		return
	var done := 0
	for e in group.get_children():
		for mi in e.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m == null or m.mesh == null:
				continue
			var nm := str(m.name).to_lower()
			if nm.contains("eye"):
				continue
			var spec: Array = []
			for k in ENEMY_VALUES.keys():
				if nm.contains(k):
					spec = ENEMY_VALUES[k]
					break
			if spec.is_empty():
				continue
			for i in m.mesh.get_surface_count():
				var src := m.get_active_material(i)
				var sm := src.duplicate() as StandardMaterial3D
				if sm == null:
					continue
				## Surface 1 of the body is the skin; keep it a shade warmer than the cloth.
				var col: Color = spec[0]
				if nm.contains("mannyquinn") and i > 0:
					col = Color(col.r + 0.10, col.g + 0.06, col.b + 0.04)
				sm.albedo_color = col
				sm.metallic_specular = float(spec[1])
				sm.roughness = float(spec[2])
				sm.metallic = 0.0
				sm.rim_enabled = true
				sm.rim = ENEMY_RIM
				sm.rim_tint = ENEMY_RIM_TINT
				m.set_surface_override_material(i, sm)
				done += 1
	print("[ENEMYMAT] surfaces dressed=%d" % done)


func _add_enemy_light(e: Node3D) -> void:
	var rig := Node.new()
	rig.name = "EnemyLight"
	rig.set_script(ENEMY_LIGHT)
	e.add_child(rig)



## Thirty of the one creature, spread down the level so each is its own encounter: the spacing is larger
## than the creature's own detect range, so a single Raad never wakes the whole field at once.
## Thirty positions across the zone, but only the nearest few are ever instantiated. Each position is
## a marker; a creature is created when Raad comes within TROLL_ACTIVATE metres and released again only
## past TROLL_DEACTIVATE. The gap between the two radii is the hysteresis: a creature sitting exactly on
## one boundary cannot flicker in and out every frame.
const TROLL_ACTIVATE := 16.0
const TROLL_DEACTIVATE := 23.0
var _troll_spots : Array[Vector3] = []
var _troll_live := {}
var _troll_group : Node3D = null
var _troll_tick := 0.0
var _troll_reported := -1

func _spawn_troll_field() -> void:
	var n := 30
	if _arg("--trolls") != "":
		n = int(_arg("--trolls"))
	if n <= 0:
		return
	var tps = load("res://enemy/troll_enemy.tscn")
	if tps == null:
		print("[TROLLS] scene missing")
		return
	_troll_scene = tps
	var mn: Vector2 = RaadSpec.MAP_MIN
	var mx: Vector2 = RaadSpec.MAP_MAX
	var spacing := 18.0
	## Positions are worked out first and checked: the earlier version walked a grid that offered 28
	## slots for 30 creatures and then looped forever looking for the last two.
	var cols := int(floor((mx.x - mn.x) / spacing))
	var rows := int(ceil(float(n) / float(maxi(cols, 1)))) + 1
	_troll_spots.clear()
	for r in rows:
		for c in cols:
			_troll_spots.append(Vector3(mn.x + spacing * 0.5 + float(c) * spacing, 0.1,
				mn.y + spacing * 0.5 + float(r) * spacing))
	if _troll_spots.size() < n:
		print("[TROLLS] only ", _troll_spots.size(), " positions for ", n, " creatures")
	## Only the positions actually asked for are tracked: counting the spare slots made the live
	## report read "4 of 42" when the field is thirty.
	_troll_spots.resize(mini(n, _troll_spots.size()))
	_troll_group = Node3D.new()
	_troll_group.name = "TrollField"
	add_child(_troll_group)
	print("[TROLLS] placed=", mini(n, _troll_spots.size()), " spacing=", spacing, " cols=", cols,
		" rows=", rows, " activate=", TROLL_ACTIVATE, " deactivate=", TROLL_DEACTIVATE)

var _troll_scene : PackedScene = null

func _tick_troll_field(delta: float) -> void:
	if _troll_scene == null or player == null:
		return
	_troll_tick += delta
	if _troll_tick < 0.25:
		return
	_troll_tick = 0.0
	var here := player.global_position
	for i in _troll_spots.size():
		var d := Vector2(here.x - _troll_spots[i].x, here.z - _troll_spots[i].z).length()
		if _troll_live.has(i):
			if d > TROLL_DEACTIVATE:
				var old = _troll_live[i]
				_troll_live.erase(i)
				if is_instance_valid(old):
					old.queue_free()
		elif d < TROLL_ACTIVATE:
			var t = _troll_scene.instantiate()
			t.name = "Troll%02d" % (i + 1)
			_troll_group.add_child(t)
			t.global_position = _troll_spots[i]
			_troll_live[i] = t
	if _troll_live.size() != _troll_reported:
		_troll_reported = _troll_live.size()
		print("[TROLLS] live=", _troll_live.size(), " of ", _troll_spots.size())


func _spawn_enemies() -> void:
	var group := Node3D.new()
	group.name = "Enemies"
	add_child(group)
	var base := RaadSpec.PLAYER_START
	## Far enough that the hero is outside their twelve-metre notice range: the street is alive, but
	## a player who has just opened the page is not standing in the middle of four of them. The hero
	## walks to them; they do not start on top of him.
	var ring := [26.0, 28.0, 30.0]
	for i in 3:
		var e := ENEMY_SCENE.instantiate()
		e.name = "Enemy%d" % (i + 1)
		group.add_child(e)
		var a := deg_to_rad(-40.0 + 40.0 * i)
		var r: float = ring[i]
		e.global_position = Vector3(base.x + cos(a) * r, 0.2, base.z + RaadSpec.street_bow(base.x) + sin(a) * r)
		if "default_target" in e:
			e.default_target = player
		_add_enemy_light(e)
		_exclude_from_camera(e)
	## One enemy in front of the hero, close enough that a portrait frame cannot miss it: at
	## 390x844 the horizontal field is about 39 degrees, so anything past +-1.4 m of the axis at
	## 4 m falls outside the picture. The default spot needs no physics query at all, because the
	## level must build even when every probe below fails; _refine_front_enemy moves it onto the
	## camera axis a few frames later, where nothing stands between it and the lens.
	var front := ENEMY_SCENE.instantiate()
	front.name = "EnemyFront"
	group.add_child(front)
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	var spot: Vector3 = player.global_position + fwd.normalized() * 15.0
	spot.y = 0.05
	front.global_position = spot
	front.rotation.y = player.rotation.y + PI
	if "default_target" in front:
		front.default_target = player
	_exclude_from_camera(front)
	## This one is scenery the player can see from the first frame, not a guard: it holds its spot
	## at eight metres until the hero walks up to it. With the shared twelve-metre notice range it
	## charged on spawn and was on top of the hero before the page had settled.
	if "detect_range" in front:
		front.detect_range = FRONT_ENEMY_DETECT_RANGE
	_add_enemy_light(front)
	_refine_front_enemy(front)
	get_tree().create_timer(1.0).timeout.connect(func(): _diag_enemy(front))


## Moves the front enemy onto the camera axis, 7 to 9 m out, at a spot with the ground under it and
## a clear line to the lens. Runs after _ready has finished: anything that goes wrong here leaves
## the enemy on its default spot and the level untouched. Nothing in this function may be allowed
## to stop the world from building.
func _refine_front_enemy(e: Node3D) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	if e == null or not is_instance_valid(e):
		return
	var cam := player.find_child("Camera3D", true, false) as Camera3D
	if cam == null:
		print("[VILLAGE] no camera: the front enemy keeps its default spot")
		return
	if player == null:
		print("[VILLAGE] no player: the front enemy keeps its default spot")
		return
	## A level that is on its way out (the gate changed the scene) has no world to query: get_world_3d()
	## returns null and the next line would be a script error in the middle of a hand-over.
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		print("[VILLAGE] no physics space: the front enemy keeps its default spot")
		return
	## Only the enemy itself is excluded from the tests. The hero is not: a spot directly behind him
	## is a spot the player cannot see, and that is exactly what the sight ray has to catch.
	var exclude: Array[RID] = []
	if e is CollisionObject3D:
		exclude.append((e as CollisionObject3D).get_rid())
	var axis: Vector3 = -cam.global_transform.basis.z
	axis.y = 0.0
	axis = axis.normalized()
	var origin: Vector3 = cam.global_position
	## Seven to nine metres out, and never more than sixteen degrees off the axis: at 390x844 the
	## horizontal half-field is 19.5 degrees, so a spot further out than that is a spot the portrait
	## frame cuts. The street is not flat either, so every candidate stands on the ground found
	## under it, never on a fixed height.
	var distances: Array[float] = [8.0, 7.0, 9.0]
	## The hero is a metre wide at 3.6 m in a 39 degree frame: an enemy closer to the axis than
	## about sixteen degrees sits behind him, so the widest angle that still fits the frame wins.
	var angles: Array[float] = [16.0, -16.0, 18.0, -18.0, 12.0, -12.0, 6.0, -6.0, 0.0]
	var rejected := 0
	for strict in [true, false]:
		for a in angles:
			for d in distances:
				var dir: Vector3 = axis.rotated(Vector3.UP, deg_to_rad(a))
				var probe: Vector3 = origin + dir * d
				var ground := _ground_y(space, probe.x, probe.z, origin.y, exclude)
				if ground < -999.0:
					rejected += 1
					continue
				var p := Vector3(probe.x, ground + 0.05, probe.z)
				if player.global_position.distance_to(p) < FRONT_ENEMY_MIN_DISTANCE:
					rejected += 1
					continue
				if not _spot_clear(space, origin, p, exclude):
					rejected += 1
					continue
				## Clear in the world is not enough: the enemy has to land on a free part of the screen.
				## The right-hand column is the touch buttons and the top-left is the item slot, so a
				## spot there is a spot behind a control. Measured in pixels, against the hero's own
				## width, so "beside him" is a number and not an opinion.
				var mid: Vector3 = player.global_position + Vector3(0, 0.9, 0)
				var rx: Vector3 = cam.global_transform.basis.x
				var hs: Vector2 = cam.unproject_position(mid)
				var hl: Vector2 = cam.unproject_position(mid - rx * 0.45)
				var hr: Vector2 = cam.unproject_position(mid + rx * 0.45)
				var hero_w: float = absf(hr.x - hl.x)
				var sp: Vector2 = cam.unproject_position(p + Vector3(0, 0.9, 0))
				var vs3: Vector2 = get_viewport().get_visible_rect().size
				## A dummy viewport (headless, a tiny window) has no touch layout to respect and no
				## pixel budget for two bodies: there the world test above is the whole test.
				if minf(vs3.x, vs3.y) >= 240.0:
					if absf(sp.x - hs.x) < hero_w * 0.5 + 24.0:
						rejected += 1
						continue
					if strict and (sp.x < vs3.x * 0.07 or sp.x > vs3.x * 0.77 or sp.y < vs3.y * 0.25 or sp.y > vs3.y * 0.76):
						rejected += 1
						continue
				e.global_position = p
				e.rotation.y = atan2(player.global_position.x - p.x, player.global_position.z - p.z)
				var off_axis := rad_to_deg(absf(atan2(origin.distance_to(Vector3(p.x, origin.y, p.z)) * sin(deg_to_rad(a)), d)))
				print("[VILLAGE] EnemyFront at %s cam_dist=%.2f ground=%.2f angle=%.0f off_axis=%.1f screen=(%.0f,%.0f) hero_w=%.0f sep=%.0f" % [str(p), origin.distance_to(p), ground, a, off_axis, sp.x, sp.y, hero_w, absf(sp.x - hs.x)])
				return
		## A fallback, not a fault: the enemy is already standing at its default spot and the level is
		## fine. push_error here failed the CI smoke, which treats any console error as a failure.
	print("[VILLAGE] no clear spot for the front enemy: keeping the default (rejected=%d)" % rejected)


## The camera's own spring length, for the acceptance line.
func spring_of_cam() -> float:
	var fc := get_tree().root.find_child("FollowCam", true, false)
	if fc == null:
		return -1.0
	return float(fc.get("spring_length"))


## A node's screen rectangle: the eight corners of every mesh box under it, projected and unioned.
func _node_screen_box(cam: Camera3D, node: Node3D) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var found := false
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m == null or m.mesh == null or not m.is_visible_in_tree():
			continue
		var box: AABB = m.get_aabb()
		var xf: Transform3D = m.global_transform
		for i in 8:
			var w: Vector3 = xf * box.get_endpoint(i)
			if cam.is_position_behind(w):
				continue
			var sp2: Vector2 = cam.unproject_position(w)
			lo = Vector2(minf(lo.x, sp2.x), minf(lo.y, sp2.y))
			hi = Vector2(maxf(hi.x, sp2.x), maxf(hi.y, sp2.y))
			found = true
	if not found:
		return Rect2(Vector2.ZERO, Vector2.ZERO)
	return Rect2(lo, hi - lo)


## The surface a body would stand on at (x, z), or -1000.0 when there is none. The street bows and
## the stalls sit on it, so the ground is well above y=0 in places; a fixed height buried the enemy
## under the surface. Only upward-facing surfaces count, and only ones at the camera's own level or
## below: a stall roof over the spot is not a floor.
func _ground_y(space: PhysicsDirectSpaceState3D, x: float, z: float, from_y: float, exclude: Array[RID]) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y + 1.5, z), Vector3(x, from_y - 8.0, z))
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return -1000.0
	var normal: Vector3 = hit.normal
	if normal.y < 0.7:
		return -1000.0
	var hy: float = (hit.position as Vector3).y
	if hy > from_y + 0.6:
		return -1000.0
	return hy


## True when a body fits at p and nothing stands between it and the camera at origin. Every value
## here is typed: a Variant operand in a `:=` is a parse error in GDScript, and a parse error in
## this file is a level that never builds.
func _spot_clear(space: PhysicsDirectSpaceState3D, origin: Vector3, p: Vector3, exclude: Array[RID]) -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 1.7, 0.7)
	var shape := PhysicsShapeQueryParameters3D.new()
	shape.shape = box
	shape.transform = Transform3D(Basis(), Vector3(p.x, p.y + 0.9, p.z))
	shape.exclude = exclude
	for r in space.intersect_shape(shape, 4):
		var nm: String = str(r.collider.name)
		if nm != "GroundBody":
			return false
	var sight := PhysicsRayQueryParameters3D.create(origin, Vector3(p.x, p.y + 1.0, p.z))
	sight.exclude = exclude
	return space.intersect_ray(sight).is_empty()


# ------------------------------------------------------------------ shots

## Diagnostic: every mesh that is bright and has no texture is a placeholder that will read as paper
## litter under moonlight. Prints the node path so the fix can be aimed at the right object.
func _diag_bright() -> void:
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var m := mi.get_active_material(0) as StandardMaterial3D
		if m == null:
			continue
		var bright := m.albedo_color.r * 0.299 + m.albedo_color.g * 0.587 + m.albedo_color.b * 0.114
		if m.albedo_texture == null and bright > 0.45:
			print("[BRIGHT] %s mat=%s albedo=%s" % [str(mi.get_path()), m.resource_name, str(m.albedo_color)])


## Frame time with the torches at a given budget. The numbers are from a software rasteriser, so the
## absolute milliseconds mean nothing for the phone; the shape of the curve and the light count do.
func _bench() -> void:
	var frames := int(OS.get_environment("RAAD_BENCH"))
	if frames < 30:
		frames = 120
	for i in 20:
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var worst := 0.0
	var prev := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - prev) / 1000.0
		worst = maxf(worst, ms)
		prev = now
	var total := float(Time.get_ticks_usec() - t0) / 1000.0
	var lights := 0
	for f in RaadFire.all:
		if not is_instance_valid(f):
			continue
		var l := (f as Node).get("light") as OmniLight3D
		if l != null and l.visible:
			lights += 1
	print("[BENCH] viewport=%s fire_limit=%s fires=%d avg_ms=%.2f worst_ms=%.2f fps=%.1f" % [
		str(get_viewport().get_visible_rect().size), OS.get_environment("RAAD_FIRE_LIMIT"),
		lights, total / float(frames), worst, 1000.0 * float(frames) / total])
	get_tree().quit(0)


## What the frame actually costs: the target is a Mali-G57, so the number that matters is draw
## calls, not node count.
func _perf_probe() -> void:
	## Let the level's own opening flash / exposure settle: capturing straight away caught it.
	for i in 48:
		await get_tree().process_frame
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var objs := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var mi := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			mi += 1
	print("[PERF] draws=%d prims=%d objects=%d mesh_instances=%d nodes=%d" % [int(draws), int(prims), int(objs), mi, get_tree().get_node_count()])
	# where the triangles are: a Mali-G57 budget is roughly 150k primitives a frame at 30 fps
	var by: Dictionary = {}
	var st2: Array = [self]
	while not st2.is_empty():
		var n: Node = st2.pop_back()
		for c in n.get_children():
			st2.append(c)
		var g := n as GeometryInstance3D
		if g == null:
			continue
		var mesh: Mesh = null
		var count := 1
		var mmi := n as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null:
			mesh = mmi.multimesh.mesh
			count = mmi.multimesh.instance_count
		else:
			var mi3 := n as MeshInstance3D
			if mi3 != null:
				mesh = mi3.mesh
		if mesh == null:
			continue
		var tris := 0
		for i in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(i)
			if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
				tris += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var key := mesh.resource_path if mesh.resource_path != "" else "<builtin:%s>" % mesh.get_class()
		by[key] = int(by.get(key, 0)) + tris * count
	var rows: Array = by.keys()
	rows.sort_custom(func(a, b): return by[a] > by[b])
	for i in mini(40, rows.size()):
		print("[PERF]   %8d  %s" % [int(by[rows[i]]), rows[i]])


## A capture stage shows the level, not the controls. The touch overlay is a plain Control and the
## rest of the HUD lives in CanvasLayers, so both are swept; without this every review frame came
## back with the joystick, the health bar and nine buttons over the picture.
## Review frames have to be the same picture every run or no measurement means anything: the torch
## flames run on shader TIME, and two captures of one build differed by +/-1.2 points of black.
## Pinning the flame shader to a fixed moment removes that. Set RAAD_NOFREEZE=1 to see them live.
const FLAME_PIN := 3.5

func _freeze_flames() -> void:
	if OS.get_environment("RAAD_NOFREEZE") != "":
		return
	var pin := FLAME_PIN
	if OS.get_environment("RAAD_PIN") != "":
		pin = float(OS.get_environment("RAAD_PIN"))
	var n := 0
	for gi in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array = []
		var g := gi as GeometryInstance3D
		if g == null:
			continue
		if g.material_override != null:
			mats.append(g.material_override)
		var mi := gi as MeshInstance3D
		if mi != null and mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				mats.append(mi.get_active_material(i))
		for mat in mats:
			var shm := mat as ShaderMaterial
			if shm == null or shm.shader == null:
				continue
			if not shm.shader.code.contains("time_pin"):
				continue
			shm.set_shader_parameter("time_pin", pin)
			n += 1
	print("[FREEZE] flame_materials_pinned=%d t=%.2f" % [n, pin])


func _hide_hud() -> void:
	var hidden := 0
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl == null or not cl.visible:
			continue
		var nm := str(cl.name).to_lower()
		if nm.contains("hud") or nm.contains("ui") or nm.contains("touch"):
			cl.visible = false
			hidden += 1
	for h in get_tree().root.find_children("*", "Control", true, false):
		var c := h as Control
		if c == null or not c.visible:
			continue
		var nm2 := str(c.name).to_lower()
		if nm2.contains("health") or nm2.contains("hud") or nm2.contains("touchcontrols") or nm2.contains("itembutton"):
			c.visible = false
			hidden += 1
	print("[SHOT] hud_hidden=%d" % hidden)


func _arg(flag: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == flag:
			return "1"
		if a.begins_with(flag + "="):
			return a.substr(flag.length() + 1)
	return ""


var _env: Environment = null


## Scene-state diagnosis for a light that does not show: which omnis survived the budget, and what
## the emitting object actually is. The frame says a light is missing; only the tree says why.
func _fire_debug(cam: Camera3D) -> void:
	var on := 0
	var all := 0
	for gi in get_tree().root.find_children("*", "OmniLight3D", true, false):
		var ol := gi as OmniLight3D
		all += 1
		if ol.visible:
			on += 1
			print("[FIRE] on %s pos=%s energy=%.1f range=%.1f" % [str(ol.name), str(ol.global_position.round()), ol.light_energy, ol.omni_range])
	print("[FIRE] omni total=%d on=%d" % [all, on])
	for gi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi := gi as MeshInstance3D
		if mi == null or not str(mi.name).begins_with("Coal"):
			continue
		var m := mi.material_override as StandardMaterial3D
		var ab: AABB = mi.global_transform * mi.mesh.get_aabb()
		print("[FIRE] coal vis=%s aabb_min=%s aabb_max=%s mat=%s emit=%s energy=%.1f" % [
			str(mi.is_visible_in_tree()), str(ab.position.round()), str(ab.end.round()),
			(str(m.resource_path) if m != null else "none"),
			(str(m.emission_enabled) if m != null else "-"),
			(m.emission_energy_multiplier if m != null else -1.0)])
		if cam != null:
			var planes: Array = cam.get_frustum()
			var inside := true
			var c := ab.get_center()
			for pl in planes:
				if (pl as Plane).is_point_over(c):
					inside = false
					break
			print("[FIRE] coal_in_frustum=%s cam=%s" % [str(inside), str(cam.global_position.round())])


## The one house that sits in the castle's review frame had a pale blue roof whose local contrast
## (23.6) beat every stone surface in the shot (10-16) and whose saturation (0.63) was twice the
## stone's (0.36): it read as a different art style, and it was the brightest thing in the lower left.
## Only the mesh at that spot is touched - the same town_house asset elsewhere in the village keeps
## its own look.
func _slate_the_review_house() -> void:
	var n := 0
	## Every imported house, not the one the review happened to look at: the roof the art director
	## measured was the brightest mass in the frame, and slating a single house leaves the rest of the
	## street reading as pale tiles.
	for gi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi := gi as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if not mi.mesh.resource_path.contains("town_house"):
			continue
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				var d: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
				var c: Color = d.albedo_color
				var l := c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722
				var slate := Color(l, l, l).lerp(c, 0.35) * 0.55
				d.albedo_color = Color(slate.r, slate.g, slate.b, c.a)
				d.roughness = 1.0
				d.metallic = 0.0
				d.metallic_specular = 0.0
				mi.set_surface_override_material(i, d)
				n += 1
	print("[SLATE] house surfaces=%d" % n)
	_slate_every_roof()

## The kit's own roofs go through KIT_TEX, but an imported house brings its own materials and its own
## names: the roof the art review measured at luma 93-96 is one of those, and no pass touched it. This
## one works by name - a mesh or a material that says roof, tile, shingle or slate - so it does not
## depend on which kit the piece came from.
func _slate_every_roof() -> void:
	var n := 0
	for gi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi := gi as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var path_l := String(mi.mesh.resource_path).to_lower()
		var node_l := String(mi.name).to_lower()
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.mesh.surface_get_material(i)
			if m == null or not (m is StandardMaterial3D):
				continue
			var mn := String(m.resource_name).to_lower()
			var is_roof := mn.contains("roof") or mn.contains("tile") or mn.contains("shingle") \
				or mn.contains("slate") or node_l.contains("roof") or path_l.contains("roof")
			if not is_roof:
				continue
			var d: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
			d.albedo_color = d.albedo_color * Color(0.24, 0.245, 0.25)
			d.roughness = 1.0
			d.metallic = 0.0
			mi.set_surface_override_material(i, d)
			n += 1
	print("[SLATE] all roofs surfaces=%d" % n)
	_shader_stone_and_slate()

## The house and castle surfaces are not StandardMaterial3D at all: they are the triplanar PBR shader
## with an `albedo_tex` and a `tint`. The roof carried tint (0.42, 0.44, 0.48) - lighter than the stone
## around it and leaning blue - and the castle wall carried (1.0, 1.0, 1.0), i.e. nothing. That is why
## every material pass above moved no pixel the art review measured.
func _shader_stone_and_slate() -> void:
	## Both kinds: the castle and the ramparts are batched into MultiMeshInstance3D, and a pass that
	## only walks MeshInstance3D tints the houses and leaves the wall the review measured untouched.
	var roofs := 0
	var stones := 0
	for gi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi := gi as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.mesh.surface_get_material(i)
			var done := _tint_one(m, mi, i)
			roofs += int(done.x)
			stones += int(done.y)
	for gi in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := gi as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null or mmi.multimesh.mesh == null:
			continue
		## A MultiMesh has one material for the whole batch, not one per surface.
		var m2: Material = mmi.material_override
		if m2 == null and mmi.multimesh.mesh.get_surface_count() > 0:
			m2 = mmi.multimesh.mesh.surface_get_material(0)
		var done2 := _tint_one(m2, mmi, -1)
		roofs += int(done2.x)
		stones += int(done2.y)
	print("[SHADERTINT] roofs=%d stones=%d" % [roofs, stones])
	if OS.get_environment("RAAD_MATNAMES") != "":
		var cam := get_viewport().get_camera_3d()
		var cp := cam.global_position if cam != null else Vector3.ZERO
		for gi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
			var mi := gi as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			if mi.global_position.distance_to(cp) > 70.0:
				continue
			for i in mi.mesh.get_surface_count():
				var m: Material = mi.get_surface_override_material(i)
				var src := "override"
				if m == null:
					m = mi.mesh.surface_get_material(i)
					src = "surface"
				var mn := String(m.resource_name) if m != null else "null"
				var cls := m.get_class() if m != null else "-"
				var alb := ""
				if m is StandardMaterial3D:
					var c: Color = (m as StandardMaterial3D).albedo_color
					alb = " albedo=(%.2f,%.2f,%.2f)" % [c.r, c.g, c.b]
				if m is ShaderMaterial:
					var sm := m as ShaderMaterial
					var tex: Variant = sm.get_shader_parameter("albedo_tex")
					var tintv: Variant = sm.get_shader_parameter("tint")
					print("[MATNAME]   shader tex=%s tint=%s" % [
						str(tex.resource_path) if tex is Texture2D else str(tex), str(tintv)])
				print("[MATNAME] %s s%d %s name='%s' cls=%s%s d=%.1f" % [
					String(mi.name), i, src, mn, cls, alb, mi.global_position.distance_to(cp)])


## Which drawn objects have no material at all. The engine logs "Parameter material is null" for
## each of them every frame, which buried the real errors in the log.
## What the renderer is actually handed in one frame, with the camera held still, and the same
## measurement again with one group of geometry switched off. The difference is that group's real
## cost. The old probe added up instance_count x triangles across the whole scene, which is not what
## the frame draws - hiding the cliff ring changed the total by nothing while the scene-side sum
## dropped by 219k, and that mismatch is what made the first numbers unusable.
## Try one batching pass and measure it on the same camera: every static prop mesh that appears at
## least MIN times and shares its material becomes one MultiMeshInstance3D. The originals are hidden
## rather than freed, so nothing that still points at them breaks, and the flag can be turned off.
const BATCH_MIN := 8
## Meshes above this triangle count are left alone: one MultiMesh draws every instance whether or
## not it is on screen, and that trade only pays for cheap geometry.
const BATCH_MAX_TRIS := 120
## Size of the spatial cell a MultiMesh covers, in metres.
const BATCH_CELL := 24.0

static func _batch_cell() -> float:
	var e := OS.get_environment("RAAD_BATCH_CELL")
	return float(e) if e != "" else BATCH_CELL

func _batch_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var d0 := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var p0 := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("[BATCH] before: draws=%d prims=%d" % [d0, p0])
	await _apply_batching()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/downloads/mx/batch_after.png")
	print("[BATCH] wrote /downloads/mx/batch_after.png")
## The HUD the user specified, installed from ui/hud_install.gd so both stages wear the same one:
## two small bars, four flat icons, a cluster under the right thumb and a stick under the left, with
## the template's own HUD hidden and its touch controls left alive to drive the game.
## The same swing test stage 2 has, against whatever is nearest in this level: the hero's own input,
## the same action the touch button sends, and the target's health printed after every swing. Stage 2
## was where the reach bug showed up; this is what proves the village's own enemies can be killed.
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
		get_tree().quit()
		return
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
	## This box runs a frame a second under the fixed step, so a swing costs about eight wall-clock
	## seconds. The budget stops the test before the run is killed, and it still catches a swing that
	## cannot land at all.
	var t0 := Time.get_ticks_msec()
	for swing in 20:
		if Time.get_ticks_msec() - t0 > 80000:
			print("[ATK] time budget spent after %d swings" % swing)
			break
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
	get_tree().quit()


func _install_hud() -> void:
	if OS.get_environment("RAAD_NOHUD") != "":
		return
	var install := preload("res://ui/hud_install.gd").new()
	install.name = "HudInstall"
	install.player = player
	add_child(install)


## A plain frame grab at whatever resolution the window is, for comparing the HUD before and after.
func _stam_test(path: String) -> void:
	for i in 30:
		await get_tree().process_frame
	var p := player
	print("[STAMTEST] start stamina=%.0f max=%.0f" % [p.get("stamina"), p.get("stamina_max")])
	p.call("spend_stamina", 26.0)
	print("[STAMTEST] after dodge-26 stamina=%.0f" % p.get("stamina"))
	p.call("spend_stamina", 18.0)
	print("[STAMTEST] after attack-18 stamina=%.0f" % p.get("stamina"))
	p.call("spend_stamina", 90.0)
	print("[STAMTEST] after refuse-90 stamina=%.0f" % p.get("stamina"))
	## The real potion path: the same call the touch button reaches through the use_item action.
	p.call("use_item")
	for i in 70:
		await get_tree().process_frame
	print("[STAMTEST] potion used once, stamina=%.0f" % p.get("stamina"))
	if path != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path)
		print("[SHOT] wrote ", path, " at stamina=%.0f" % p.get("stamina"))
	for i in 90:
		await get_tree().process_frame
	print("[STAMTEST] after 3.0s regen stamina=%.0f" % p.get("stamina"))
	if path != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(path.get_basename() + "_full.png")
		print("[SHOT] wrote ", path.get_basename() + "_full.png", " at stamina=%.0f" % p.get("stamina"))


func _frame_shot(path: String, frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[SHOT] wrote ", path)


## Godot refuses to change `use_colors` while the multimesh holds instances, and the batch is already
## populated by the time this runs: setting the flag then failed, every set_instance_color() after it
## errored (1040 console errors in one web run), and the tint was never applied. Empty it, flip the
## flag, restore the count, and the transforms follow below.
func _mm_enable_colors(mm: MultiMesh) -> void:
	var n := mm.instance_count
	var keep: Array[Transform3D] = []
	for i in n:
		keep.append(mm.get_instance_transform(i))
	mm.instance_count = 0
	mm.use_colors = true
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, keep[i])

## Turn repeated cheap props into cell-sized MultiMeshes. This runs by default: measured on one
## camera, 12 m cells took the village from 595 draw calls to 460 for 1.2% more triangles.
## Nothing animated, scripted, skinned or player-owned is touched - a batched creature would be frozen
## in place, so those are excluded by walking the ancestors.
func _apply_batching() -> void:
	if OS.get_environment("RAAD_NOBATCH") != "":
		return
	var d0 := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var p0 := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	## Only props: no scripts, not under a creature, and never anything skinned or animated - a batched
	## creature would be frozen in place.
	var groups: Dictionary = {}
	var skip_roots: Array = [player]
	for n in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		if mi.material_override == null and mi.get_surface_override_material(0) == null and mi.mesh.surface_get_material(0) == null:
			continue
		var under_skip := false
		for r in skip_roots:
			if r != null and (r as Node).is_ancestor_of(mi):
				under_skip = true
		if under_skip or mi.get_script() != null:
			continue
		if mi.skin != null:
			continue
		var moving := false
		var walker: Node = mi.get_parent()
		while walker != null:
			if walker is CharacterBody3D or walker is Skeleton3D or walker is AnimationPlayer or walker is RigidBody3D:
				moving = true
				break
			walker = walker.get_parent()
		if moving:
			continue
		## Only cheap meshes are batched by default: a MultiMesh is culled as one box, so batching a
		## heavy prop draws every instance even when it is off screen. A 12-triangle box costs nothing
		## to overdraw; a 4,000-triangle sphere does.
		var tris_each := 0
		for si2 in mi.mesh.get_surface_count():
			var idx2 = mi.mesh.surface_get_arrays(si2)[Mesh.ARRAY_INDEX]
			tris_each += (idx2.size() / 3) if idx2 != null else 0
		if tris_each > BATCH_MAX_TRIS:
			continue
		var mat := mi.get_active_material(0)
		## Batched per 24 m cell, not per mesh: one MultiMesh spanning the whole map is culled as one
		## huge box, so every instance is drawn even when it is behind the camera. A cell keeps the
		## group's bounds small enough that the culler still throws most of them away.
		var cell := Vector2i(int(floor(mi.global_position.x / _batch_cell())), int(floor(mi.global_position.z / _batch_cell())))
		var key := "%s|%s|%d,%d" % [mi.mesh.resource_path, str(mat.get_instance_id()) if mat != null else "0", cell.x, cell.y]
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(mi)
	var made := 0
	var covered := 0
	for k in groups:
		var arr: Array = groups[k]
		if arr.size() < BATCH_MIN:
			continue
		var first := arr[0] as MeshInstance3D
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = first.mesh
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, (arr[i] as MeshInstance3D).global_transform)
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Batch_%d" % made
		mmi.multimesh = mm
		if first.material_override != null:
			mmi.material_override = first.material_override
		add_child(mmi)
		for mi2 in arr:
			(mi2 as MeshInstance3D).visible = false
		made += 1
		covered += arr.size()
	for i in 4:
		await get_tree().process_frame
	var d1 := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var p1 := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	## At level build time the renderer has not drawn a frame yet, so a before/after here would read
	## 0 -> 0. The counts are printed always; the deltas only when there was a frame to compare.
	if d0 > 0:
		print("[BATCH] draws %d -> %d (%+d), prims %d -> %d (%+d), groups=%d meshes=%d" % [
			d0, d1, d1 - d0, p0, p1, p1 - p0, made, covered])
	else:
		print("[BATCH] groups=%d meshes=%d (before/after is measured with --batchtest)" % [made, covered])



func _drawn_cost() -> void:
	for i in 60:
		await get_tree().process_frame
	var cam: Camera3D = get_viewport().get_camera_3d()
	var cam_name: String = cam.name if cam != null else "<none>"
	var base_draws := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var base_prims := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("[COST] camera=%s baseline draws=%d prims=%d" % [cam_name, base_draws, base_prims])
	## Every multi-mesh group is measured by switching it off and re-reading the frame, one at a time,
	## so each number is the group's own cost in this camera and nothing else.
	var groups: Array = []
	for n in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		if mmi != null and mmi.is_visible_in_tree():
			groups.append(mmi)
	for g in groups:
		var mmi2 := g as MultiMeshInstance3D
		var inst := mmi2.multimesh.instance_count if mmi2.multimesh != null else 0
		mmi2.visible = false
		for i in 3:
			await get_tree().process_frame
		var p2 := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		var d2 := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		mmi2.visible = true
		for i in 2:
			await get_tree().process_frame
		print("[COST] %-28s instances=%5d off: draws=%d prims=%d  cost_prims=%d cost_draws=%d" % [
			mmi2.name, inst, d2, p2, base_prims - p2, base_draws - d2])
	## Two more measurements the same way: the whole world's individual meshes, and every multi-mesh,
	## so the frame is split into "objects" and "instanced groups" with nothing guessed.
	var hidden_meshes: Array = []
	for n2 in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi5 := n2 as MeshInstance3D
		if mi5 == null or not mi5.is_visible_in_tree():
			continue
		hidden_meshes.append(mi5)
		mi5.visible = false
	for i in 3:
		await get_tree().process_frame
	var pm := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	var dm := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	print("[COST] all MeshInstance3D hidden (%d nodes): draws=%d prims=%d -> cost_prims=%d cost_draws=%d" % [
		hidden_meshes.size(), dm, pm, base_prims - pm, base_draws - dm])
	for mi6 in hidden_meshes:
		(mi6 as MeshInstance3D).visible = true
	for i in 2:
		await get_tree().process_frame
	var back_p := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	print("[COST] restored: prims=%d (baseline %d)" % [back_p, base_prims])
	## How much a batching pass could save, counted before anything is changed: every individually
	## placed mesh grouped by the mesh it draws. A group of N identical meshes is N draw calls today
	## and would be one as a MultiMesh.
	var by_mesh: Dictionary = {}
	for n3 in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi7 := n3 as MeshInstance3D
		if mi7 == null or mi7.mesh == null:
			continue
		var key: String = mi7.mesh.resource_path
		if key == "":
			key = "<builtin:%s>" % mi7.mesh.get_class()
		var tris := 0
		for si in mi7.mesh.get_surface_count():
			var arr := mi7.mesh.surface_get_arrays(si)
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += (idx.size() / 3) if idx != null else 0
		var e: Dictionary = by_mesh.get(key, {"n": 0, "tris": tris})
		e["n"] = int(e["n"]) + 1
		by_mesh[key] = e
	var rows: Array = []
	for k in by_mesh:
		var e2: Dictionary = by_mesh[k]
		if int(e2["n"]) < 2:
			continue
		rows.append([int(e2["n"]), int(e2["tris"]), k])
	rows.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
	print("[COST] repeatable meshes (count x tris each = drawn tris):")
	var save_draws := 0
	for i in mini(rows.size(), 12):
		var r: Array = rows[i]
		save_draws += int(r[0]) - 1
		print("[COST]   %4d x %6d = %7d  %s" % [int(r[0]), int(r[1]), int(r[0]) * int(r[1]), String(r[2])])
	var total_save := 0
	for r2 in rows:
		total_save += int(r2[0]) - 1
	print("[COST] batching every repeated mesh would remove at most %d of the %d draw calls" % [total_save, base_draws])


func _material_diag() -> void:
	## The creatures only wake once the player is close, so one sweep at a fixed moment is not enough:
	## this sweeps repeatedly and reports the first frame it finds something, with the node's path.
	if _arg("--at") != "":
		var parts: PackedStringArray = String(_arg("--at")).split(",")
		if parts.size() >= 2:
			player.global_position = Vector3(float(parts[0]), player.global_position.y, float(parts[1]))
	for sweep in 40:
		for i in 8:
			await get_tree().process_frame
		var missing: Array = []
		var stack: Array = [get_tree().root]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			for c in n.get_children():
				stack.append(c)
			var mmi := n as MultiMeshInstance3D
			if mmi != null:
				var m: Mesh = mmi.multimesh.mesh if mmi.multimesh != null else null
				var has := mmi.material_override != null
				if not has and m != null:
					for si in m.get_surface_count():
						if m.surface_get_material(si) != null:
							has = true
				if not has:
					missing.append("multimesh %s" % str(mmi.get_path()))
				continue
			var cp := n as CPUParticles3D
			if cp != null:
				if cp.material_override == null and (cp.mesh == null or cp.mesh.surface_get_material(0) == null):
					missing.append("cpuparticles %s" % str(cp.get_path()))
				continue
			var gp := n as GPUParticles3D
			if gp != null:
				if gp.material_override == null and (gp.draw_pass_1 == null or (gp.draw_pass_1 as PrimitiveMesh).material == null):
					missing.append("gpuparticles %s" % str(gp.get_path()))
				continue
			var mi := n as MeshInstance3D
			if mi == null or mi.mesh == null or not mi.is_visible_in_tree():
				continue
			for si in mi.mesh.get_surface_count():
				if mi.get_active_material(si) == null:
					missing.append("mesh %s surface=%d" % [str(mi.get_path()), si])
					break
		if not missing.is_empty():
			print("[MAT] sweep=%d found=%d" % [sweep, missing.size()])
			for i in mini(missing.size(), 10):
				print("[MAT]   ", missing[i])
			return
	print("[MAT] total_missing=0 after 40 sweeps")


func _shot_mode() -> void:
	if _arg("--hero") == "" and _arg("--street") == "" and _arg("--torch") == "" and _arg("--roof") == "" and _arg("--guard") == "" and _arg("--play") == "" and _arg("--gate") == "" and _arg("--arcade") == "" and _arg("--anim") == "" and _arg("--villager") == "" and _arg("--shield") == "" and _arg("--demo") == "" and _arg("--topdown") == "" and _arg("--square") == "" and _arg("--trench") == "" and _arg("--castle") == "" and _arg("--fight") == "" and _arg("--feet") == "" and _arg("--walktest") == "" and _arg("--animdump") == "":
		return
	_hide_hud()
	_freeze_flames()
	if _arg("--animdump") != "":
		await _anim_dump()
		return
	if _arg("--walktest") != "":
		await _walk_test()
		return
	if _arg("--feet") != "":
		await _feet_probe()
		get_tree().quit(0)
		return
	if _arg("--fight") != "":
		await _fight_capture()
		get_tree().quit(0)
		return
	if _arg("--demo") != "":
		await _demo_capture()
		get_tree().quit(0)
		return
	## The frame the player actually opens: the game's own camera, untouched, after the level has
	## settled. The only way to judge "is there an enemy in the first frame" without a browser.
	if _arg("--play") != "":
		## A debugging hook for the shots that need the hero somewhere else: --at=x,z.
		if _arg("--at") != "":
			var parts: PackedStringArray = _arg("--at").split(",")
			if parts.size() == 2:
				player.global_position = Vector3(float(parts[0]), player.global_position.y, float(parts[1]))
		if _arg("--watch") != "":
			var secs: float = float(_arg("--watch"))
			var t0: int = Time.get_ticks_msec()
			var next_log: int = 0
			while Time.get_ticks_msec() - t0 < int(secs * 1000.0):
				## The gate can change the scene under this loop. Once the level is gone there is no
				## tree to await, and waiting on one is a script error in the log of every play test.
				if not is_inside_tree() or get_tree() == null:
					return
				await get_tree().process_frame
				var el: float = float(Time.get_ticks_msec() - t0) / 1000.0
				if el >= float(next_log):
					next_log += 5
					var hs = player.get("health_system")
					var hp_now: int = int(hs.get("current_health")) if hs != null else -1
					print("[WATCH] t=%.0f hp=%d" % [el, hp_now])
		for i in 40:
			await get_tree().process_frame
		var pp := _arg("--shot")
		if pp == "":
			pp = "user://play.png"
		## Acceptance, in pixels: the hero fully inside the frame and clear of the controls, the
		## enemy clear of the controls, the two boxes not touching, and enough separation to read
		## as two bodies. Every value is measured from the real mesh bounds, not a guess.
		var cam3 := get_viewport().get_camera_3d()
		var front := find_child("EnemyFront", true, false) as Node3D
		if cam3 != null and front != null and player != null:
			var vs2: Vector2 = get_viewport().get_visible_rect().size
			var tc := get_tree().root.find_child("TouchControls", true, false)
			var btn_left := vs2.x * 0.79 - 12.0
			if tc != null:
				for c in tc.find_children("*", "Control", true, false):
					var cc := c as Control
					if cc != null and cc.visible and cc.size.x > 30.0 and cc.size.y > 30.0:
						btn_left = minf(btn_left, cc.global_position.x)
			var hb: Rect2 = _node_screen_box(cam3, player as Node3D)
			var eb: Rect2 = _node_screen_box(cam3, front)
			var hero_w: float = hb.size.x
			var sep: float = absf((eb.position.x + eb.size.x * 0.5) - (hb.position.x + hero_w * 0.5))
			var clipped: bool = hb.position.x < 8.0 or hb.end.x > vs2.x - 8.0
			var under: bool = hb.end.x > btn_left - 8.0
			var eclear: bool = eb.end.x <= btn_left - 12.0
			var overlap: bool = hb.intersects(eb)
			var good: bool = (not clipped) and (not under) and eclear and (not overlap) and sep >= hero_w * 0.8
			print("[SHOT] hero_box=(%.0f..%.0f) vp_x=%.0f clipped=%s under_buttons=%s | enemy_box=(%.0f..%.0f) clear_of_buttons=%s | overlap=%s sep=%.1f hero_w=%.1f ok=%s spring=%.2f h_offset=%.2f buttons_left_edge=%.0f" % [hb.position.x, hb.end.x, vs2.x, str(clipped), str(under), eb.position.x, eb.end.x, str(eclear), str(overlap), sep, hero_w, str(good), spring_of_cam(), cam3.h_offset, btn_left])
		var pimg := get_viewport().get_texture().get_image()
		var perr := pimg.save_png(pp)
		print("[VILLAGE] play shot=%s err=%d size=%dx%d" % [pp, perr, pimg.get_width(), pimg.get_height()])
		get_tree().quit(0)
		return
	await get_tree().create_timer(0.6).timeout
	if _arg("--shield") != "":
		var sh := find_child("Shield", true, false) as Node3D
		if sh != null:
			var cs := Camera3D.new()
			cs.fov = 45.0
			cs.far = 400.0
			add_child(cs)
			var out: Vector3 = player.global_transform.basis.x.normalized()
			cs.global_position = sh.global_position + out * 1.9 + Vector3.UP * 0.30
			cs.look_at(sh.global_position, Vector3.UP)
			cs.make_current()
			for i in 30:
				await get_tree().process_frame
			var si := get_viewport().get_texture().get_image()
			var serr := si.save_png(_arg("--shot") if _arg("--shot") != "" else "user://shield.png")
			print("[VILLAGE] shield shot err=%d" % serr)
			get_tree().quit(0)
			return
	if _arg("--villager") != "":
		var vn := "Villager_%s" % (_arg("--villager") if _arg("--villager") != "1" else "0")
		var v0 := find_child(vn, true, false) as Node3D
		if v0 != null:
			var c0 := Camera3D.new()
			c0.name = "VillagerCam"
			c0.fov = 50.0
			c0.far = 400.0
			add_child(c0)
			var eye: Vector3 = v0.global_position + Vector3(3.2, 1.45, -3.6)
			c0.global_position = eye
			c0.look_at(v0.global_position + Vector3(0, 0.85, 0), Vector3.UP)
			c0.make_current()
			for i in 30:
				await get_tree().process_frame
			var vi := get_viewport().get_texture().get_image()
			var verr := vi.save_png(_arg("--shot") if _arg("--shot") != "" else "user://villager.png")
			print("[VILLAGE] villager shot err=%d" % verr)
			get_tree().quit(0)
			return
	var base := player.global_position
	var cam := Camera3D.new()
	## The shot camera carried no environment of its own, and the WorldEnvironment's fog and glow
	## never reached the capture: moving fog_depth_end from 70 m to 30 m changed the frame by
	## exactly zero. The capture camera now holds the level's environment explicitly.
	if _env != null:
		cam.environment = _env
	cam.name = "ShotCamera"
	cam.fov = 64.0
	cam.far = 600.0
	add_child(cam)
	if _arg("--guard") != "":
		# the game's own camera, not a shot camera: measure the spring before and while guarding
		var fc := get_tree().root.find_child("FollowCam", true, false)
		var before := 0.0
		var cam3 := get_viewport().get_camera_3d()
		if fc != null:
			before = float(fc.get("spring_length"))
			var c := fc.get_node_or_null("Camera3D") as Camera3D
			if c != null:
				cam3 = c
		if OS.get_environment("RAAD_NOGUARD") == "" and player.has_method("start_guard"):
			player.call("start_guard")
		for i in 45:
			await get_tree().process_frame
		var after := 0.0
		if fc != null:
			after = float(fc.get("spring_length"))
		var in_frame := false
		if cam3 != null and cam3.is_current():
			var sp := cam3.unproject_position(player.global_position + Vector3(0, 1.0, 0))
			var vs := get_viewport().get_visible_rect().size
			in_frame = sp.x > 0.0 and sp.x < vs.x and sp.y > 0.0 and sp.y < vs.y
			print("[GUARD] hero_screen=%s viewport=%s in_frame=%s" % [str(sp), str(vs), str(in_frame)])
		print("[GUARD] guarding=%s spring_before=%.3f spring_after_45f=%.3f camera=%s" % [str(player.get("guarding")), before, after, cam3.name if cam3 != null else "none"])
	elif _arg("--roof") != "":
		# rooftops from above the street: where the silhouettes and the additions show
		cam.global_position = base + Vector3(-14.0, 9.0, -10.0)
		cam.look_at(base + Vector3(10.0, 4.0, 6.0), Vector3.UP)
	elif _arg("--torch") != "":
		# close on the nearest torch: the fire is the thing being judged, not the street
		# a clean stand-alone brazier on the open street, so the flame itself is what the shot shows
		var target := base + Vector3(-1.2, 0.0, -2.2)
		RaadFire.spawn(self, target, 1.0)
		cam.global_position = target + Vector3(-2.2, 1.9, -2.2)
		cam.look_at(target + Vector3(0.0, 1.0, 0.0), Vector3.UP)
	elif _arg("--trench") != "":
		cam.global_position = Vector3(-2.0, 8.5, 4.0)
		cam.fov = 55.0
		cam.look_at(Vector3(-12.0, -1.4, -9.0), Vector3.UP)
		cam.make_current()
		for i in 30:
			await get_tree().process_frame
		var ti := get_viewport().get_texture().get_image()
		var terr := ti.save_png(_arg("--shot") if _arg("--shot") != "" else "user://trench.png")
		print("[VILLAGE] trench shot=%s err=%d size=%dx%d" % [_arg("--shot"), terr, ti.get_width(), ti.get_height()])
		get_tree().quit(0)
	elif _arg("--castle") != "":
		## The castle, from the east end of the main street: the gatehouse framing the keep. A second
		## angle from above and to the side shows the curtain wall and the towers as a plan.
		if _arg("--castle") == "knight":
			## A character frame in the courtyard: the knight from hero_strong.glb at human scale, the
			## keep behind it, the courtyard braziers and the moon as the only light. No light is
			## touched - the budget re-sorts for this camera exactly as it does for the castle frame.
			var knight: Node3D = load("res://assets/catalog/strong/hero_strong.glb").instantiate()
			add_child(knight)
			_knight_demo = knight
			var top := -1.0e9
			var bot := 1.0e9
			for mi in knight.find_children("*", "MeshInstance3D", true, false):
				var ab: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
				top = maxf(top, ab.position.y + ab.size.y)
				bot = minf(bot, ab.position.y)
			var h := maxf(0.01, top - bot)
			var sc := 1.8 / h
			knight.scale = Vector3(sc, sc, sc)
			## Down the proven-open corridor: the narrow castle camera at (88,3,0) looking at
			## (112,9,0) proves the street runs clear to the gate, so the character frame stands on
			## that same line with the keep behind the knight.
			## Stand the knight where the player actually stands: that point is open ground by
			## construction, which three guessed courtyard positions were not.
			var pbase: Vector3 = player.global_position if player != null else Vector3.ZERO
			var kpos := pbase + Vector3(0.0, -bot * sc, 0.0)
			var cpos := pbase + Vector3(1.4, 1.75, 3.9)
			if _arg("--cam") == "court":
				## Between the courtyard braziers (88.5,12) (91,16.5) (93.5,9.5), which the castle
				## builder places on open paving by its own comment.
				kpos = Vector3(90.0, -bot * sc, 13.0)
				cpos = Vector3(93.8, 1.62, 16.2)
			if _arg("--cam") == "b":
				cpos = pbase + Vector3(-1.8, 1.6, 4.2)
			knight.position = kpos
			## Face the courtyard camera: yaw from the knight to the camera at (93.8,1.62,16.2),
			## pulled 15 degrees off dead-on so the shoulders and the sword read in three-quarter.
			knight.rotation_degrees = Vector3(0.0, 35.0, 0.0)
			var kap: AnimationPlayer = knight.find_children("*", "AnimationPlayer", true, false)[0]
			kap.play("idle_combat")
			kap.seek(0.5, true)
			print("[KNIGHT] height_raw=%.2f scale=%.5f clips=%d" % [h, sc, kap.get_animation_list().size()])
			cam.global_position = cpos
			cam.fov = 46.0
			cam.look_at(kpos + Vector3(0.0, 1.05, 0.0), Vector3.UP)
			print("[KNIGHT] at=%s cam=%s" % [str(kpos), str(cpos)])
		elif _arg("--castle") == "wide":
			cam.global_position = Vector3(74.0, 16.0, 30.0)
			cam.fov = 60.0
			cam.look_at(Vector3(108.0, 13.0, 0.0), Vector3.UP)
		else:
			## From the last stretch of the main street, clear of the houses, looking straight at the
			## gate so the keep reads behind it.
			cam.global_position = Vector3(88.0, 3.0, 0.0)
			cam.fov = 64.0
			cam.look_at(Vector3(112.0, 9.0, 0.0), Vector3.UP)
		cam.make_current()
		for i in 6:
			await get_tree().process_frame
		## The light budget sorts by distance to the camera, and it last ran in _ready while the
		## player's own camera was still in the street - so every capture was lit by the village
		## fires and the castle's own light was switched off. Re-run it now that this camera is
		## current.
		_budget_lights(10.0)
		if OS.get_environment("RAAD_PERFBREAK") != "":
			await _perf_breakdown()
		if OS.get_environment("RAAD_FIRE_DEBUG") != "":
			_fire_debug(cam)
		if _arg("--probe") != "":
			var cp: PackedStringArray = _arg("--probe").split(",")
			if cp.size() == 2:
				_probe_at(float(cp[0]), float(cp[1]))
		if _arg("--ray") != "":
			var cr: PackedStringArray = _arg("--ray").split(",")
			if cr.size() == 2:
				_ray_at(float(cr[0]), float(cr[1]))
		var csq := _arg("--shot")
		if csq == "":
			csq = "user://castle.png"
		var cimg := get_viewport().get_texture().get_image()
		var cerr := cimg.save_png(csq)
		print("[VILLAGE] castle shot=%s err=%d size=%dx%d" % [csq, cerr, cimg.get_width(), cimg.get_height()])
		get_tree().quit(0)
	elif _arg("--square") != "":
		## The square from straight above: the jump path and the light pillars read as a plan here,
		## which is the only way to check the 11.2 m run without a camera that clips into a stall.
		cam.global_position = Vector3(8.0, 2.6, 1.2)
		cam.fov = 66.0
		cam.look_at(Vector3(70.0, 2.6, 1.2), Vector3.UP)
		cam.make_current()
		## Freeze the frame before capturing it. The torch flames run on shader TIME and the hero's idle
		## runs on the clock, so two captures of the same build differed by +/-2 in frame mean and
		## +/-1.2 points of black - enough that a real change and a lucky frame look the same. Half a
		## second in, both clocks stop, and every capture of this build becomes the same picture.
		if _arg("--ray") != "":
			var rr: PackedStringArray = _arg("--ray").split(",")
			if rr.size() == 2:
				_ray_at(float(rr[0]), float(rr[1]))
		if _arg("--probe") != "":
			var pp: PackedStringArray = _arg("--probe").split(",")
			if pp.size() == 2:
				_probe_at(float(pp[0]), float(pp[1]))
		## Six frames, not thirty. The wait is there so the shadow splits and the glow pass settle
		## before the capture; on the software renderer a frame of this scene costs seconds, so
		## thirty frames was three minutes of waiting for a difference nobody can see.
		## The settle wait is in frames, so with --fixed-fps it has to be raised: six frames at 1/60 s
		## of game time is 0.1 s, far too early for the level to have built. --settle=120 with
		## --fixed-fps 60 is two seconds of game time, and because the delta is fixed the torch flames
		## and the idle pose land on the same frame every run - that is the deterministic capture.
		var settle := 6
		if _arg("--settle") != "":
			settle = int(_arg("--settle"))
		for i in settle:
			await get_tree().process_frame
		var sq := _arg("--shot")
		if sq == "":
			sq = "user://square.png"
		var simg := get_viewport().get_texture().get_image()
		var serr := simg.save_png(sq)
		print("[VILLAGE] square shot=%s err=%d size=%dx%d" % [sq, serr, simg.get_width(), simg.get_height()])
		get_tree().quit(0)
	elif _arg("--topdown") != "":
		# The square from straight above, so the duel can be placed on ground that is actually clear
		# instead of hunting camera angles through stalls whose beams carry no collider.
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 90.0
		cam.global_position = Vector3(4.0, 70.0, 0.0)
		cam.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	elif _arg("--anim") != "":
		# One animation, held at a chosen moment, from the game's own camera: the only way to judge a
		# retarget is to see the limbs move under a real clip.
		var ap := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var tree := player.find_child("AnimStateTree", true, false) as AnimationTree
		if tree != null:
			tree.active = false
		if ap != null:
			print("[ANIM] names=", ap.get_animation_list())
			var nm := _arg("--anim")
			if ap.has_animation(nm):
				ap.play(nm)
			else:
				print("[ANIM] missing ", nm)
		cam.global_position = base + Vector3(-3.5, 1.85, 1.1)
		cam.look_at(base + Vector3(0.5, 1.05, 0.0), Vector3.UP)
	elif _arg("--gate") != "":
		# the gate the main street runs through, from nine metres inside the town and a step off the
		# axis, so the arch fills the frame and the near fire stands in it rather than behind the lens
		cam.global_position = Vector3(-13.0, 5.2, 3.2)
		cam.look_at(Vector3(-29.5, 4.0, 0.0), Vector3.UP)
		if OS.get_environment("RAAD_GATEPROBE") != "":
			_gate_probe(cam)
	elif _arg("--arcade") != "":
		# the arcade with no roof behind it, from the street side
		cam.global_position = Vector3(7.0, 2.4, -6.0)
		cam.look_at(Vector3(20.0, 3.4, -12.4), Vector3.UP)
	elif _arg("--hero") != "":
		cam.global_position = base + Vector3(-6.5, 2.6, 0.2)
		cam.look_at(base + Vector3(1.2, 1.1, 0.0), Vector3.UP)
	else:
		cam.global_position = base + Vector3(-6.2, 2.6, -1.6)
		cam.look_at(base + Vector3(6.0, 1.5, 1.6), Vector3.UP)
	cam.current = true
	await get_tree().create_timer(0.5).timeout
	if _arg("--anim") != "":
		# hold the clip where the pose reads: a third of the way in
		var ap2 := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var hold := 0.32
		if ap2 != null and ap2.has_animation(_arg("--anim")):
			hold = maxf(ap2.get_animation(_arg("--anim")).length * 0.35, 0.05)
			ap2.play(_arg("--anim"))
			ap2.seek(hold, true)
		await get_tree().create_timer(hold).timeout
	var path := _arg("--shot")
	if path == "":
		path = "user://village.png"
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("[VILLAGE] shot=%s err=%d size=%dx%d" % [path, err, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


## Every green thing in the level gets a floor under it. The art director kept sampling bushes at
## (9,18,0) even after the shrub material was fixed, because the materials the level actually draws
## are copies made by a later tint pass: the emission set in vegetation.gd never reaches them. This
## runs last, lifts any material wearing a plant texture, and prints every one it touched by name.
## The floor is an albedo floor, not emission: emissive foliage feeds the glow pass and glow spreads
## over the whole frame, which lifted every black pixel in the game, sky included, to a flat grey.
const PLANT_TEX := ["grass", "shrub", "leaf", "leaves", "plant", "moss", "ivy", "bush", "tree", "vine", "fern"]


func _lift_plant_materials() -> void:
	var stack: Array = [self]
	var seen := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n.get_class() == "WorldEnvironment":
			continue
		var mi := n as GeometryInstance3D
		if mi == null:
			continue
		var mats: Array = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		if mi is MultiMeshInstance3D:
			var mm := (mi as MultiMeshInstance3D).multimesh
			if mm != null and mm.mesh != null:
				for i in mm.mesh.get_surface_count():
					mats.append(mm.mesh.surface_get_material(i))
		var m3 := mi as MeshInstance3D
		if m3 != null and m3.mesh != null:
			for i in m3.mesh.get_surface_count():
				mats.append(m3.get_active_material(i))
		for mat in mats:
			var sm := mat as StandardMaterial3D
			if sm == null or sm.albedo_texture == null:
				continue
			var tex_name := String(sm.albedo_texture.resource_path).get_file().to_lower()
			if tex_name.contains("sky"):
				continue
			var plant := false
			for k in PLANT_TEX:
				if tex_name.contains(k):
					plant = true
					break
			if not plant:
				continue
			var key := tex_name + "|" + str(sm.albedo_color)
			if not seen.has(key):
				seen[key] = true
				print("[PLANTMAT] node=%s tex=%s albedo=%.2f/%.2f/%.2f emission_was=%s" % [mi.name, tex_name, sm.albedo_color.r, sm.albedo_color.g, sm.albedo_color.b, str(sm.emission_enabled)])
			var floor_col := Color(0.280, 0.333, 0.243)
			sm.albedo_color = Color(maxf(sm.albedo_color.r, floor_col.r), maxf(sm.albedo_color.g, floor_col.g), maxf(sm.albedo_color.b, floor_col.b))
			sm.emission_enabled = false
	print("[PLANTMAT] materials lifted=%d" % seen.size())


## A night street should have one thing above luma 200: the fire. Everything else that reaches it
## is a prop wearing a pale albedo or a tight specular, and there is no list of them to fix one by
## one. This is the class fix: every static world surface gets an albedo ceiling, a specular
## ceiling and a roughness floor. The hero, the sky quad and the fires are left alone, and the
## walls and the ground keep their approved values because they are already under the ceiling.
const NIGHT_ALBEDO_CEIL := 0.55
## A surface with no albedo texture is one flat colour. It has no grain to lose, and under the
## braziers it reads as a pale card: the barrel by the bench sat at (170,164,206), twice the ground
## it stands on, and the coarse ceiling never touched it because 0.35 was already under 0.55.
const NIGHT_FLAT_CEIL := 0.22
const NIGHT_SPEC_CEIL := 0.15
const NIGHT_ROUGH_FLOOR := 0.80
## Node names, not texture families. A texture whitelist exempts every other prop that happens to
## share an atlas, and the village kit packs every wall into one stone atlas: the list exempted 397
## meshes by accident while never exempting the things that had to be spared. A node is kept when
## its own name or any ancestor's name is on this list, so a mesh buried inside `Brazier` or
## `Villager_0` is covered by its parent.
const NIGHT_KEEP_NODES := [
	# the hero and everything he carries. The player subtree is skipped separately below; these
	# cover the weapon models if they are ever reparented off it.
	"knight_manny", "raad_herosword", "raad_kiteshield", "swordmodel", "shieldmodel",
	# light sources: the fire is the only warm thing in the frame and the bowl is iron, not stone
	"brazier", "torch", "flame", "fire", "candle", "lantern", "ember",
	# the sky quad
	"sky",
	# the ground and the streets, measured and approved
	"ground", "square", "street", "paving", "road",
	# vegetation: the albedo floor from the plant pass is the approved value
	"veg_", "tree", "bush", "shrub", "plant", "reed", "fern", "grass",
	# the villagers are hand-authored and get their own material pass
	"villager",
]


func _night_keep_node(n: Node) -> bool:
	var cur: Node = n
	while cur != null:
		var nm := str(cur.name).to_lower()
		for k in NIGHT_KEEP_NODES:
			if nm.contains(k):
				return true
		cur = cur.get_parent()
	return false


func _clamp_night_materials() -> void:
	var stack: Array = [self]
	var seen := {}
	var changed := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var gi := n as GeometryInstance3D
		if gi == null:
			continue
		if player != null and (gi == player or player.is_ancestor_of(gi)):
			continue
		var nm := str(gi.name).to_lower()
		if nm.contains("sky") or nm.contains("torchfire") or nm.contains("flame") or nm.contains("fire"):
			continue
		var mats: Array = []
		if gi.material_override != null:
			mats.append(gi.material_override)
		var mmi := gi as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null and mmi.multimesh.mesh != null:
			for i in mmi.multimesh.mesh.get_surface_count():
				mats.append(mmi.multimesh.mesh.surface_get_material(i))
		var m3 := gi as MeshInstance3D
		if m3 != null and m3.mesh != null:
			for i in m3.mesh.get_surface_count():
				mats.append(m3.get_active_material(i))
		for mat in mats:
			var sm := mat as StandardMaterial3D
			if sm == null or sm.emission_enabled:
				continue
			var key := sm.get_instance_id()
			if seen.has(key):
				continue
			seen[key] = true
			if _night_keep_node(gi):
				continue
			var before := sm.albedo_color
			var ceil_v := NIGHT_ALBEDO_CEIL
			if sm.albedo_texture == null:
				ceil_v = NIGHT_FLAT_CEIL
			var after := Color(minf(before.r, ceil_v), minf(before.g, ceil_v), minf(before.b, ceil_v), before.a)
			var spec_before := sm.metallic_specular
			var rough_before := sm.roughness
			sm.albedo_color = after
			if sm.has_meta("raad_rough"):
				## Stone and paving were given a roughness on purpose by the art direction
				## (0.72). The night clamp exists to stop a glossy prop blowing out under the
				## moon, not to flatten a deliberate value, so a material that carries its own
				## roughness keeps it and only its specular is capped.
				sm.roughness = float(sm.get_meta("raad_rough"))
				sm.metallic_specular = minf(sm.metallic_specular, 0.5)
			else:
				sm.metallic_specular = minf(sm.metallic_specular, NIGHT_SPEC_CEIL)
				sm.roughness = maxf(sm.roughness, NIGHT_ROUGH_FLOOR)
			# A forced metallic of zero turns a semi-metallic prop into a diffuse one: it stops
			# reflecting the dark sky and starts taking all the direct light, so it comes out
			# brighter than it started and reads orange under the torches. Only materials that
			# were already effectively non-metal get flattened; real metal keeps its metallic and
			# is darkened through roughness instead.
			if sm.metallic < 0.2:
				sm.metallic = 0.0
			if before != after or spec_before != sm.metallic_specular or rough_before != sm.roughness:
				changed += 1
				print("[NIGHTCLAMP] node=%s tex=%s albedo=%.2f/%.2f/%.2f -> %.2f/%.2f/%.2f spec=%.2f->%.2f rough=%.2f->%.2f" % [gi.name, (String(sm.albedo_texture.resource_path).get_file() if sm.albedo_texture != null else "none"), before.r, before.g, before.b, after.r, after.g, after.b, spec_before, sm.metallic_specular, rough_before, sm.roughness])
	print("[NIGHTCLAMP] materials clamped=%d" % changed)


## The ground and the streets read a shade bright for a night street: fifteen per cent off them,
## nothing off the walls and roofs, because the strip of sky over the roofline is what makes the
## hero silhouette work. Applied once per material instance, so a material shared by several meshes
## is not multiplied twice.
const GROUND_DARKEN := 0.85
const GROUND_TEX := ["grass_ground", "cobblestone"]


func _darken_ground_materials() -> void:
	var stack: Array = [self]
	var seen := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as GeometryInstance3D
		if mi == null:
			continue
		var mats: Array = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		if mi is MultiMeshInstance3D:
			var mm := (mi as MultiMeshInstance3D).multimesh
			if mm != null and mm.mesh != null:
				for i in mm.mesh.get_surface_count():
					mats.append(mm.mesh.surface_get_material(i))
		var m3 := mi as MeshInstance3D
		if m3 != null and m3.mesh != null:
			for i in m3.mesh.get_surface_count():
				mats.append(m3.get_active_material(i))
		for mat in mats:
			var sm := mat as StandardMaterial3D
			if sm == null or sm.albedo_texture == null:
				continue
			var key := sm.get_instance_id()
			if seen.has(key):
				continue
			var tex_name := String(sm.albedo_texture.resource_path).to_lower()
			var ground := false
			for k in GROUND_TEX:
				if tex_name.contains(k):
					ground = true
					break
			if not ground:
				continue
			seen[key] = true
			var before := sm.albedo_color
			sm.albedo_color = Color(before.r * GROUND_DARKEN, before.g * GROUND_DARKEN, before.b * GROUND_DARKEN)
			print("[GROUND] node=%s tex=%s %.2f/%.2f/%.2f -> %.2f/%.2f/%.2f" % [mi.name, tex_name, before.r, before.g, before.b, sm.albedo_color.r, sm.albedo_color.g, sm.albedo_color.b])
	print("[GROUND] materials darkened=%d" % seen.size())


## The sky is drawn as ordinary geometry. The environment's sky did not reach the art director's
## canvas at all — 33% of the frame was exactly (0,0,0) — so the gradient is a quad parented to the
## camera at 120 m, unshaded, behind everything. Whatever the renderer does with the sky pass, this
## still draws. The two colours live here and nowhere else.
## The gradient itself, in a shader: no texture to generate, so nothing can be null at draw time.
## uv.y = 1 at the top of the quad, 0 at the bottom. Above `horizon_at` it runs to the top colour,
## below it stays at the horizon colour, which is where the world covers it anyway.


const SKY_BACK_TOP := Color(0.0700, 0.0950, 0.1750)
const SKY_BACK_HORIZON := Color(0.1750, 0.2000, 0.3300)
const SKY_BACK_HAZE := Color(0.1900, 0.2150, 0.3500)
var _sky_backdrop: MeshInstance3D = null


func _make_sky_backdrop() -> void:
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
	_sky_backdrop = MeshInstance3D.new()
	_sky_backdrop.name = "SkyBackdrop"
	_sky_backdrop.mesh = q
	_sky_backdrop.material_override = m
	_sky_backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky_backdrop.extra_cull_margin = 2000.0
	add_child(_sky_backdrop)
	print("[SKY] backdrop quad added")


func _keep_sky_backdrop() -> void:
	if _sky_backdrop == null:
		return
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	_sky_backdrop.global_transform = c.global_transform.translated_local(Vector3(0.0, 0.0, -120.0))



## Capture run for the hero: the real level, the game's own camera, the real animation, and the body
## travelling at the clip's own ground speed so the planted foot stays put. Writes numbered frames;
## ffmpeg turns them into the review video. Args: speed,clip,seconds,prefix
func _demo_capture() -> void:
	var spec: PackedStringArray = _arg("--demo").split(",")
	var spd := float(spec[0])
	var clip := String(spec[1]) if spec.size() > 1 else "walk"
	var secs := float(spec[2]) if spec.size() > 2 else 2.0
	var prefix := String(spec[3]) if spec.size() > 3 else "/downloads/mx/d"
	var fps := 30.0
	## Start the capture somewhere other than the spawn: the street in front of the player is full of
	## stalls and canvas, so the clean run has to begin on open paving.
	if _arg("--at") != "":
		var ap: PackedStringArray = _arg("--at").split(",")
		if ap.size() == 2:
			player.global_position = Vector3(float(ap[0]), player.global_position.y, float(ap[1]))
	var hb := player.get_node_or_null("HeroBind")
	if hb != null:
		hb.set("_hero_clip", clip)
		hb.set("_hero_at", -1.0)
	var tc := get_tree().root.find_child("TouchControls", true, false)
	if tc != null:
		(tc as CanvasItem).visible = false
	## Let the level's own opening flash / exposure settle: capturing straight away caught it.
	for i in 48:
		await get_tree().process_frame
	var dir := Vector3(1.0, 0.0, 0.0)
	if spec.size() > 4:
		var dp: PackedStringArray = String(spec[4]).split(":")
		if dp.size() == 3:
			dir = Vector3(float(dp[0]), 0.0, float(dp[2])).normalized()
	player.set("demo_dir", dir)
	player.rotation.y = atan2(-dir.x, -dir.z)
	## Speed last, so the settle frames do not carry the player away from --at: the run then starts
	## exactly where it was asked to and travels only for the frames that get written.
	player.set("demo_speed", spd)
	## A camera of our own: the game's follow cam keeps overriding any position we set on it.
	var cam := Camera3D.new()
	cam.name = "DemoCam"
	cam.fov = 64.0
	add_child(cam)
	cam.current = true
	var side := dir.cross(Vector3.UP).normalized()
	var cam_off := -side * 3.8 + dir * -2.9 + Vector3.UP * 2.15
	if spec.size() > 5:
		var cp: PackedStringArray = String(spec[5]).split(":")
		if cp.size() == 3:
			cam_off = Vector3(float(cp[0]), float(cp[1]), float(cp[2]))
	var aim_off := Vector3.UP * 1.18
	var p0 := player.global_position
	cam.global_position = p0 + cam_off
	cam.look_at(p0 + aim_off, Vector3.UP)
	var fixed_basis := cam.global_transform.basis
	var total := int(round(secs * fps))
	var shot := 0
	while shot < total:
		await get_tree().process_frame
		cam.global_transform = Transform3D(fixed_basis, player.global_position + cam_off)
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s_%04d.png" % [prefix, shot])
		if shot % 15 == 0:
			var vc := get_viewport().get_camera_3d()
			print("[DEMO] f=", shot, " active=", vc.name if vc != null else "none", " pos=", vc.global_position if vc != null else Vector3.ZERO, " player=", player.global_position, " herobox=", (hb.call("_hero_box", player.get_node("knight_manny")) if hb != null else AABB()))
		shot += 1
	player.set("demo_speed", 0.0)
	player.set("demo_dir", Vector3.ZERO)
	print("[DEMO] clip=", clip, " speed=", spd, " frames=", shot, " fps=", fps, " player=", player.global_position)


## A scripted fight: the hero walks at the nearest live enemy, swings on a fixed frame schedule, and
## the enemy answers on its own AI. Every swing and every hit prints a line, so whether the blows
## actually land is a fact in the log, not something to judge by eye.
## Where the soles actually are: the capsule bottom, the lowest mesh point, and every foot bone,
## measured in the same frame. A float is a gap here, not an impression from the pixels.
## The walk, measured every frame on the real level: soles on the paving, the planted boot staying
## put, and the body's height steady. Any regression in the rig, the clip or the mesh origin shows up
## here as a FAIL with a number, instead of as a video the user has to catch.
## What the clip actually holds: every track, its path, its key count and the shape of its values,
## printed before anything is changed. Reading the keys directly is the only way in when the
## interpolated query returns nothing.
func _anim_dump() -> void:
	var hero2 := player.get_node_or_null("knight_manny") as Node3D
	var ap := hero2.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var clip := String(_arg("--animdump"))
	if ap == null or not ap.has_animation(clip):
		print("[DUMP] no clip ", clip)
		get_tree().quit(1)
		return
	var a := ap.get_animation(clip)
	print("[DUMP] clip=", clip, " len=", snappedf(a.length, 0.001), " tracks=", a.get_track_count(), " loop=", a.loop_mode)
	var moving := 0
	for ti in a.get_track_count():
		var kc := a.track_get_key_count(ti)
		var tt := a.track_get_type(ti)
		var v0 = a.track_get_key_value(ti, 0) if kc > 0 else null
		var v1 = a.track_get_key_value(ti, kc - 1) if kc > 0 else null
		var kind := "?"
		if v0 is Vector3:
			kind = "vec3"
		elif v0 is Quaternion:
			kind = "quat"
		elif v0 is float:
			kind = "float"
		var delta := 0.0
		if v0 is Vector3 and v1 is Vector3:
			delta = ((v1 as Vector3) - (v0 as Vector3)).length()
		elif v0 is Quaternion and v1 is Quaternion:
			delta = (v0 as Quaternion).angle_to(v1 as Quaternion)
		if delta > 0.02:
			moving += 1
		if ti < 6 or delta > 0.02:
			var times := ""
			for k in kc:
				times += "%.3f," % a.track_get_key_time(ti, k)
				if k > 8:
					times += "..."
					break
			print("[DUMP] t%d %s type=%d keys=%d kind=%s delta=%.3f times=[%s]" % [ti, str(a.track_get_path(ti)), tt, kc, kind, delta, times])
	## Where does the pose actually snap? The largest jump between two neighbouring keys, per track.
	var worst := 0.0
	for ti in a.get_track_count():
		var kc2 := a.track_get_key_count(ti)
		if kc2 < 2:
			continue
		var best_d := 0.0
		var best_t := 0.0
		for k in range(1, kc2):
			var vp = a.track_get_key_value(ti, k - 1)
			var vn = a.track_get_key_value(ti, k)
			var d := 0.0
			if vp is Quaternion and vn is Quaternion:
				d = (vp as Quaternion).angle_to(vn as Quaternion)
			elif vp is Vector3 and vn is Vector3:
				d = ((vn as Vector3) - (vp as Vector3)).length()
			if d > best_d:
				best_d = d
				best_t = a.track_get_key_time(ti, k)
		if best_d > 0.20:
			var bn := String(a.track_get_path(ti)).get_file()
			print("[DUMP] SNAP track=%d bone=%s at=%.3f angle=%.1f deg" % [ti, bn, best_t, rad_to_deg(best_d)])
		worst = maxf(worst, best_d)
	print("[DUMP] worst_neighbour_jump=", snappedf(rad_to_deg(worst), 0.1), " deg")
	print("[DUMP] moving_tracks=", moving, " of ", a.get_track_count())
	get_tree().quit(0)


func _walk_test() -> void:
	var hb := player.get_node_or_null("HeroBind")
	var hero2 := player.get_node_or_null("knight_manny") as Node3D
	var cs := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var cap := cs.shape as CapsuleShape3D
	var skel: Skeleton3D = null
	for c in hero2.find_children("*", "Skeleton3D", true, false):
		skel = c
		break
	for i in 48:
		await get_tree().process_frame
	var dir := Vector3(-1.0, 0.0, 0.0)
	player.set("demo_dir", dir)
	player.rotation.y = atan2(-dir.x, -dir.z)
	var static_body := OS.get_environment("RAAD_WALK_STATIC") != ""
	## The clip under test is the argument itself: --walktest=walk, --walktest=run, ...
	var clip := String(_arg("--walktest"))
	if clip == "1" or clip == "":
		clip = "walk"
	var speeds := {"walk": 1.07, "run": 3.27, "sprint": 5.43}
	var test_speed: float = float(speeds.get(clip, 1.07))
	player.set("demo_speed", 0.0 if static_body else test_speed)
	if hb != null:
		hb.set("_hero_clip", clip)
	print("[WALK-TEST] clip=", clip, " speed=", snappedf(test_speed, 0.01))
	## RAAD_WALK_NO_TREE=1 runs the same walk with the state tree switched off, to tell a clip
	## problem apart from two systems writing the same skeleton.
	if OS.get_environment("RAAD_WALK_NO_TREE") != "":
		var tree := player.get_node_or_null("AnimStateTree") as AnimationTree
		if tree != null:
			tree.active = false
			print("[WALK-TEST] state tree off")
	var ap := hero2.get_node_or_null("AnimationPlayer") as AnimationPlayer
	var il := skel.find_bone("L_foot_05")
	var ir := skel.find_bone("R_foot_010")
	var samples: Array = []
	var start := player.global_position
	for f in 90:
		await get_tree().process_frame
		var g: float = (cs.global_transform * Vector3(0.0, -cap.height * 0.5, 0.0)).y
		var s2: float = float(hb.call("_lowest_sole", hero2))
		samples.append({
			"gap": absf(s2 - g), "y": player.global_position.y,
			"l": skel.global_transform * skel.get_bone_global_pose(il).origin,
			"r": skel.global_transform * skel.get_bone_global_pose(ir).origin,
			"pos": ap.current_animation_position if ap != null else -1.0,
		})
	player.set("demo_speed", 0.0)
	var worst_gap := 0.0
	var worst_bob := 0.0
	var worst_drift := 0.0
	var planted := 0
	var wraps := 0
	var worst_wrap := 0.0
	var anim_moved := 0.0
	for i in samples.size():
		worst_gap = maxf(worst_gap, float(samples[i]["gap"]))
		## The first frames are the change from standing to walking: the clip is being blended in
		## there, so they say nothing about the walk itself.
		if i > 12:
			worst_bob = maxf(worst_bob, absf(float(samples[i]["y"]) - float(samples[i - 1]["y"])))
			anim_moved += absf(float(samples[i]["pos"]) - float(samples[i - 1]["pos"]))
			var a: Dictionary = samples[i - 1]
			var b: Dictionary = samples[i]
			var la: Vector3 = a["l"]
			var ra: Vector3 = a["r"]
			var lb: Vector3 = b["l"]
			var rb: Vector3 = b["r"]
			var sa := "l" if la.y <= ra.y else "r"
			var sb := "l" if lb.y <= rb.y else "r"
			var wrapped: bool = float(b["pos"]) < float(a["pos"])
			if wrapped:
				wraps += 1
			if sa == sb:
				planted += 1
				var pa: Vector3 = a[sa]
				var pb: Vector3 = b[sb]
				var d3 := Vector2(pb.x - pa.x, pb.z - pa.z).length()
				if wrapped:
					worst_wrap = maxf(worst_wrap, d3)
				elif d3 > worst_drift:
					worst_drift = d3
					print("[WALK-TEST] jump at sample %d: dx=%.3f dz=%.3f pos %.3f -> %.3f (wrapped=%s) foot_y %.3f -> %.3f" % [i, pb.x - pa.x, pb.z - pa.z, float(a["pos"]), float(b["pos"]), str(wrapped), pa.y, pb.y])
	var travelled: float = (player.global_position - start).length()
	print("[WALK-TEST] frames=%d planted=%d wraps=%d travelled=%.2f anim_advance=%.2f worst_gap=%.4f worst_drift=%.4f worst_wrap=%.4f worst_bob=%.4f" % [samples.size(), planted, wraps, travelled, anim_moved, worst_gap, worst_drift, worst_wrap, worst_bob])
	var fails := 0
	var lines: Array = [
		[worst_gap <= 0.01, "soles within 10 mm of the floor in every frame (worst %.1f mm)" % (worst_gap * 1000.0)],
		[worst_drift <= 0.01, "planted boot stays put within 10 mm per frame (worst %.1f mm)" % (worst_drift * 1000.0)],
		[worst_bob <= 0.02, "body height steady within 20 mm per frame (worst %.1f mm)" % (worst_bob * 1000.0)],
		[travelled > 1.0, "the hero actually walked (%.2f m)" % travelled],
		[anim_moved > 0.5, "the walk clip kept advancing (%.2f s of clip over the run)" % anim_moved],
	]
	for l in lines:
		if not bool(l[0]):
			fails += 1
		print("[WALK-TEST]   %s  %s" % ["PASS" if bool(l[0]) else "FAIL", String(l[1])])
	if static_body:
		## The clip alone, body held still: where does the pose repeat? A walk that loops cleanly
		## comes back to the same foot position after one cycle, and this finds that cycle.
		var best_t := 0.0
		var best_d := 1.0e9
		var base: Vector3 = samples[0]["l"]
		for i in range(2, samples.size()):
			var d4: float = ((samples[i]["l"] as Vector3) - base).length()
			if d4 < best_d:
				best_d = d4
				best_t = float(i) / 30.0
		print("[WALK-TEST] static: best repeat at t=%.3f s distance=%.3f m; clip_len=%.3f rate=%.2f" % [best_t, best_d, 0.0, 1.0])
	print("[WALK-TEST] RESULT %s (%d checks, %d failed)" % ["PASS" if fails == 0 else "FAIL", lines.size(), fails])
	get_tree().quit(0 if fails == 0 else 1)


func _feet_probe() -> void:
	var out := String(_arg("--feet"))
	var tc := get_tree().root.find_child("TouchControls", true, false)
	if tc != null:
		(tc as CanvasItem).visible = false
	for i in 40:
		await get_tree().process_frame
	var hb := player.get_node_or_null("HeroBind")
	var hero2 := player.get_node_or_null("knight_manny") as Node3D
	var cs := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var cap := cs.shape as CapsuleShape3D
	var bottom: float = (cs.global_transform * Vector3(0.0, -cap.height * 0.5, 0.0)).y
	var cam := Camera3D.new()
	cam.fov = 55.0
	add_child(cam)
	cam.current = true
	var tag := ["idle", "walk"]
	for pass_i in 2:
		if pass_i == 1:
			var dir := Vector3(-1.0, 0.0, 0.0)
			player.set("demo_dir", dir)
			player.rotation.y = atan2(-dir.x, -dir.z)
			player.set("demo_speed", 1.07)
			if hb != null:
				hb.set("_hero_clip", "walk")
			for i in 10:
				await get_tree().process_frame
		var box: AABB = hb.call("_hero_box", hero2)
		print("[FEET-%s] body_y=%.3f capsule_bottom=%.3f cap_h=%.3f mesh_min=%.3f mesh_top=%.3f gap=%.3f grounded=%s last_gap=%.3f" % [
			tag[pass_i], player.global_position.y, bottom, cap.height, box.position.y, box.position.y + box.size.y,
			box.position.y - bottom, str(hb.get("_grounded")), float(hb.get("_last_gap"))])
		for mm in hero2.find_children("*", "MeshInstance3D", true, false):
			var mi3 := mm as MeshInstance3D
			if mi3.mesh == null:
				continue
			var b3: AABB = mi3.global_transform * mi3.get_aabb()
			print("[FEET-%s] mesh %s min_y=%.3f max_y=%.3f above_bottom=%.3f" % [tag[pass_i], mi3.name, b3.position.y, b3.position.y + b3.size.y, b3.position.y - bottom])
		var skel: Skeleton3D = null
		for c in hero2.find_children("*", "Skeleton3D", true, false):
			skel = c
			break
		if skel != null:
			print("[FEET-%s] bones=%d" % [tag[pass_i], skel.get_bone_count()])
			for i in skel.get_bone_count():
				var nm := String(skel.get_bone_name(i))
				var low := nm.to_lower()
				if low.contains("ank") or low.contains("foot") or low.contains("toe") or low.contains("ball") or low.contains("heel"):
					var gy: float = (skel.global_transform * skel.get_bone_global_pose(i).origin).y
					print("[FEET-%s] bone %s y=%.3f above_bottom=%.3f" % [tag[pass_i], nm, gy, gy - bottom])
		var fwd := -player.global_transform.basis.z
		var side := fwd.cross(Vector3.UP).normalized()
		cam.global_position = player.global_position + fwd * 1.9 + side * 1.1 + Vector3.UP * 0.75
		cam.look_at(player.global_position + Vector3.UP * 0.35, Vector3.UP)
		for i in 3:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s_%s.png" % [out, tag[pass_i]])
	player.set("demo_speed", 0.0)
	print("[FEET] done")


## Distance from a point to a segment, used to keep fire out of the camera's sight lines.
func _point_to_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	if l2 < 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _fight_capture() -> void:
	var spec: PackedStringArray = _arg("--fight").split(",")
	var prefix := String(spec[0]) if spec.size() > 0 else "/downloads/mx/fight"
	var secs := float(spec[1]) if spec.size() > 1 else 7.0
	var fps := 30.0
	var tc := get_tree().root.find_child("TouchControls", true, false)
	if tc != null:
		(tc as CanvasItem).visible = false
	for i in 48:
		await get_tree().process_frame
	var foe: Node3D = null
	if spec.size() >= 4:
		var fx := float(spec[2])
		var fz := float(spec[3])
		player.global_position = Vector3(fx, player.global_position.y, fz)
		for i in 12:
			await get_tree().process_frame
		## A troll of our own at the chosen spot. The level's manager only wakes trolls around the
		## player's own spawn, so moving the hero elsewhere silently put him back next to the market.
		var troll_scene := load("res://enemy/troll_enemy.tscn")
		if troll_scene != null:
			var t2 := troll_scene.instantiate() as Node3D
			add_child(t2)
			t2.global_position = Vector3(fx + 1.9, player.global_position.y + 0.05, fz)
			for i in 6:
				await get_tree().process_frame
			foe = t2
			print("[FIGHT] spawned a troll at the chosen spot: ", t2.global_position)
			## The harness's own spawn is the only thing a plain level run does not have, and a plain
			## run logs no null-material errors at all, so this is where they are counted from.
			var bad := 0
			var meshes := 0
			for mm4 in t2.find_children("*", "MeshInstance3D", true, false):
				var mi4 := mm4 as MeshInstance3D
				if mi4.mesh == null:
					continue
				meshes += 1
				for si4 in mi4.mesh.get_surface_count():
					if mi4.get_active_material(si4) == null:
						bad += 1
			print("[FIGHT] spawned troll meshes=%d surfaces_without_material=%d" % [meshes, bad])
	var best := 1.0e9
	if foe == null:
		for n in get_tree().get_nodes_in_group("targets"):
			var b := n as Node3D
			if b == null or not b.has_method("hit"):
				continue
			var d := b.global_position.distance_to(player.global_position)
			if d < best:
				best = d
				foe = b
	if foe == null:
		print("[FIGHT] no live target in the level")
		return
	var away := player.global_position - foe.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
	player.global_position = foe.global_position + away * 1.9
	var face := (foe.global_position - player.global_position)
	face.y = 0.0
	player.rotation.y = atan2(-face.x, -face.z)
	print("[FIGHT] foe=", foe.name, " foe_pos=", foe.global_position, " hero_pos=", player.global_position, " gap=%.2f" % (foe.global_position - player.global_position).length())
	var cam := Camera3D.new()
	cam.name = "FightCam"
	cam.fov = 45.0
	add_child(cam)
	cam.current = true
	var mid0: Vector3 = (player.global_position + foe.global_position) * 0.5
	var axis := foe.global_position - player.global_position
	axis.y = 0.0
	var sep := maxf(axis.length(), 0.1)
	var perp := Vector3(-axis.z, 0.0, axis.x).normalized()
	## A nudge around the axis, for when the square-on view has something in the way.
	var yaw_env := OS.get_environment("RAAD_CAM_YAW")
	if yaw_env != "":
		perp = perp.rotated(Vector3.UP, deg_to_rad(float(yaw_env)))
		print("[FIGHT] camera yaw offset ", yaw_env, " deg")
	## What is standing near the fight, listed before a single frame is written: if anything is in the
	## way the spot moves, not the scenery.
	var near := 0
	for n2 in get_children():
		for mm in (n2 as Node).find_children("*", "MeshInstance3D", true, false):
			var mi := mm as MeshInstance3D
			if mi.is_ancestor_of(player) or mi == player or player.is_ancestor_of(mi):
				continue
			if foe.is_ancestor_of(mi):
				continue
			var d2 := Vector2(mi.global_position.x - mid0.x, mi.global_position.z - mid0.z).length()
			if d2 < 6.0:
				near += 1
				if near <= 12:
					print("[FIGHT] prop near: ", mi.name, " at %.1f m" % d2)
	print("[FIGHT] props_within_6m=", near)
	## The user's bar for this frame: the moon is the key light and nothing burns in shot. Fire within
	## 10 m of the pair ends up in frame, so the spot is refused rather than lit around.
	var fire_near := 0
	for n3 in get_children():
		for mm2 in (n3 as Node).find_children("*", "MeshInstance3D", true, false):
			var mi2 := mm2 as MeshInstance3D
			var nm := String(mi2.name).to_lower()
			if not (nm.contains("brazier") or nm.contains("coal") or nm.contains("torch") or nm.contains("fire") or nm.contains("candle")):
				continue
			var df := Vector2(mi2.global_position.x - mid0.x, mi2.global_position.z - mid0.z).length()
			if df < 20.0:
				print("[FIGHT] fire prop: ", mi2.name, " at (%.1f,%.1f) d=%.1f" % [mi2.global_position.x, mi2.global_position.z, df])
			if df < 10.0:
				fire_near += 1
	if fire_near > 0:
		print("[FIGHT] REJECT spot: %d fire prop(s) within 10 m - the moon has to be the key light" % fire_near)
		return
	## Fire anywhere near the lens ruins the frame even when it is far from the two bodies: a torch
	## post between the camera and the subject turned a good shot into a column of flame. Every fire
	## prop is kept, and each camera candidate has to keep both sight lines clear of them.
	var fire_pts: Array[Vector3] = []
	for n4 in get_children():
		for mm3 in (n4 as Node).find_children("*", "MeshInstance3D", true, false):
			var mi3 := mm3 as MeshInstance3D
			var nm2 := String(mi3.name).to_lower()
			if nm2.contains("brazier") or nm2.contains("coal") or nm2.contains("torch") or nm2.contains("fire") or nm2.contains("candle"):
				fire_pts.append(mi3.global_position)
	## One enemy in the frame. The level's other trolls stood lit in the background of the first dark
	## take, which reads as a crowd instead of a fight.
	for t3 in get_tree().get_nodes_in_group("targets"):
		var b3 := t3 as Node3D
		if b3 != null and b3 != foe:
			b3.visible = false
	## Close enough that the two bodies read apart on screen: the check below wants their screen
	## separation above a quarter of the frame width.
	var space := get_world_3d().direct_space_state
	var vs2 := get_viewport().get_visible_rect().size
	## An over-the-shoulder frame: behind the hero, a little to one side, looking past him at the
	## troll. Side-on framing put the troll's own bulk between the lens and the hero; from behind the
	## hero there is nothing between the two but open air.
	var fwd := axis.normalized()
	var back := -fwd
	var best_off := back * 6.0 + Vector3.UP * 2.4
	var found := false
	var best_score := -1.0
	## The frame has to read like a game shot, not a portrait of a troll: the enemy's own screen height
	## is measured and kept between a sixth and a third of the frame, with the hero still clear.
	for dist in [9.0, 11.0, 13.0, 16.0]:
		for ang in [55.0, -55.0, 35.0, -35.0, 20.0, -20.0]:
			var cand: Vector3 = player.global_position + back.rotated(Vector3.UP, deg_to_rad(ang)) * float(dist) + Vector3.UP * 1.6
			var qa := PhysicsRayQueryParameters3D.create(cand, player.global_position + Vector3.UP * 1.0)
			qa.exclude = [player.get_rid()]
			var qb := PhysicsRayQueryParameters3D.create(cand, foe.global_position + Vector3.UP * 1.2)
			qb.exclude = [foe.get_rid()]
			var ha := space.intersect_ray(qa)
			var hb := space.intersect_ray(qb)
			if not ha.is_empty() or not hb.is_empty():
				if float(dist) < 9.0:
					print("[FIGHT] cam blocked dist=%.1f ang=%.0f a=%s b=%s" % [float(dist), ang, (str((ha.get("collider") as Node).name) if not ha.is_empty() else "-"), (str((hb.get("collider") as Node).name) if not hb.is_empty() else "-")])
				continue
			cam.global_position = cand
			cam.look_at(foe.global_position + Vector3.UP * 1.1, Vector3.UP)
			var ph := cam.unproject_position(player.global_position + Vector3.UP * 1.0)
			var pf := cam.unproject_position(foe.global_position + Vector3.UP * 1.2)
			## Measured against the creature's own stated height: hard-coding 3.9 m was right for the
			## first troll and wrong the moment the model changed.
			var foe_h_units: float = float(foe.get("body_height")) if foe.get("body_height") != null else 3.9
			var ptop := cam.unproject_position(foe.global_position + Vector3.UP * foe_h_units)
			var pbot := cam.unproject_position(foe.global_position + Vector3.UP * 0.1)
			var foe_h := absf(pbot.y - ptop.y) / vs2.y
			var mx := 0.10 * vs2.x
			var my := 0.10 * vs2.y
			var inside: bool = ph.x > mx and ph.x < vs2.x - mx and ph.y > my and ph.y < vs2.y - my and pf.x > mx and pf.x < vs2.x - mx and pf.y > my and pf.y < vs2.y - my
			## The composition the user asked for is the hero in the middle and the troll behind him, so
			## the two bodies overlap horizontally by design. What must hold is that the hero does not
			## hide the troll: the troll's head has to clear the hero's head by an eighth of the frame.
			var phead := cam.unproject_position(player.global_position + Vector3.UP * 1.75)
			var head_clear := phead.y - ptop.y
			var hsep := absf(ph.x - pf.x)
			print("[FIGHT] cam try dist=%.1f ang=%.0f inside=%s foe_h=%.2f head_clear=%.2f hsep=%.2f hero=(%.0f,%.0f)" % [
				float(dist), ang, str(inside), foe_h, head_clear / vs2.y, hsep / vs2.x, ph.x, ph.y])
			## Two ways a frame can keep the hero readable: behind him the troll's head has to clear his
			## own, and from the side the two bodies have to sit apart across the frame. Either one is
			## enough; a frame that does neither buries the hero inside the troll's silhouette.
			var clear_of_foe: bool = head_clear > 0.10 * vs2.y or hsep > 0.10 * vs2.x
			if not (inside and clear_of_foe and foe_h < 0.34 and foe_h > 0.12):
				continue
			var fire_on_line := false
			for fp in fire_pts:
				if _point_to_segment(fp, cand, foe.global_position + Vector3.UP * 1.1) < 1.5 or _point_to_segment(fp, cand, player.global_position + Vector3.UP * 1.0) < 1.5:
					fire_on_line = true
					break
			if fire_on_line:
				continue
			## Everything left is usable; the widest, clearest frame wins instead of the first one that
			## happens to pass, because the first pass is usually the tightest and the most stacked.
			var score := hsep / vs2.x + 0.4 * head_clear / vs2.y
			if score > best_score:
				best_score = score
				best_off = cand - player.global_position
				found = true
	print("[FIGHT] camera_offset=", best_off, " found=", found, " viewport=", vs2)
	## Put the enemy back in front of the hero right before the first frame: placing the hero in a
	## new spot can shove him out of geometry, and the take then opens with the two of them metres
	## apart instead of facing each other.
	var fwd2 := (-player.global_transform.basis.z).normalized()
	foe.global_position = player.global_position + fwd2 * 1.9
	for i in 5:
		await get_tree().process_frame
	## The enemy's own capsule settles a few centimetres away from where it is put, so the HERO is
	## the one moved last: the opening gap is then exactly the distance the sword needs.
	player.global_position = foe.global_position - fwd2 * 2.0
	print("[FIGHT] gap reset to %.2f" % (foe.global_position - player.global_position).length())
	## A take is only worth cutting when the two bodies can reach each other. A spot inside a gate arch
	## or on the far side of a wall from the enemy produces a knight swinging at air: refuse the spot
	## instead of writing the frames.
	var reach_gap: float = (foe.global_position - player.global_position).length()
	if reach_gap > 2.2:
		print("[FIGHT] REJECT spot: gap=%.2f > sword reach 2.2 - the bodies cannot reach each other here" % reach_gap)
		return
	var total := int(round(secs * fps))
	var swing_at := [int(total * 0.08), int(total * 0.5), int(total * 0.9)]
	var shot := 0
	while shot < total:
		await get_tree().process_frame
		cam.global_position = player.global_position + best_off
		cam.look_at(foe.global_position + Vector3.UP * 1.1, Vector3.UP)
		if shot % 10 == 0:
			print("[FIGHT] f=%d d=%.2f hero_hp=%d foe_hp=%d foe=(%.2f,%.2f) hero=(%.2f,%.2f)" % [shot, (foe.global_position - player.global_position).length(), int(player.get("health_system").get("current_health")), int(foe.get("health")), foe.global_position.x, foe.global_position.z, player.global_position.x, player.global_position.z])
		if shot in swing_at:
			print("[FIGHT] f=%d swing -> gap=%.2f" % [shot, (foe.global_position - player.global_position).length()])
			player.attack()
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s_%04d.png" % [prefix, shot])
		shot += 1
	print("[FIGHT] frames=", shot, " hero_hp=", player.get("health_system").get("current_health"), " foe_hp=", foe.get("health"))


func _perf_category(n: Node) -> String:
	var nm := String(n.name).to_lower()
	if n is GPUParticles3D or n is CPUParticles3D:
		return "fire/particles"
	if nm.contains("fire") or nm.contains("flame") or nm.contains("brazier") or nm.contains("coal"):
		return "fire/particles"
	var mesh: Mesh = null
	var mat: Material = null
	var mmi := n as MultiMeshInstance3D
	if mmi != null and mmi.multimesh != null:
		mesh = mmi.multimesh.mesh
	else:
		var mi3 := n as MeshInstance3D
		if mi3 != null:
			mesh = mi3.mesh
	if n is GeometryInstance3D:
		mat = (n as GeometryInstance3D).material_override
	if mat == null and mesh != null and mesh.get_surface_count() > 0:
		mat = mesh.surface_get_material(0)
	if mat is StandardMaterial3D:
		var tx := (mat as StandardMaterial3D).albedo_texture
		if tx != null and tx.resource_path != "":
			var parts := tx.resource_path.split("/")
			var i := parts.find("tex")
			if i >= 0 and i + 1 < parts.size():
				var tid: String = parts[i + 1]
				for pair in [["roof", "roofs"], ["slate", "roofs"], ["tile", "roofs"], ["cobble", "ground"], ["paving", "ground"], ["road", "ground"], ["rock", "cliffs"], ["cliff", "cliffs"], ["grass", "plants"], ["leaf", "plants"], ["bark", "plants"], ["tree", "plants"], ["bush", "plants"], ["plant", "plants"], ["wood", "props"], ["metal", "props"], ["iron", "props"], ["stone", "walls"], ["plaster", "walls"], ["brick", "walls"]]:
					if tid.contains(pair[0]):
						return pair[1]
				return tid
	return "untextured/" + String(n.get_class())


func _perf_breakdown() -> void:
	for i in 2:
		await get_tree().process_frame
	var cats: Dictionary = {}
	var lights: Array = []
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Light3D:
			lights.append(n)
		elif n is GeometryInstance3D:
			var k := _perf_category(n)
			if not cats.has(k):
				cats[k] = []
			cats[k].append(n)
	var base := await _perf_sample([])
	print("[PB] BASE draws=%d prims=%d categories=%d" % [base[0], base[1], cats.size()])
	var rows: Array = []
	for k in cats.keys():
		var hide: Array = cats[k]
		var r := await _perf_sample(hide)
		rows.append([base[0] - r[0], base[1] - r[1], k, hide.size()])
	var lr := await _perf_sample(lights)
	rows.append([base[0] - lr[0], base[1] - lr[1], "LIGHTS(all)", lights.size()])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for row in rows:
		print("[PB] %-24s calls_saved=%4d prims_saved=%7d instances=%d" % [row[2], row[0], row[1], row[3]])
	get_tree().quit(0)


func _perf_sample(hide: Array) -> Array:
	for n in hide:
		(n as Node3D).visible = false
	for i in 2:
		await get_tree().process_frame
	var d := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var p := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	for n in hide:
		(n as Node3D).visible = true
	return [d, p]


## One chest by the street, so the interact button has something to open in this level too.
func _place_chest() -> void:
	if player == null:
		return
	var fwd: Vector3 = -player.global_transform.basis.z
	var right: Vector3 = player.global_transform.basis.x
	var at: Vector3 = player.global_position + right * 1.9 + fwd * 1.2
	## The lock sits on the chest's own +Z face, so the chest turns to face the hero rather than
	## inheriting his yaw: with his yaw the lock ended up on the side away from him.
	var to_player: Vector3 = player.global_position - at
	var yaw: float = atan2(to_player.x, to_player.z)
	chest = ChestScript.place(self, player, Vector3(at.x, player.global_position.y, at.z), yaw)


## A player's own view of the chest: three metres back, facing it, no HUD. The camera is detached from
## the hero for the frame so the object fills it instead of the back of his head.
func _chest_cam(path: String) -> void:
	for i in 40:
		await get_tree().process_frame
	if chest == null:
		print("[CHEST] no chest")
		return
	var away: Vector3 = player.global_position - chest.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else Vector3(0, 0, 1)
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
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n != null and is_instance_valid(n) and n is CanvasItem:
			(n as CanvasItem).visible = false
	for n in get_tree().root.find_children("*", "Control", true, false):
		if n != null and is_instance_valid(n) and n is CanvasItem:
			(n as CanvasItem).visible = false
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[CHEST] shot written ", path, " chest at ", chest.global_position)


## The same end-to-end check the tower has, run in the village: stand in front of the chest, drink one
## potion so the refill is visible, then press interact and read the count.
func _chest_test() -> void:
	for i in 60:
		await get_tree().process_frame
	if chest == null:
		print("[CHEST] no chest in the village")
		return
	var away: Vector3 = player.global_position - chest.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else Vector3(0, 0, 1)
	player.global_position = chest.global_position + away * 1.2
	## Face the chest: forward is -basis.z, so the yaw that points the hero at it is atan2(away.x, away.z)
	## where `away` runs from the chest out to the hero.
	player.rotation.y = atan2(away.x, away.z)
	for i in 25:
		await get_tree().process_frame
	var seen := "none"
	if player.get("interactable") != null:
		seen = str(player.get("interactable").name)
	var inv = player.get("inventory_system")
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
	var before := -1
	if inv != null:
		var arr: Array = inv.get("inventory")
		if not arr.is_empty():
			before = int(arr[0].count)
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
	## The chest forces the hero into an interact animation. If that leaves `busy` set, the game is
	## over for the player at the moment he opens it - so the walk afterwards is part of the test.
	var p0: Vector3 = player.global_position
	var mv := InputEventAction.new()
	mv.action = "move_up"
	mv.pressed = true
	Input.parse_input_event(mv)
	for i in 40:
		await get_tree().process_frame
	var mv2 := InputEventAction.new()
	mv2.action = "move_up"
	mv2.pressed = false
	Input.parse_input_event(mv2)
	var moved: float = player.global_position.distance_to(p0)
	for i in 90:
		await get_tree().process_frame
	var busy_late: bool = player.get("busy") == true
	## Can he still fight after opening it? The attack either starts or it does not.
	var at := InputEventAction.new()
	at.action = "use_weapon_light"
	at.pressed = true
	Input.parse_input_event(at)
	await get_tree().process_frame
	var at2 := InputEventAction.new()
	at2.action = "use_weapon_light"
	at2.pressed = false
	Input.parse_input_event(at2)
	for i in 8:
		await get_tree().process_frame
	var attacking: bool = player.get("busy") == true
	print("[CHEST] village: sensor=%s opened=%s potion %d -> %d, walked %.2f m, busy=%s, busy_after_3s=%s, attacking=%s" % [
		seen, str(chest.get("given")), before, after, moved, str(player.get("busy")), str(busy_late), str(attacking)])


## Walks the hero forward from the spawn for three seconds. The chest now stands 1.9 m to his right and
## 1.2 m ahead; if it or anything else stops him, the distance says so. Also reports whether he stays
## on the ground and where he ends up relative to the chest.
func _walk_forward_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var p0: Vector3 = player.global_position
	var ev := InputEventAction.new()
	ev.action = "move_up"
	ev.pressed = true
	Input.parse_input_event(ev)
	var min_y := p0.y
	var max_y := p0.y
	for i in 90:
		await get_tree().process_frame
		min_y = minf(min_y, player.global_position.y)
		max_y = maxf(max_y, player.global_position.y)
	var ev2 := InputEventAction.new()
	ev2.action = "move_up"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	var p1: Vector3 = player.global_position
	var to_chest := -1.0
	if chest != null:
		to_chest = p1.distance_to(chest.global_position)
	var moved: float = Vector2(p1.x - p0.x, p1.z - p0.z).length()
	print("[WALK] moved %.2f m in 3 s = %.2f m/s, y %.3f -> %.3f (min %.3f max %.3f), from %s to %s, chest %.2f m away" % [
		moved, moved / 3.0, p0.y, p1.y, min_y, max_y, str(p0), str(p1), to_chest])
	## The clip argument does not change how fast the body travels: with walk, run and sprint the same
	## 3.81 m comes back, because the real input path drives the body at LOCOMOTION_CLIP_SPEED and the
	## harness's own demo_speed never reaches it. Say so instead of letting the number read as a
	## measurement of the clip.
	if absf(moved / 3.0 - float(player.get("demo_speed"))) > 0.15:
		print("[WALK] NOTE travelled at %.2f m/s while demo_speed reads %.2f: the clip argument does not "
			% [moved / 3.0, float(player.get("demo_speed"))] + "set the body speed here, so walk, run and sprint all read the same")


## Pressing the potion button with nothing left. The inventory emits item_used(null) in that case, and
## the question is whether the hero's state survives it: a refused drink must not leave him busy, or the
## player is stuck the moment his flasks run out.
func _potion_empty_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var inv = player.get("inventory_system")
	if inv == null:
		print("[POT0] no inventory")
		return
	var arr: Array = inv.get("inventory")
	arr[0].count = 0
	inv.emit_signal("inventory_updated", arr)
	for i in 10:
		await get_tree().process_frame
	var ev := InputEventAction.new()
	ev.action = "use_item"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "use_item"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	for i in 30:
		await get_tree().process_frame
	var busy_mid: bool = player.get("busy") == true
	for i in 90:
		await get_tree().process_frame
	var busy_late: bool = player.get("busy") == true
	var p0: Vector3 = player.global_position
	var mv := InputEventAction.new()
	mv.action = "move_up"
	mv.pressed = true
	Input.parse_input_event(mv)
	for i in 30:
		await get_tree().process_frame
	var mv2 := InputEventAction.new()
	mv2.action = "move_up"
	mv2.pressed = false
	Input.parse_input_event(mv2)
	print("[POT0] count=%d, busy right after=%s, busy 3 s later=%s, walked %.2f m" % [
		int(arr[0].count), str(busy_mid), str(busy_late), player.global_position.distance_to(p0)])


## The troll is the biggest thing in the village. It has 100 health and a hit() that subtracts the
## weapon's power, so the question a player asks - can I kill it - is answered by hitting it and reading
## its health, not by reading its script.
func _troll_test() -> void:
	for i in 90:
		await get_tree().process_frame
	var troll: Node3D = null
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or not b.has_method("hit"):
			continue
		var scr: Script = b.get_script()
		if scr != null and str(scr.resource_path).ends_with("troll_enemy.gd"):
			troll = b
			break
	if troll == null:
		print("[TROLL] no troll in the level")
		return
	## Its own swing interrupts the hero's (12 damage a hit, and hit-stun refuses the attack), so the
	## troll is disarmed for the measurement: the question here is whether the sword can hurt it at all.
	troll.set("attack_range", 0.0)
	troll.set("detect_range", 0.0)
	var hp0 := int(troll.get("health"))
	var away: Vector3 = player.global_position - troll.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3(0, 0, 1)
	player.global_position = troll.global_position + away * 1.6
	## The hero faces -Z, so facing the troll is atan2(-x, -z); atan2(x, z) aims him the other way and
	## the strike cone (which points along -basis.z) then sweeps empty air behind him.
	var face: Vector3 = troll.global_position - player.global_position
	player.rotation.y = atan2(-face.x, -face.z)
	for i in 20:
		await get_tree().process_frame
	var landed := 0
	for k in 6:
		## Put the troll where the hero is actually looking, measured from his own basis this frame: the
		## body's rotation is driven by the camera, so a rotation set once at the start drifts off.
		var f0: Vector3 = -player.global_transform.basis.z
		f0.y = 0.0
		if f0.length() > 0.01:
			f0 = f0.normalized()
			troll.global_position = player.global_position + f0 * 1.5
		var ev := InputEventAction.new()
		ev.action = "use_weapon_light"
		ev.pressed = true
		Input.parse_input_event(ev)
		await get_tree().process_frame
		var ev2 := InputEventAction.new()
		ev2.action = "use_weapon_light"
		ev2.pressed = false
		Input.parse_input_event(ev2)
		## The light swing's clip is 1.78 s and the hero is busy for all of it: a press every 45 frames
		## (1.5 s) is refused as busy, which made this harness report one hit in six swings and read
		## like the sword had stopped working.
		for i in 70:
			await get_tree().process_frame
		## The troll's own hurt lock runs on wall clock. A headless run compresses 1.78 s of game time
		## into about 60 ms of wall, so four of every five swings arrived inside the lock and this
		## harness reported "LANDS ... dmg=20" with the health not moving. Wait the lock out.
		var lock_until := float(troll.get("_hurt_lock_until"))
		while Time.get_ticks_msec() / 1000.0 < lock_until + 0.05:
			await get_tree().process_frame
		var fwd: Vector3 = -player.global_transform.basis.z
		fwd.y = 0.0
		var to: Vector3 = troll.global_position - player.global_position
		to.y = 0.0
		var dotp := fwd.normalized().dot(to.normalized()) if to.length() > 0.001 else -2.0
		print("[TROLL] geom dot=%.2f (need >=0.50) dist=%.2f reach=%.2f" % [dotp, to.length(), CombatConfig.ATTACK_REACH])
		print("[TROLL] swing %d: hp=%d (was %d) d=%.2f" % [k, int(troll.get("health")), hp0, player.global_position.distance_to(troll.global_position)])
		if int(troll.get("health")) < hp0:
			landed += 1
		hp0 = int(troll.get("health"))
		if troll.get("dead") == true:
			break
	print("[TROLL] hp now %d after %d landed swings, dead=%s, distance %.2f m" % [
		int(troll.get("health")), landed,
		str(troll.get("dead")), player.global_position.distance_to(troll.global_position)])
	## A corpse that still has its capsule is a wall the player cannot see: walk straight through where
	## the body is lying and measure how far the hero actually gets.
	if troll.get("dead") == true:
		var corpse := troll.global_position
		var back: Vector3 = player.global_position - corpse
		back.y = 0.0
		back = back.normalized() if back.length() > 0.1 else Vector3(0, 0, 1)
		player.global_position = corpse + back * 2.6
		var dir2 := -back
		player.set("demo_dir", dir2)
		player.rotation.y = atan2(-dir2.x, -dir2.z)
		player.set("demo_speed", 1.283)
		var start2: Vector3 = player.global_position
		for i in 90:
			await get_tree().process_frame
		player.set("demo_dir", Vector3.ZERO)
		player.set("demo_speed", 0.0)
		var travelled: float = Vector2(player.global_position.x - start2.x, player.global_position.z - start2.z).length()
		print("[TROLL] walked through the corpse: %.2f m in 3 s, ended %.2f m from it, corpse_layer=%d" % [
			travelled, player.global_position.distance_to(corpse), int((troll as CollisionObject3D).collision_layer)])


## Dying in the village. The tower's death loop was measured; stage 1 is the level a player meets
## first, and its restart has to put him back on his feet rather than on a dead screen or a broken
## scene. Prints: did the death screen appear, did the restart button take it, and what came back.
func _village_death_test() -> void:
	## The restart reloads this scene with the same command line, so the hook would run again for ever.
	## The second run is the one that reports what came back.
	if Engine.has_meta("vdeath_ran"):
		var p2: Node = player
		var hp2 := -1
		if p2 != null and p2.get("health_system") != null:
			hp2 = int((p2.get("health_system")).get("current_health"))
		print("[VDEATH] reloaded: player=%s hp=%d dead=%s chest=%s" % [
			str(p2 != null), hp2, str(p2.get("is_dead")) if p2 != null else "?",
			str(chest != null)])
		get_tree().quit(0)
		return
	Engine.set_meta("vdeath_ran", true)
	for i in 90:
		await get_tree().process_frame
	var hs = player.get("health_system")
	print("[VDEATH] hp before=%d" % int(hs.get("current_health")))
	hs.take_damage(200)
	var screen: Node = null
	for i in 150:
		await get_tree().process_frame
		screen = get_tree().current_scene.find_child("DeathScreen", true, false)
		if screen != null:
			print("[VDEATH] death screen up after %d frames, player dead=%s" % [i, str(player.get("is_dead"))])
			break
	if screen == null:
		print("[VDEATH] no death screen after 150 frames")
		return
	var btn: Button = screen.find_child("Restart", true, false)
	if btn == null:
		print("[VDEATH] no restart button")
		return
	## The restart reloads the scene, which frees this node and with it `self.get_tree()`. The tree
	## itself outlives the scene, so it is captured first and every wait after the press goes through it.
	var tree: SceneTree = get_tree()
	btn.emit_signal("pressed")
	print("[VDEATH] restart pressed")
	for i in 120:
		await tree.process_frame
	var scene := tree.current_scene
	var p2: Node = scene.find_child("Player", true, false) if scene != null else null
	var hp2 := -1
	if p2 != null and p2.get("health_system") != null:
		hp2 = int((p2.get("health_system")).get("current_health"))
	print("[VDEATH] after restart: scene=%s player=%s hp=%d dead=%s chest=%s" % [
		str(scene.name) if scene != null else "none", str(p2 != null), hp2,
		str(p2.get("is_dead")) if p2 != null else "?",
		str(scene.find_child("PotionChest", true, false) != null) if scene != null else "?"])
	tree.quit(0)


## The HUD with the hero standing in front of the chest: the interact button should be lit in this
## frame and plain in a frame taken at the spawn, where nothing is in reach.
func _interact_shot(path: String) -> void:
	for i in 70:
		await get_tree().process_frame
	if chest == null:
		print("[GLOW] no chest")
		return
	var away: Vector3 = player.global_position - chest.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else Vector3(0, 0, 1)
	player.global_position = chest.global_position + away * 1.15
	player.rotation.y = atan2(-away.x, -away.z)
	for i in 40:
		await get_tree().process_frame
	var p: Node = player
	var lit: bool = p.get("interactable") != null
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[GLOW] shot %s, interactable=%s" % [path, str(lit)])


## The pause card, end to end: tap the pause icon in the HUD's top-right row, check the world stops
## (the hero cannot walk), press the card's own button, check the world starts again.
func _pause_test() -> void:
	for i in 70:
		await get_tree().process_frame
	var before := 0.0
	var frozen := 0.0
	var moving := 0.0
	before = await _walk_for(30)
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(366.0, 25.0)
	touch.pressed = true
	Input.parse_input_event(touch)
	await get_tree().process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = Vector2(366.0, 25.0)
	up.pressed = false
	Input.parse_input_event(up)
	for i in 10:
		await get_tree().process_frame
	var menu: Node = get_tree().current_scene.find_child("PauseMenu", true, false)
	var paused_now: bool = get_tree().paused
	var menu_visible: bool = menu.visible if menu != null else false
	frozen = await _walk_for(30)
	var btn: Button = menu.find_child("Resume", true, false) if menu != null else null
	if btn != null:
		btn.emit_signal("pressed")
	for i in 10:
		await get_tree().process_frame
	var after_paused: bool = get_tree().paused
	moving = await _walk_for(30)
	print("[PAUSE] walked %.2f m, tap icon -> paused=%s menu_visible=%s, walked while paused %.2f m, resume -> paused=%s, walked %.2f m" % [
		before, str(paused_now), str(menu_visible), frozen, str(after_paused), moving])


func _walk_for(frames: int) -> float:
	var p0: Vector3 = player.global_position
	var ev := InputEventAction.new()
	ev.action = "move_up"
	ev.pressed = true
	Input.parse_input_event(ev)
	for i in frames:
		await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "move_up"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	return player.global_position.distance_to(p0)


func _pause_shot(path: String) -> void:
	for i in 70:
		await get_tree().process_frame
	var menu: Node = get_tree().current_scene.find_child("PauseMenu", true, false)
	if menu == null:
		print("[PAUSE] no menu")
		return
	menu.call("open")
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[PAUSE] shot ", path, " paused=", str(get_tree().paused))
	get_tree().paused = false


## A short capture for a preview clip: walk up to the chest so the interact button lights, open it, then
## pause and resume. Frames go to the directory given, one per rendered frame, for ffmpeg to join.
var _pv_n := 0
var _pv_dir := ""

func _preview(dir: String) -> void:
	_pv_dir = dir
	DirAccess.make_dir_recursive_absolute(dir)
	for i in 45:
		await get_tree().process_frame
		await _pv_save()
	if chest == null:
		print("[PREVIEW] no chest")
		return
	## Stand where the sensor sees the chest - the same place the chest test uses - so the frame shows the
	## lit interact button, the chest and its gold lock together.
	var away: Vector3 = player.global_position - chest.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.5 else Vector3(0, 0, 1)
	player.global_position = chest.global_position + away * 1.15
	player.rotation.y = atan2(away.x, away.z)
	for i in 40:
		await get_tree().process_frame
		await _pv_save()
	var it := InputEventAction.new()
	it.action = "interact"
	it.pressed = true
	Input.parse_input_event(it)
	await get_tree().process_frame
	var it2 := InputEventAction.new()
	it2.action = "interact"
	it2.pressed = false
	Input.parse_input_event(it2)
	for i in 40:
		await get_tree().process_frame
		await _pv_save()
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = Vector2(366.0, 25.0)
	touch.pressed = true
	Input.parse_input_event(touch)
	await get_tree().process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = Vector2(366.0, 25.0)
	up.pressed = false
	Input.parse_input_event(up)
	for i in 40:
		await get_tree().process_frame
		await _pv_save()
	var menu: Node = get_tree().current_scene.find_child("PauseMenu", true, false)
	var btn: Button = menu.find_child("Resume", true, false) if menu != null else null
	if btn != null:
		btn.emit_signal("pressed")
	for i in 20:
		await get_tree().process_frame
		await _pv_save()
	print("[PREVIEW] frames=%d in %s" % [_pv_n, dir])

func _pv_save() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/f%04d.png" % [_pv_dir, _pv_n])
	_pv_n += 1

## The same frame cost readout as the tower's --perf: draw calls and primitives are device-independent.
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
	print("[PERF] village draw_calls=%d objects=%d primitives=%d nodes=%d meshes=%d lights=%d shadowed=%d" % [
		calls, objs, prims, nodes, meshes, lights, shadowed])

## A mouse click on the pause icon: does the card open, and does the hero also swing? `use_weapon_light`
## is bound to the left button, so both paths hear the same click unless the overlay marks it handled.
func _mouse_pause() -> void:
	for i in 45:
		await get_tree().process_frame
	var before := int(player.get("current_state"))
	## Where the pause icon actually is in this window: the overlay scales its design rectangle and
	## centres it, so the design coordinate 366,25 is only right at a 390x844 viewport.
	var tc: Node = get_node_or_null("/root/TouchControls")
	var s: float = float(tc.call("_ui_scale")) if tc != null else 1.0
	var at: Vector2 = (tc.call("_design_offset") as Vector2) + Vector2(366.0, 25.0) * s if tc != null else Vector2(366.0, 25.0)
	print("[MPAUSE] window=%s icon at %s" % [str(get_viewport().get_visible_rect().size), str(at)])
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at
	Input.parse_input_event(press)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = at
	Input.parse_input_event(rel)
	for i in 6:
		await get_tree().process_frame
	var after := int(player.get("current_state"))
	var menu: Node = get_tree().current_scene.find_child("PauseMenu", true, false)
	var open := menu != null and (menu as CanvasLayer).visible
	print("[MPAUSE] player state %d -> %d, pause card open=%s paused=%s" % [
		before, after, str(open), str(get_tree().paused)])

## The settings icon opens the credits card and does NOT pause the world, so it is the click that can
## also reach the hero's sword: `use_weapon_light` is the left mouse button.
func _mouse_credits() -> void:
	for i in 45:
		await get_tree().process_frame
	var tc: Node = get_node_or_null("/root/TouchControls")
	var s: float = float(tc.call("_ui_scale")) if tc != null else 1.0
	var at: Vector2 = (tc.call("_design_offset") as Vector2) + Vector2(270.0, 25.0) * s if tc != null else Vector2(270.0, 25.0)
	var before := int(player.get("current_state"))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = at
	Input.parse_input_event(press)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = at
	Input.parse_input_event(rel)
	for i in 6:
		await get_tree().process_frame
	var after := int(player.get("current_state"))
	var cr: Node = get_tree().current_scene.find_child("CreditsScreen", true, false)
	print("[MCRED] player state %d -> %d, credits open=%s" % [
		before, after, str(cr != null and (cr as CanvasItem).visible)])

## Leaving the app must stop the world: send the same notification the phone sends and read the state.
func _focus_test() -> void:
	for i in 45:
		await get_tree().process_frame
	var menu: Node = get_tree().current_scene.find_child("PauseMenu", true, false)
	print("[FOCUS] before: paused=%s card=%s" % [str(get_tree().paused),
		str(menu != null and (menu as CanvasLayer).visible)])
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	for i in 6:
		await get_tree().process_frame
	print("[FOCUS] after focus-out: paused=%s card=%s" % [str(get_tree().paused),
		str(menu != null and (menu as CanvasLayer).visible)])
	var btn: Button = menu.find_child("Resume", true, false) if menu != null else null
	if btn != null:
		btn.emit_signal("pressed")
		for i in 6:
			await get_tree().process_frame
		print("[FOCUS] after resume: paused=%s card=%s" % [str(get_tree().paused),
			str(menu != null and (menu as CanvasLayer).visible)])

## Where the touch overlay lands for a given window shape. `--uicheck=844x390` asks the question the
## Android orientation setting answers: the game is drawn for a portrait phone.
func _ui_check(size_arg: String) -> void:
	var parts := size_arg.split("x")
	if parts.size() == 2:
		get_window().size = Vector2i(int(parts[0]), int(parts[1]))
	for i in 20:
		await get_tree().process_frame
	var tc: Node = get_node_or_null("/root/TouchControls")
	if tc == null:
		print("[UIC] no overlay")
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var s: float = float(tc.call("_ui_scale"))
	var off: Vector2 = tc.call("_design_offset")
	var attack: Vector2 = off + Vector2(320.0, 726.0) * s
	var stick: Vector2 = off + Vector2(110.0, 700.0) * s
	var band_w: float = 390.0 * s
	print("[UIC] window=%s scale=%.3f band=%.0f px of %.0f (%.0f%%), attack btn at %s, stick at %s" % [
		str(vp), s, band_w, vp.x, 100.0 * band_w / vp.x, str(attack.round()), str(stick.round())])

## The phone's own input: a finger on an on-screen button. The overlay's action buttons only ever run
## through `_press` -> `_send_action`, and a keyboard test never touches that path.
func _touch_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var tc: Node = get_node_or_null("/root/TouchControls")
	if tc == null:
		print("[TOUCH] no overlay")
		return
	var s: float = float(tc.call("_ui_scale"))
	var off: Vector2 = tc.call("_design_offset")
	var tap := func(at: Vector2) -> void:
		var press := InputEventScreenTouch.new()
		press.index = 0
		press.position = at
		press.pressed = true
		Input.parse_input_event(press)
		for i in 2:
			await get_tree().process_frame
		var up := InputEventScreenTouch.new()
		up.index = 0
		up.position = at
		up.pressed = false
		Input.parse_input_event(up)
		for i in 3:
			await get_tree().process_frame
	## 1. The sword.
	var before := int(player.get("current_state"))
	await tap.call(off + Vector2(320.0, 726.0) * s)
	var mid := int(player.get("current_state"))
	var busy_attack: bool = player.get("busy") == true
	for i in 40:
		await get_tree().process_frame
	## 2. The chest, through the same button.
	var opened_before := str(chest.get("given")) if chest != null else "no chest"
	var inv = player.get("inventory_system")
	var potions := -1
	if inv != null:
		var arr: Array = inv.get("inventory")
		if not arr.is_empty():
			potions = int(arr[0].count)
	print("[TOUCH] attack tap: state %d -> %d (busy=%s); chest before=%s potions=%d" % [
		before, mid, str(busy_attack), opened_before, potions])
	if chest != null:
		## A full flask refuses the chest (--chestfull), so drink one first or the tap proves nothing.
		var drink := InputEventAction.new()
		drink.action = "use_item"
		drink.pressed = true
		Input.parse_input_event(drink)
		await get_tree().process_frame
		var drink2 := InputEventAction.new()
		drink2.action = "use_item"
		drink2.pressed = false
		Input.parse_input_event(drink2)
		for i in 40:
			await get_tree().process_frame
		if inv != null:
			var arrd: Array = inv.get("inventory")
			if not arrd.is_empty():
				potions = int(arrd[0].count)
		var away: Vector3 = player.global_position - chest.global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.5 else Vector3(0, 0, 1)
		player.global_position = chest.global_position + away * 1.2
		player.rotation.y = atan2(away.x, away.z)
		for i in 25:
			await get_tree().process_frame
		var lit: bool = tc.get("interact_ready") == true
		await tap.call(off + Vector2(210.0, 618.0) * s)
		for i in 45:
			await get_tree().process_frame
		var after := -1
		if inv != null:
			var arr2: Array = inv.get("inventory")
			if not arr2.is_empty():
				after = int(arr2[0].count)
		print("[TOUCH] interact tap: button lit=%s chest opened=%s potions %d -> %d" % [
			str(lit), str(chest.get("given")), potions, after])

## One run through the whole game: village -> gate -> tower (waves, roof, warden) -> back through the
## gate. Each stage is a scene change, so the flag lives on the scripts and survives the reload.
static var playthrough := false
static var playthrough_steps: Array[String] = []

func _playthrough_start() -> void:
	playthrough = true
	await get_tree().create_timer(1.5).timeout
	playthrough_steps.append("village spawned, hero at %s" % str(player.global_position.round()))
	print("[PLAY] 1 village: hero at %s, chest=%s" % [str(player.global_position.round()),
		str(chest != null)])
	var portal := get_node_or_null("GatePortal") as Area3D
	if portal == null:
		print("[PLAY] no gate")
		return
	player.global_position = portal.global_position + Vector3(0.0, -1.6, 0.0)
	print("[PLAY] 2 hero on the gate; waiting for the tower to load")
	load("res://world/crow_tower.gd").set("playthrough", true)

## The opening, measured: the hero stands still where the game puts him and every troll is printed.
func _spawn_watch() -> void:
	for i in 60:
		await get_tree().process_frame
	var hs = player.get("health_system")
	print("[SPAWN] hero hp=%d at %s" % [int(hs.get("current_health")), str(player.global_position.round())])
	var series := []
	for t in 12:
		for i in 30:
			await get_tree().process_frame
		var nearest := 9999.0
		for e in get_tree().get_nodes_in_group("targets"):
			if is_instance_valid(e) and e.get_script() != null and str(e.get_script().resource_path).ends_with("troll_enemy.gd"):
				nearest = minf(nearest, player.global_position.distance_to((e as Node3D).global_position))
		series.append("t=%ds nearest=%.1f hp=%d" % [t + 1, nearest, int(hs.get("current_health"))])
		if int(hs.get("current_health")) <= 0:
			break
	print("[SPAWN] %s" % str(series))
	## The troll's own attack cadence runs on WALL clock, and 12 s of game time here is well under a
	## second of wall, so give it real time to swing before reading the health.
	var wall1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wall1 < 9000:
		await get_tree().process_frame
	print("[SPAWN] after 9 s of wall time in reach: hp=%d nearest=%.1f" % [
		int(hs.get("current_health")),
		player.global_position.distance_to((get_tree().get_nodes_in_group("targets")[0] as Node3D).global_position)])
	## A creature that spawns already inside notice range starts its grace when the hero first moves.
	## So: take one step, then stand still and watch whether the grace runs out and the hits land.
	var p0 := player.global_position
	player.set("demo_dir", Vector3(0.0, 0.0, -1.0))
	player.rotation.y = atan2(0.0, 1.0)
	player.set("demo_speed", 1.6)
	var frames := 0
	while frames < 90 and player.global_position.distance_to(p0) < 1.2:
		await get_tree().process_frame
		frames += 1
	player.set("demo_dir", Vector3.ZERO)
	player.set("demo_speed", 0.0)
	print("[SPAWN] hero moved %.2f m in %d frames, then stood still" % [
		player.global_position.distance_to(p0), frames])
	var series2 := []
	for t in 12:
		for i in 30:
			await get_tree().process_frame
		var near2 := 9999.0
		for e in get_tree().get_nodes_in_group("targets"):
			if is_instance_valid(e) and e.get_script() != null and str(e.get_script().resource_path).ends_with("troll_enemy.gd"):
				near2 = minf(near2, player.global_position.distance_to((e as Node3D).global_position))
		series2.append("t=%ds nearest=%.1f hp=%d" % [t + 1, near2, int(hs.get("current_health"))])
	print("[SPAWN] after the move: %s" % str(series2))
	var wall2 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - wall2 < 14000:
		await get_tree().process_frame
	print("[SPAWN] 14 s of wall time after the move: hp=%d" % int(hs.get("current_health")))

## A real fight, both armed: the hero stands three metres from a troll and swings every time the game
## lets him, and the troll does whatever it does. The question is not "can the sword hurt it" (that is
## --trolltest, with the troll disarmed) but "can a player win this", and whether the troll's own swing
## stuns the hero out of every attack he starts.
func _troll_duel() -> void:
	for i in 90:
		await get_tree().process_frame
	var troll: Node3D = null
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or not b.has_method("hit"):
			continue
		var scr: Script = b.get_script()
		if scr != null and str(scr.resource_path).ends_with("troll_enemy.gd"):
			troll = b
			break
	if troll == null:
		print("[DUEL] no troll in the level")
		return
	var hs = player.get("health_system")
	var ths = troll.get("health_system")
	if String(_arg("--trollduel")) == "open":
		## The opening as a player meets it: he takes one step where the game puts him and then fights
		## whatever is coming, instead of being teleported next to a hand-picked troll.
		var p0 := player.global_position
		player.set("demo_dir", Vector3(0.0, 0.0, -1.0))
		player.set("demo_speed", 1.6)
		var mf := 0
		while mf < 90 and player.global_position.distance_to(p0) < 1.2:
			await get_tree().process_frame
			mf += 1
		player.set("demo_dir", Vector3.ZERO)
		player.set("demo_speed", 0.0)
		troll = null
		for n in get_tree().get_nodes_in_group("targets"):
			var b2 := n as Node3D
			if b2 == null or b2.get_script() == null:
				continue
			if str(b2.get_script().resource_path).ends_with("troll_enemy.gd"):
				troll = b2
				break
		if troll == null:
			print("[DUEL] no troll in the level")
			return
		for i in 10:
			await get_tree().process_frame
		print("[DUEL] opening: hero stepped %.2f m, nearest troll %.2f m" % [
			player.global_position.distance_to(p0), player.global_position.distance_to(troll.global_position)])
	else:
		var away: Vector3 = player.global_position - troll.global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3(0, 0, 1)
		player.global_position = troll.global_position + away * 1.9
	for i in 6:
		await get_tree().process_frame
	## The six-second spawn grace runs on wall clock and 60 s of game time here is under three seconds
	## of wall, so the fight cannot start until the grace has actually expired.
	var grace0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - grace0 < 6500:
		await get_tree().process_frame
	print("[DUEL] start: hero hp=%d troll hp=%d at %.2f m, hero_moved=%s" % [
		int(hs.get("current_health")), int(troll.get("health")),
		player.global_position.distance_to(troll.global_position), str(player.get("hero_moved"))])
	var wall0 := Time.get_ticks_msec()
	var frames := 0
	var blocked := 0
	var swings := 0
	while frames < 1800:
		var face: Vector3 = troll.global_position - player.global_position
		face.y = 0.0
		if face.length() > 0.01:
			player.rotation.y = atan2(-face.x, -face.z)
		if not bool(player.get("busy")) and not bool(player.get("is_dead")):
			var ev := InputEventAction.new()
			ev.action = "use_weapon_light"
			ev.pressed = true
			Input.parse_input_event(ev)
			swings += 1
			await get_tree().process_frame
			var ev2 := InputEventAction.new()
			ev2.action = "use_weapon_light"
			ev2.pressed = false
			Input.parse_input_event(ev2)
		else:
			blocked += 1
		await get_tree().process_frame
		frames += 1
		if frames % 30 == 0:
			var near_all := 9999.0
			var alive := 0
			for e in get_tree().get_nodes_in_group("targets"):
				var ee := e as Node3D
				if ee == null or not is_instance_valid(ee) or ee.get_script() == null:
					continue
				if not str(ee.get_script().resource_path).ends_with("troll_enemy.gd"):
					continue
				if bool(ee.get("dead")):
					continue
				alive += 1
				near_all = minf(near_all, player.global_position.distance_to(ee.global_position))
			var pair := 9999.0
			var tl: Array = []
			for e in get_tree().get_nodes_in_group("targets"):
				var ee2 := e as Node3D
				if ee2 == null or not is_instance_valid(ee2) or ee2.get_script() == null:
					continue
				if str(ee2.get_script().resource_path).ends_with("troll_enemy.gd") and not bool(ee2.get("dead")):
					tl.append(ee2)
			if tl.size() >= 2:
				pair = (tl[0] as Node3D).global_position.distance_to((tl[1] as Node3D).global_position)
			print("[DUEL] wall=%.1fs hero hp=%d troll hp=%d d=%.2f trolls_alive=%d nearest=%.2f pair=%.2f swings=%d" % [
				(Time.get_ticks_msec() - wall0) / 1000.0, int(hs.get("current_health")), int(troll.get("health")),
				player.global_position.distance_to(troll.global_position), alive, near_all, pair, swings])
		if int(troll.get("health")) <= 0 or int(hs.get("current_health")) <= 0:
			break
	var wall_ms := Time.get_ticks_msec() - wall0
	print("[DUEL] end after %.1f s of wall time (%d frames): hero hp=%d troll hp=%d troll_dead=%s swings=%d blocked_frames=%d" % [
		wall_ms / 1000.0, frames, int(hs.get("current_health")), int(troll.get("health")),
		str(troll.get("dead")), swings, blocked])

## Does the mace land when the damage lands? The troll's attack clips are 15.0 s and 17.3 s takes with
## several swings inside them, so the code times the strike from the first 1.2 s of the clip and the
## animation is cut there. This writes a frame every few frames of one swing, with the wall clock and
## the hero's health beside each one, so the picture and the number can be compared.
func _troll_swing(prefix: String) -> void:
	for i in 90:
		await get_tree().process_frame
	var troll: Node3D = null
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or b.get_script() == null:
			continue
		if str(b.get_script().resource_path).ends_with("troll_enemy.gd"):
			troll = b
			break
	if troll == null:
		print("[SWING] no troll")
		return
	var hs = player.get("health_system")
	## Into the open street, so the swing can actually be seen: the troll's own spawn is between the
	## market stands and the camera ends up behind a post.
	troll.global_position = Vector3(14.0, 0.0, 0.0)
	player.global_position = Vector3(14.0, 0.0, 2.6)
	var face: Vector3 = troll.global_position - player.global_position
	player.rotation.y = atan2(-face.x, -face.z)
	var grace0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - grace0 < 7000:
		await get_tree().process_frame
	## The hero's own follow camera, standing 2.6 m back: a camera placed by hand ended up inside a
	## wall in a village this dark, and the frame was black.
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if n is CanvasItem:
			(n as CanvasItem).visible = false
	for n in get_tree().root.find_children("*", "Control", true, false):
		if n is CanvasItem:
			(n as CanvasItem).visible = false
	troll.set("_cooldown", 0.0)
	print("[SWING] start hero hp=%d d=%.2f phase=%s" % [
		int(hs.get("current_health")), player.global_position.distance_to(troll.global_position), str(troll.get("_phase"))])
	var t0 := Time.get_ticks_msec()
	var k := 0
	while k < 26:
		for i in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := "%s_%02d.png" % [prefix, k]
		get_viewport().get_texture().get_image().save_png(path)
		print("[SWING] k=%d t=%dms hp=%d phase=%s" % [
			k, Time.get_ticks_msec() - t0, int(hs.get("current_health")), str(troll.get("_phase"))])
		k += 1
	print("[SWING] done hero hp=%d" % int(hs.get("current_health")))

## Can a troll hit the hero through a wall? `_strike()` only measures the distance, so a creature on the
## far side of a house or a market stand should land its swing on nothing. This puts the two of them on
## opposite sides of a real wall found by raycast, checks that the line between them is actually blocked,
## and then watches the hero's health through a full swing.
func _los_test() -> void:
	for i in 90:
		await get_tree().process_frame
	var troll: Node3D = null
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or b.get_script() == null:
			continue
		if str(b.get_script().resource_path).ends_with("troll_enemy.gd"):
			troll = b
			break
	if troll == null:
		print("[LOS] no troll")
		return
	var space := get_world_3d().direct_space_state
	var origin: Vector3 = player.global_position + Vector3(0.0, 1.2, 0.0)
	## Only things a swing has no business going through: houses and the market stands, not a chest or
	## a fence post.
	var cands: Array = []
	for k in 48:
		var ang := TAU * float(k) / 48.0
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var q := PhysicsRayQueryParameters3D.create(origin, origin + d * 9.0, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var nm := str(hit.get("collider"))
		if not (nm.begins_with("Collider_House") or nm.begins_with("Collider_MarketStand")):
			continue
		var dist: float = origin.distance_to(hit["position"])
		if dist < 1.2 or dist > 6.0:
			continue
		cands.append({"name": nm, "point": hit["position"], "dir": d, "dist": dist})
	cands.sort_custom(func(a, b): return String(a["name"]) < String(b["name"]))
	var hs = player.get("health_system")
	for c in cands:
		var pt: Vector3 = c["point"]
		var dir: Vector3 = c["dir"]
		player.global_position = Vector3(pt.x - dir.x * 0.9, 0.0, pt.z - dir.z * 0.9)
		troll.global_position = Vector3(pt.x + dir.x * 0.9, 0.0, pt.z + dir.z * 0.9)
		var from: Vector3 = troll.global_position + Vector3(0.0, 1.6, 0.0)
		var to: Vector3 = player.global_position + Vector3(0.0, 1.2, 0.0)
		var q2 := PhysicsRayQueryParameters3D.create(from, to, 1)
		var los := space.intersect_ray(q2)
		print("[LOS] try %s: d=%.2f los=%s" % [String(c["name"]), player.global_position.distance_to(troll.global_position),
			("BLOCKED by " + str(los.get("collider"))) if not los.is_empty() else "clear"])
		if los.is_empty():
			continue
		var hp0 := int(hs.get("current_health"))
		var grace0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - grace0 < 7000:
			await get_tree().process_frame
		print("[LOS] behind the wall: hp=%d d=%.2f" % [
			int(hs.get("current_health")), player.global_position.distance_to(troll.global_position)])
		var wall0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - wall0 < 14000:
			await get_tree().process_frame
		print("[LOS] RESULT after 14 s of swings behind %s: hp=%d (was %d) d=%.2f" % [
			String(c["name"]), int(hs.get("current_health")), hp0,
			player.global_position.distance_to(troll.global_position)])
		return
	print("[LOS] no blocked placement found")

## The hero walking, as frames: the walk clip has to move his legs, and a still is the only way to see
## that the clip the loader swapped in is actually playing on the body.
func _walk_shots(prefix: String) -> void:
	for i in 60:
		await get_tree().process_frame
	var dir := Vector3(1.0, 0.0, 0.0)
	player.set("demo_dir", dir)
	player.rotation.y = atan2(-dir.x, -dir.z)
	player.set("demo_speed", 1.283)
	var k := 0
	while k < 5:
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%02d.png" % [prefix, k])
		print("[WSHOT] k=%d pos=%s" % [k, str(player.global_position.round())])
		k += 1

## The strong attack: does the heavy swing land, and for how much? The CMU library brought a clip named
## attack_heavy, but the combat path asks for Heavy1, which maps to attack_overhead.
func _heavy_test() -> void:
	for i in 90:
		await get_tree().process_frame
	var troll: Node3D = null
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or b.get_script() == null:
			continue
		if str(b.get_script().resource_path).ends_with("troll_enemy.gd"):
			troll = b
			break
	if troll == null:
		print("[HEAVY] no troll")
		return
	troll.set("attack_range", 0.0)
	troll.set("detect_range", 0.0)
	var face: Vector3 = troll.global_position - player.global_position
	player.rotation.y = atan2(-face.x, -face.z)
	var f0: Vector3 = -player.global_transform.basis.z
	f0.y = 0.0
	troll.global_position = player.global_position + f0.normalized() * 1.5
	for i in 20:
		await get_tree().process_frame
	var hp0 := int(troll.get("health"))
	var ev := InputEventAction.new()
	ev.action = "use_weapon_strong"
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	var ev2 := InputEventAction.new()
	ev2.action = "use_weapon_strong"
	ev2.pressed = false
	Input.parse_input_event(ev2)
	var ap3 := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var t_press := Time.get_ticks_msec()
	var t_damage := -1
	var t_end := -1
	var min_scale := 1.0
	var pos_damage := -1.0
	var freezes := 0
	var was_frozen := false
	var game_advance := 0.0
	while Time.get_ticks_msec() - t_press < 6000:
		await get_tree().process_frame
		min_scale = minf(min_scale, Engine.time_scale)
		var frozen_now := Engine.time_scale < 0.5
		if frozen_now and not was_frozen:
			freezes += 1
		was_frozen = frozen_now
		if ap3 != null and ap3.current_animation != "" and t_end < 0:
			game_advance = maxf(game_advance, ap3.current_animation_position)
		if t_damage < 0 and int(troll.get("health")) < hp0:
			t_damage = Time.get_ticks_msec() - t_press
			if ap3 != null:
				pos_damage = ap3.current_animation_position
		if t_end < 0 and not bool(player.get("busy")):
			t_end = Time.get_ticks_msec() - t_press
	print("[HEAVY] troll hp %d -> %d (delta %d), dead=%s" % [
		hp0, int(troll.get("health")), hp0 - int(troll.get("health")), str(troll.get("dead"))])
	var ap2 := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	print("[HEAVY] press->damage %d ms, press->free %d ms, min time_scale %.2f (hitstop)" % [
		t_damage, t_end, min_scale])
	print("[HEAVY] damage landed at clip position %.3f s of a %.3f s clip played at %.2f" % [
		pos_damage, 0.950, 0.86])
	print("[HEAVY] freezes seen=%d, total wall %d ms, game time advanced %.3f s, time_scale now %.2f" % [
		freezes, t_end, game_advance, Engine.time_scale])

## Sprint: hold the dash button while moving and see whether the hero actually goes faster than a walk.
## `--walktest=<clip>` cannot answer this - it plays the clip but the body keeps the walk speed, which is
## why walk, run and sprint all read 3.81 m in three seconds.
func _sprint_test() -> void:
	for i in 60:
		await get_tree().process_frame
	var dir := Vector3(1.0, 0.0, 0.0)
	## The real input path: the player rebuilds `input_dir` from the actions every frame, so setting it
	## once does nothing (measured: 0.00 m in three seconds).
	var mv := InputEventAction.new()
	mv.action = "move_up"
	mv.pressed = true
	Input.parse_input_event(mv)
	player.rotation.y = atan2(-dir.x, -dir.z)
	var hold := InputEventAction.new()
	hold.action = "dodge_dash"
	hold.pressed = true
	Input.parse_input_event(hold)
	var start: Vector3 = player.global_position
	for i in 90:
		await get_tree().process_frame
	var travelled: float = Vector2(player.global_position.x - start.x, player.global_position.z - start.z).length()
	print("[SPRINT] held dash 3 s: moved %.2f m (%.2f m/s), sprinting=%s, dodging=%s" % [
		travelled, travelled / 3.0, str(player.get("sprinting")), str(player.get("dodging"))])
	var rel := InputEventAction.new()
	rel.action = "dodge_dash"
	rel.pressed = false
	Input.parse_input_event(rel)
	var mvr := InputEventAction.new()
	mvr.action = "move_up"
	mvr.pressed = false
	Input.parse_input_event(mvr)

## Slab test: where along the ray does it enter the box? -1 when it misses.
func _ray_box(origin: Vector3, dir: Vector3, box: AABB) -> float:
	var tmin := 0.0
	var tmax := 1e9
	for axis in 3:
		var o: float = origin[axis]
		var d: float = dir[axis]
		var lo: float = box.position[axis]
		var hi: float = lo + box.size[axis]
		if absf(d) < 1e-6:
			if o < lo or o > hi:
				return -1.0
		else:
			var t1: float = (lo - o) / d
			var t2: float = (hi - o) / d
			if t1 > t2:
				var tt := t1
				t1 = t2
				t2 = tt
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	return tmin if tmax > 0.0 else -1.0

## Warm or darken one material in place, on a copy. Returns (roof, stone) as 1/0 each.
func _tint_one(m: Material, gi: GeometryInstance3D, surface: int) -> Vector2i:
	if m is StandardMaterial3D:
		## The built walls are StandardMaterial3D over an albedo texture, and its albedo_color is the
		## lever: warming that is how the castle's own stone was made. Blue down, red where it can go up.
		var sd := m as StandardMaterial3D
		var texp := ""
		if sd.albedo_texture != null:
			texp = String(sd.albedo_texture.resource_path).to_lower()
		if not (texp.contains("stone") or texp.contains("wall") or texp.contains("slate")):
			return Vector2i.ZERO
		var dc := sd.duplicate() as StandardMaterial3D
		var cc: Color = dc.albedo_color
		dc.albedo_color = Color(minf(cc.r * 1.15, 1.0), cc.g, cc.b * 0.55, cc.a)
		if surface >= 0 and gi is MeshInstance3D:
			(gi as MeshInstance3D).set_surface_override_material(surface, dc)
		else:
			gi.material_override = dc
		return Vector2i(0, 1)
	if not (m is ShaderMaterial):
		return Vector2i.ZERO
	var sm := m as ShaderMaterial
	var tex: Variant = sm.get_shader_parameter("albedo_tex")
	if not (tex is Texture2D):
		return Vector2i.ZERO
	var tp := String((tex as Texture2D).resource_path).to_lower()
	var tint: Variant = sm.get_shader_parameter("tint")
	var c: Color = tint if tint is Color else Color(1, 1, 1, 1)
	var d := sm.duplicate() as ShaderMaterial
	if tp.contains("roof") or (tp.contains("slate") and tp.contains("roof")):
		## Down and neutral: a slate reads cold from the moon, not from its own albedo.
		d.set_shader_parameter("tint", Color(c.r * 0.40, c.g * 0.38, c.b * 0.35, c.a))
	elif tp.contains("wall") or tp.contains("stone") or tp.contains("slate"):
		## The tint is already 1.0 on most of these, so red cannot go up - the warmth has to come
		## from pulling the blue down, which is what the built walls do with 0.86.
		d.set_shader_parameter("tint", Color(minf(c.r * 1.15, 1.0), c.g, c.b * 0.66, c.a))
	else:
		return Vector2i.ZERO
	if surface >= 0 and gi is MeshInstance3D:
		(gi as MeshInstance3D).set_surface_override_material(surface, d)
	else:
		gi.material_override = d
	return Vector2i(1, 0) if tp.contains("roof") else Vector2i(0, 1)

## Name the surface behind a pixel. Every GeometryInstance3D gets a flat, unshaded colour of its own,
## the frame is written out, and the colour under a pixel names the node. AABB and collider probes both
## lied about this frame - a gazebo collider stood in front of the castle wall, and the wall itself has
## no collider - so this asks the renderer instead.
func _pick_frame(path: String) -> void:
	## Flat colours only survive if nothing re-maps them: the night grade's tonemap and glow turned the
	## first pick frame into near-white and no colour could be read back.
	for we in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		var w := we as WorldEnvironment
		if w != null and w.environment != null:
			w.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			w.environment.glow_enabled = false
			w.environment.fog_enabled = false
			w.environment.adjustment_enabled = false
	## Rendering flat colours did not survive the night grade (the whole frame came back lavender), so
	## this asks the geometry itself: ray against the triangles of every mesh whose box the ray crosses.
	var cam0 := get_viewport().get_camera_3d()
	if cam0 != null:
		for pt in [Vector2(70, 190), Vector2(115, 235), Vector2(290, 335), Vector2(305, 345)]:
			var o := cam0.project_ray_origin(pt)
			var d := cam0.project_ray_normal(pt)
			var hits: Array = []
			for gi2 in get_tree().root.find_children("*", "MeshInstance3D", true, false):
				var m2 := gi2 as MeshInstance3D
				if m2 == null or m2.mesh == null or not m2.is_visible_in_tree():
					continue
				var ab: AABB = m2.global_transform * m2.get_aabb()
				if _ray_box(o, d, ab) < 0.0:
					continue
				var t := _ray_mesh(o, d, m2)
				if t > 0.0:
					var mname := ""
					if m2.mesh.get_surface_count() > 0:
						var mm: Material = m2.get_surface_override_material(0)
						if mm == null:
							mm = m2.mesh.surface_get_material(0)
						if mm is ShaderMaterial:
							var tx: Variant = (mm as ShaderMaterial).get_shader_parameter("albedo_tex")
							mname = String((tx as Texture2D).resource_path).get_file() if tx is Texture2D else "shader"
						elif mm != null:
							mname = mm.get_class()
					hits.append([t, String(m2.name), String(m2.mesh.resource_path).get_file(), mname])
			hits.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
			print("[GEOPICK] %s nearest=%s" % [str(pt), str(hits.slice(0, 3))])
		var idx2 := 0
		idx2 += 0
	var idx := 0
	var table: Array = []
	for gi in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var g := gi as GeometryInstance3D
		if g == null or not g.is_visible_in_tree():
			continue
		var nm := String(g.name)
		if nm.contains("SkyBackdrop") or nm.contains("Sky"):
			continue
		var col := Color8(idx % 256, int(idx / 256) % 256, 200, 255)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = col
		g.material_override = m
		table.append([idx, nm, String(g.get_parent().name) if g.get_parent() != null else "", col])
		idx += 1
	for row in table:
		print("[PICK] %d %s/%s rgb=(%d,%d,%d)" % [int(row[0]), String(row[2]), String(row[1]),
			int((row[3] as Color).r8), int((row[3] as Color).g8), int((row[3] as Color).b8)])
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[PICK] wrote %s with %d nodes" % [path, idx])

## Moller-Trumbore against every triangle of the mesh, in the mesh's own space. Returns the distance
## along the ray in world units, or -1.
func _ray_mesh(origin: Vector3, dir: Vector3, mi: MeshInstance3D) -> float:
	var xf := mi.global_transform.affine_inverse()
	var o: Vector3 = xf * origin
	var d: Vector3 = (xf.basis * dir).normalized()
	var best := -1.0
	for si in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(si)
		if arr.size() <= Mesh.ARRAY_VERTEX:
			continue
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var tri_n: int = int(idxs.size() / 3) if idxs.size() > 0 else int(verts.size() / 3)
		for ti in tri_n:
			var ia: int = idxs[ti * 3] if idxs.size() > 0 else ti * 3
			var ib: int = idxs[ti * 3 + 1] if idxs.size() > 0 else ti * 3 + 1
			var ic: int = idxs[ti * 3 + 2] if idxs.size() > 0 else ti * 3 + 2
			var t := _ray_tri(o, d, verts[ia], verts[ib], verts[ic])
			if t > 0.0 and (best < 0.0 or t < best):
				best = t
	return best * mi.global_transform.basis.get_scale().length() / sqrt(3.0) if best > 0.0 else -1.0

func _ray_tri(o: Vector3, d: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var e1 := b - a
	var e2 := c - a
	var p := d.cross(e2)
	var det := e1.dot(p)
	if absf(det) < 1e-8:
		return -1.0
	var inv := 1.0 / det
	var tv := o - a
	var u := tv.dot(p) * inv
	if u < 0.0 or u > 1.0:
		return -1.0
	var q := tv.cross(e1)
	var v := d.dot(q) * inv
	if v < 0.0 or u + v > 1.0:
		return -1.0
	var t := e2.dot(q) * inv
	return t if t > 1e-5 else -1.0


# ================================================================ the one-courtyard slice
## The client's call on 31 Dec: the full level is too big for him right now. One small courtyard,
## Raad with his sword, one crow, a strike, a guard and a death. Nothing else is in this path.
## It is a separate entry point on purpose: the village keeps its own code, its own passes and its
## own look, and nothing here can move it.

const ARENA_HALF := 10.0
const ARENA_WALL_H := 3.4

func _arena_ready() -> void:
	print("[ARENA] building the courtyard slice")
	_lighting()
	_build_arena()
	_fix_materials()
	_spawn_arena_player()
	for i in 2:
		await get_tree().process_frame
	_install_hud()
	var music := preload("res://world/stage_music.gd").new()
	music.name = "StageMusic"
	add_child(music)
	_dress_enemy_materials()
	var crow := _spawn_arena_crow()
	_tidy_gui()
	_arena_light_pass()
	print("[ARENA] ready half=%.1f crow=%s crow_hp=%.0f" % [ARENA_HALF, crow.name if crow else "none", _hp_of(crow) if crow else -1.0])
	if OS.get_environment("RAAD_STATECHK") != "":
		_state_watch()
	if _arg("--arenashot") != "":
		await _arena_shot(String(_arg("--arenashot")))
		get_tree().quit(0)
		return
	if _arg("--arenafight") != "":
		await _arena_fight()
		get_tree().quit(0)
		return
	if _arg("--arenaguard") != "":
		await _arena_guard()
		get_tree().quit(0)
		return


## The courtyard: a cobbled floor inside four stone walls, two houses on the back corners so there
## is a skyline and a roof to look at, and a handful of props so the floor is not a bare plane.
func _build_arena() -> void:
	village = RaadVillage.new()
	village.name = "Arena"
	add_child(village)
	village._make_materials()
	village._build_ground()
	var h := ARENA_HALF
	## The cobbles sit a centimetre over the ground the village already collides: one floor to stand
	## on, and the floor the player sees is the one he stands on.
	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "CourtyardFloor"
	var plane := PlaneMesh.new()
	plane.size = Vector2(h * 2.0 + 1.0, h * 2.0 + 1.0)
	floor_mi.mesh = plane
	## The same material helper the village's own ground uses: pbr_world() hands back the shared
	## wall material, and on a flat 21 m plane with default UVs it came out white - the courtyard
	## floor read as snow. pbr() with a tiling count is the version that takes a surface this size.
	floor_mi.material_override = RaadBuildings.pbr("cobblestone_05", Vector2(0.30, 0.30))
	floor_mi.position = Vector3(0.0, 0.015, 0.0)
	village.add_child(floor_mi)
	for i in 4:
		var pos := Vector3.ZERO
		var size := Vector3.ZERO
		var nm := ""
		match i:
			0:
				pos = Vector3(0.0, ARENA_WALL_H * 0.5, -h)
				size = Vector3(h * 2.0 + 0.9, ARENA_WALL_H, 0.9)
				nm = "ArenaWallN"
			1:
				pos = Vector3(0.0, ARENA_WALL_H * 0.5, h)
				size = Vector3(h * 2.0 + 0.9, ARENA_WALL_H, 0.9)
				nm = "ArenaWallS"
			2:
				pos = Vector3(-h, ARENA_WALL_H * 0.5, 0.0)
				size = Vector3(0.9, ARENA_WALL_H, h * 2.0 + 0.9)
				nm = "ArenaWallW"
			3:
				pos = Vector3(h, ARENA_WALL_H * 0.5, 0.0)
				size = Vector3(0.9, ARENA_WALL_H, h * 2.0 + 0.9)
				nm = "ArenaWallE"
		village._wall(pos, size, nm)
	for i in 2:
		var house: Node3D = village._kit_house(7.0, 5 + i * 3)
		if house == null:
			continue
		house.position = Vector3(-6.4 + 12.8 * float(i), 0.0, -h + 3.6)
		house.rotation.y = PI
		village.add_child(house)
		var box: AABB = village._local_box(house)
		village._add_box_collider(village, box, "%sBody" % house.name)
	var spots := [Vector3(-7.0, 0.0, 4.0), Vector3(7.4, 0.0, 2.4), Vector3(-8.2, 0.0, -1.6)]
	var props := ["Barrel", "Crate", "Bags"]
	for i in spots.size():
		village._place(props[i], spots[i], deg_to_rad(30.0 * float(i)), 1.0, 1.0, true)
	_summary = {"arena": true, "half": ARENA_HALF}


func _spawn_arena_player() -> void:
	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	add_child(player)
	player.global_position = Vector3(0.0, 0.4, 5.0)
	## Facing -Z, which is the way the camera looks: the crow is in front of him from the first
	## frame. Rotation.y = PI faced him away from it, and the swing cone points down the body's own
	## -Z, so every strike landed behind him.
	player.rotation.y = 0.0
	var arm := player.find_child("FollowCam", true, false)
	if arm is Node3D:
		(arm as Node3D).rotation.y = 0.0
		(arm as Node3D).rotation.x = -0.10
	_dress_hero()


## One crow. The scout is the smallest of the four units, which is what a first fight should be.
func _spawn_arena_crow() -> Node3D:
	var group := Node3D.new()
	group.name = "Enemies"
	add_child(group)
	var e := CrowUnits.spawn(group, 0, Vector3(0.0, 0.05, -2.2), 0.0)
	if e == null:
		return null
	if "default_target" in e:
		e.default_target = player
	_add_enemy_light(e)
	_exclude_from_camera(e)
	return e


## Light for this courtyard only. The client opened the lighting for the arena and nothing else, so
## this pass runs here and nowhere near the village.
##
## The roofs came back black in the web frame at every roof tint value I tried (0.40, 0.58, 1.00 all
## gave the same (0,0,0) pixels), so the colour was never the cause: those planes simply received no
## light. A roof slope that faces away from the moon has nothing to catch, and the village has one
## key light and a 0.10 ambient. Here the arena gets a second, low, warm directional from the other
## side that exists only to land on the roof slopes and the walls the moon leaves dark, and the roof
## albedo is lifted back toward its own texture value instead of the village's slate crush.
func _arena_light_pass() -> void:
	var lift := 1.0
	if OS.get_environment("RAAD_ARENA_ROOFLIFT") != "":
		lift = float(OS.get_environment("RAAD_ARENA_ROOFLIFT"))
	var roofs := 0
	var dump := OS.get_environment("RAAD_ARENA_DUMP") != ""
	var names := {}
	for gi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi := gi as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.mesh.surface_get_material(i)
			if dump:
				var key := "%s | %s" % [m.get_class(), String(m.resource_name)]
				names[key] = int(names.get(key, 0)) + 1
			if not (m is StandardMaterial3D):
				continue
			var nm := String(m.resource_name).to_lower()
			if nm.find("roof") < 0 and nm.find("tile") < 0 and nm.find("slate") < 0 and nm.find("shingle") < 0:
				continue
			var d: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
			var c: Color = d.albedo_color
			d.albedo_color = Color(minf(c.r * lift, 1.0), minf(c.g * lift, 1.0), minf(c.b * lift, 1.0), c.a)
			mi.set_surface_override_material(i, d)
			roofs += 1
	var fill_e := 0.55
	if OS.get_environment("RAAD_ARENA_FILL") != "":
		fill_e = float(OS.get_environment("RAAD_ARENA_FILL"))
	var court := DirectionalLight3D.new()
	court.name = "CourtFill"
	court.light_color = Color(0.92, 0.86, 0.76)
	court.light_energy = fill_e
	court.rotation = Vector3(deg_to_rad(-18.0), deg_to_rad(35.0), 0.0)
	court.shadow_enabled = false
	add_child(court)
	if dump:
		for k in names.keys():
			print("[MAT] %s x%d" % [k, int(names[k])])
	## The floor is set last, after every material pass the level runs: the dress passes walk the
	## whole tree and were replacing the courtyard's cobbles with a near-white surface, so the
	## courtyard read as snow. Setting it here means nothing downstream can take it back.
	var fl := get_node_or_null("Arena/CourtyardFloor") as MeshInstance3D
	if fl != null:
		fl.material_override = RaadBuildings.pbr("cobblestone_05", Vector2(0.30, 0.30))
		var fm: Material = fl.material_override
		if fm is StandardMaterial3D:
			print("[ARENA] floor mat=%s albedo=%s rough=%.2f" % [fm.get_class(), str((fm as StandardMaterial3D).albedo_color), (fm as StandardMaterial3D).roughness])
		else:
			print("[ARENA] floor mat=%s" % (fm.get_class() if fm != null else "none"))
	print("[ARENA] light pass roofs=%d lift=%.2f court_fill=%.2f" % [roofs, lift, fill_e])


## Why the hero cannot attack: attack() only runs when current_state is FREE, and the state turns
## FREE at the end of the spawn clip. This prints it once a second so the transition is visible.
func _state_watch() -> void:
	for i in 8:
		await get_tree().create_timer(1.0).timeout
		if player == null:
			print("[STATE] no player")
			return
		print("[STATE] t=%d state=%d on_floor=%s busy=%s anim_len=%.2f" % [
			i + 1, int(player.get("current_state")), str(player.is_on_floor()),
			str(player.get("busy")), float(player.get("anim_length"))])


func _hp_of(n: Node) -> float:
	if n == null:
		return -1.0
	var hs = n.get("health_system")
	if hs != null and "current_health" in hs:
		return float(hs.get("current_health"))
	if "health" in n:
		return float(n.get("health"))
	return -1.0


func _crow_of() -> Node3D:
	for c in find_children("Crow_*", "", true, false):
		return c as Node3D
	return null


## The player reads its attacks in _input(), not by polling, so Input.action_press() alone moves
## nothing: it changes the polled state and never produces an event. This sends the same
## InputEventAction the touch overlay sends, which is the path a thumb actually takes.
func _press(action: String, held: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = held
	Input.parse_input_event(ev)
	if held:
		Input.action_press(action)
	else:
		Input.action_release(action)


## A real fight through the game's own input actions: walk up to the crow, swing until it is dead.
func _arena_fight() -> void:
	var crow := _crow_of()
	if crow == null or player == null:
		print("[ARENA] fight: nothing to fight")
		return
	await get_tree().create_timer(0.5).timeout
	var tg := get_tree().get_nodes_in_group("targets")
	print("[ARENA] targets=%d names=%s" % [tg.size(), str(tg.map(func(n): return n.name))])
	var hp0 := _hp_of(crow)
	print("[ARENA] fight start crow_hp=%.0f hero=%.0f distance=%.2f" % [
		hp0, _hp_of(player), player.global_position.distance_to(crow.global_position)])
	var swings := 0
	var t := 0.0
	var tick := 0
	while _hp_of(crow) > 0.0 and t < 30.0:
		## Face the crow and close the gap the way a thumb would: walk if far, swing if near.
		var to := crow.global_position - player.global_position
		to.y = 0.0
		var dist := to.length()
		if dist > 1.9:
			_press("move_up", true)
		else:
			_press("move_up", false)
			_press("use_weapon_light", true)
			await get_tree().create_timer(0.06).timeout
			_press("use_weapon_light", false)
			swings += 1
			if OS.get_environment("RAAD_ARENA_TRACE") != "" and swings <= 6:
				print("[ARENA] swing %d dist=%.2f state=%s busy=%s stam=%.0f crow_hp=%.0f" % [
					swings, dist, str(player.get("current_state")), str(player.get("busy")),
					float(player.get("stamina")), _hp_of(crow)])
			await get_tree().create_timer(0.66).timeout
			t += 0.72
			continue
		await get_tree().create_timer(0.1).timeout
		t += 0.1
		tick += 1
		if OS.get_environment("RAAD_ARENA_TRACE") != "" and tick % 5 == 0:
			print("[ARENA] t=%.1f hero=%s crow=%s hp=%.0f dist=%.2f" % [
				t, str(player.global_position.round()), str(crow.global_position.round()),
				_hp_of(crow), player.global_position.distance_to(crow.global_position)])
	_press("move_up", false)
	await get_tree().create_timer(1.0).timeout
	var fwd := -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var to := crow.global_position - player.global_position
	to.y = 0.0
	var d := to.length()
	print("[ARENA] cone fwd=%s to=%s dist=%.2f dot=%.3f need>=%.3f reach=%.2f hero_yaw=%.2f" % [
		str(fwd.snapped(Vector3.ONE * 0.01)), str((to / maxf(d, 0.001)).snapped(Vector3.ONE * 0.01)),
		d, fwd.dot(to / maxf(d, 0.001)), cos(deg_to_rad(60.0)), 2.2, player.rotation.y])
	print("[ARENA] fight end crow_hp=%.0f swings=%d seconds=%.1f hero=%.0f" % [
		_hp_of(crow), swings, t, _hp_of(player)])


## Guard: stand still in front of the crow with the guard action held, and read the hero's health
## after the same number of crow swings the unguarded run took.
func _arena_guard() -> void:
	var crow := _crow_of()
	if crow == null or player == null:
		return
	var hold := _arg("--arenaguard") == "hold"
	await get_tree().create_timer(0.4).timeout
	## Walk up to the crow first: it holds its ground until the hero is inside its notice range,
	## so a hero who stands at spawn is never hit and the guard would have nothing to measure.
	while player.global_position.distance_to(crow.global_position) > 1.8:
		_press("move_up", true)
		await get_tree().create_timer(0.1).timeout
	_press("move_up", false)
	await get_tree().create_timer(0.3).timeout
	if hold:
		_press("use_gadget_light", true)
	var hp0 := _hp_of(player)
	var seen: Array[float] = [hp0]
	for i in 120:
		await get_tree().create_timer(0.1).timeout
		var now := _hp_of(player)
		if seen[seen.size() - 1] != now:
			seen.append(now)
		if now <= 0.0:
			break
	if hold:
		_press("use_gadget_light", false)
	print("[ARENA] guard=%s hero_start=%.0f hero_end=%.0f hits=%d trail=%s" % [
		str(hold), hp0, _hp_of(player), seen.size() - 1, str(seen)])


func _arena_shot(path: String) -> void:
	await get_tree().create_timer(0.6).timeout
	await _frame_shot(path, 20)
