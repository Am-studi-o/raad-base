extends Node
## Test driver: injects real InputEventScreenTouch/Drag through the viewport,
## exactly what a finger produces, then reports game state + saves screenshots.
## Also reproduces the playtest guard sequence: idle press, 2.5 s hold, 5 s hold.

var p
var vp_size : Vector2

func _shot(name:String):
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "/tmp/tt_%s.png" % name
	img.save_png(path)
	print("SHOT ", path, " size=", img.get_size())

func _touch(index:int, pos:Vector2, pressed:bool):
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _drag(index:int, pos:Vector2, rel:Vector2):
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	ev.relative = rel
	Input.parse_input_event(ev)

func _btn(name:String) -> Vector2:
	var tc = get_node_or_null("/root/TouchControls")
	if tc and tc.has_method("button_positions"):
		return tc.button_positions().get(name, Vector2.ZERO)
	return Vector2.ZERO

func _ready():
	vp_size = get_viewport().get_visible_rect().size
	print("VIEWPORT ", vp_size)
	await get_tree().create_timer(6.0).timeout
	var scene = get_tree().current_scene
	p = scene.find_child("PlayerCharacterBodySoulsBase", true, false)
	if p == null:
		print("NO PLAYER")
		get_tree().quit()
		return
	var enemy = scene.find_child("EnemyBase2", true, false)
	if enemy:
		enemy.global_position = p.global_position + p.global_transform.basis.z * -4.0
		enemy.rotation.y = p.rotation.y + PI
	print("START pos=", p.global_position.snapped(Vector3.ONE*0.01), " state=", p.current_state)

	var tc = get_node_or_null("/root/TouchControls")
	if tc:
		var rep : Dictionary = tc.layout_report()
		print("LAYOUT screen=", rep["screen"], " short=", rep["short_side"])
		print("LAYOUT area_fraction=%.4f min_gap=%.1f crosses_centre_third=%s" % [rep["area_fraction"], rep["min_gap"], str(rep["crosses_centre_third"])])
		print("LAYOUT right_cluster_left_edge=%.1f centre_third_left=%.1f" % [rep["right_cluster_left_edge"], rep["centre_third_left"]])
		for key in ["attack", "guard", "dodge", "jump", "interact", "lockon", "item"]:
			if rep.has(key):
				var b : Dictionary = rep[key]
				print("LAYOUT %-8s centre=%s radius=%.1f diameter_pct=%.1f" % [key, str(b["centre"]), b["radius"], b["diameter_pct"]])
		var st : Dictionary = rep["stick"]
		print("LAYOUT stick    centre=%s radius=%.1f diameter_pct=%.1f" % [str(st["centre"]), st["radius"], st["diameter_pct"]])

	var grd := _btn("guard")
	print("GUARD_BTN at ", grd)

	# ---- playtest repro 1: press while idle ----
	_touch(10, grd, true)
	await get_tree().create_timer(0.1).timeout
	print("HOLD0 guarding=", p.guarding, " parry=", p.parry_active, " busy=", p.busy)
	_touch(10, grd, false)
	await get_tree().create_timer(0.2).timeout
	print("RELEASED guarding=", p.guarding)

	# ---- playtest repro 2: 2.5 s hold ----
	_touch(11, grd, true)
	await get_tree().create_timer(0.5).timeout
	print("HOLD2.5 @0.5 guarding=", p.guarding, " parry=", p.parry_active)
	await get_tree().create_timer(2.0).timeout
	print("HOLD2.5 @2.5 guarding=", p.guarding, " parry=", p.parry_active)
	await _shot("guard_2_5s")
	_touch(11, grd, false)
	await get_tree().create_timer(0.3).timeout
	print("RELEASED2 guarding=", p.guarding)

	# ---- playtest repro 3: 5 s hold ----
	_touch(12, grd, true)
	await get_tree().create_timer(0.4).timeout
	print("HOLD5 @0.4 guarding=", p.guarding, " parry=", p.parry_active)
	await get_tree().create_timer(4.6).timeout
	print("HOLD5 @5.0 guarding=", p.guarding, " parry=", p.parry_active)
	await _shot("guard_5s")
	_touch(12, grd, false)
	await get_tree().create_timer(0.3).timeout
	print("RELEASED5 guarding=", p.guarding)

	# ---- stick walk for camera framing (enemy parked far away so nothing hits us) ----
	if enemy and is_instance_valid(enemy):
		enemy.global_position = Vector3(-60.0, 0.2, 29.9)
	p.global_position = Vector3(-1.24, 0.2, 14.0)
	p.rotation.y = PI
	await get_tree().create_timer(0.6).timeout
	var c := Vector2(110, vp_size.y - 130)
	_touch(0, c, true)
	await get_tree().create_timer(0.08).timeout
	for i in 6:
		_drag(0, c + Vector2(0, -74), Vector2(0, -74.0/6.0))
		await get_tree().create_timer(0.05).timeout
	await get_tree().create_timer(1.5).timeout
	await _shot("walk")

	# ---- camera sweep: full rotation against a wall/crate, must never clip ----
	var cam_node = scene.find_child("FollowCam", true, false)
	var cam3d = cam_node.get_node("Camera3D")
	var space = p.get_world_3d().direct_space_state
	var blocked := 0
	var off_screen := 0
	var steps := 24
	var worst_off := 0.0
	for i in steps:
		if cam_node:
			cam_node.rotation.y = TAU * float(i) / float(steps)
		await get_tree().physics_frame
		await get_tree().physics_frame
		var chest = p.global_position + Vector3(0, 1.1, 0)
		var params = PhysicsRayQueryParameters3D.create(cam3d.global_position, chest)
		params.collision_mask = 0xFFFFFFFF
		params.exclude = [p.get_rid()]
		var hit = space.intersect_ray(params)
		if hit:
			blocked += 1
		var sp = cam3d.unproject_position(chest)
		var inside = sp.x >= 0.0 and sp.x <= vp_size.x and sp.y >= 0.0 and sp.y <= vp_size.y
		if not inside:
			off_screen += 1
		var off = abs(sp.x / vp_size.x - 0.475)
		worst_off = max(worst_off, off)
	print("SWEEP blocked_frames=", blocked, "/", steps, " hero_off_screen=", off_screen, "/", steps, " worst_centre_offset=%.3f" % worst_off)
	await _shot("sweep_end")
	var cam = scene.find_child("FollowCam", true, false)
	if cam:
		var hero_screen = cam.get_node("Camera3D").unproject_position(p.global_position)
		print("HERO_SCREEN ", hero_screen, " of ", vp_size)
	_touch(0, c + Vector2(0,-74), false)
	await get_tree().create_timer(0.4).timeout
	await _shot("idle")
	print("DONE")
	await get_tree().create_timer(0.3).timeout
	get_tree().quit()
