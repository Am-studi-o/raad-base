extends Node
## Test driver: injects real InputEventScreenTouch/Drag through the viewport,
## exactly what a finger produces, then reports game state + saves screenshots.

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
	await _shot("0_start")

	# ---- 1. virtual stick: push forward ----
	var c := Vector2(110, vp_size.y - 130)
	_touch(0, c, true)
	await get_tree().create_timer(0.08).timeout
	for i in 6:
		_drag(0, c + Vector2(0, -74), Vector2(0, -74.0/6.0))
		await get_tree().create_timer(0.05).timeout
	var before = p.global_position
	await get_tree().create_timer(1.6).timeout
	var after = p.global_position
	print("STICK moved distance=", before.distance_to(after), " input_dir=", p.input_dir, " state=", p.current_state)
	await _shot("1_stick_forward")
	_touch(0, c + Vector2(0,-74), false)
	await get_tree().create_timer(0.4).timeout

	# ---- 2. look drag (camera yaw) ----
	var cam = scene.find_child("FollowCam", true, false)
	var yaw0 = cam.rotation.y if cam else 0.0
	_touch(2, Vector2(vp_size.x * 0.55, vp_size.y * 0.35), true)
	await get_tree().create_timer(0.05).timeout
	for i in 10:
		_drag(2, Vector2(vp_size.x * 0.55 + i * 12, vp_size.y * 0.35), Vector2(12, 0))
		await get_tree().create_timer(0.03).timeout
	_touch(2, Vector2(vp_size.x * 0.55 + 120, vp_size.y * 0.35), false)
	await get_tree().create_timer(0.2).timeout
	print("LOOK yaw delta=", (cam.rotation.y - yaw0) if cam else "nocam")
	await _shot("2_look_drag")

	# ---- 3. attack button ----
	var s = clamp(min(vp_size.x, vp_size.y) / 420.0, 0.85, 1.6)
	var atk := Vector2(vp_size.x - 82 * s, vp_size.y - 96 * s)
	var busy0 = p.busy
	_touch(3, atk, true)
	await get_tree().create_timer(0.12).timeout
	_touch(3, atk, false)
	await get_tree().create_timer(0.25).timeout
	print("ATTACK busy_before=", busy0, " busy_after=", p.busy)
	await _shot("3_attack")

	# ---- 4. guard (hold) ----
	var grd := Vector2(vp_size.x - 178 * s, vp_size.y - 132 * s)
	_touch(4, grd, true)
	await get_tree().create_timer(0.25).timeout
	print("GUARD guarding=", p.guarding, " parry_active=", p.parry_active)
	await _shot("4_guard")
	_touch(4, grd, false)
	await get_tree().create_timer(0.4).timeout
	print("GUARD released guarding=", p.guarding)

	# ---- 5. dodge ----
	var dg := Vector2(vp_size.x - 82 * s, vp_size.y - 204 * s)
	var pos_before = p.global_position
	_touch(5, dg, true)
	await get_tree().create_timer(0.1).timeout
	_touch(5, dg, false)
	await get_tree().create_timer(0.3).timeout
	print("DODGE dodging=", p.dodging, " moved=", pos_before.distance_to(p.global_position))
	await _shot("5_dodge")

	# ---- 6. two fingers at once: stick + attack ----
	_touch(6, c, true)
	await get_tree().create_timer(0.05).timeout
	_drag(6, c + Vector2(60, -40), Vector2(60, -40))
	await get_tree().create_timer(0.1).timeout
	_touch(7, atk, true)
	await get_tree().create_timer(0.15).timeout
	_touch(7, atk, false)
	await get_tree().create_timer(0.2).timeout
	print("MULTI input_dir=", p.input_dir, " busy=", p.busy)
	await _shot("6_multitouch")
	_touch(6, c + Vector2(60,-40), false)
	await get_tree().create_timer(0.3).timeout
	print("DONE")
	await get_tree().create_timer(0.3).timeout
	get_tree().quit()
