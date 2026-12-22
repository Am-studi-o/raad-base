extends Control
## Touch overlay for the Cat Souls template (Raad build).
## Left-bottom quadrant = virtual stick -> move_* actions.
## Right side drag = camera look. Round buttons = attack / guard / dodge / jump /
## interact / lock-on / item. Uses raw touch events; mouse-from-touch emulation
## is switched off in project.godot so a look-drag never fires an attack.

const STICK_RADIUS := 74.0
const KNOB_RADIUS := 32.0
const BTN_RADIUS := 34.0
const LOOK_SENS := 0.0045

var move_touch := -1
var look_touch := -1
var stick_center := Vector2.ZERO
var stick_vec := Vector2.ZERO
var look_last := Vector2.ZERO
var button_touches := {}
var held := {}
var follow_cam : Node3D = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().size_changed.connect(_relayout)
	_relayout()

var web_timer := 0.0

func _process(delta: float) -> void:
	if not OS.has_feature("web"):
		return
	web_timer += delta
	if web_timer < 0.2:
		return
	web_timer = 0.0
	var p = null
	var root := get_tree().current_scene
	if root:
		p = root.find_child("PlayerCharacterBodySoulsBase", true, false)
	if p == null:
		return
	JavaScriptBridge.eval("window.__raad={x:%f,y:%f,z:%f,guarding:%s,dodging:%s,busy:%s,state:%d}" % [p.global_position.x, p.global_position.y, p.global_position.z, str(p.guarding), str(p.dodging), str(p.busy), p.current_state], true)

func _relayout() -> void:
	var vp := _vp()
	stick_center = Vector2(110.0, vp.y - 130.0)
	_apply_camera_framing(vp)
	queue_redraw()

func _apply_camera_framing(vp: Vector2) -> void:
	## Portrait phones crop the hero with the stock framing; widen the FOV, pull the
	## spring arm in and cut the over-the-shoulder offset so he sits near centre.
	var cam = _find_cam()
	if cam == null:
		return
	var camera : Camera3D = cam.get_node_or_null("Camera3D")
	if camera == null:
		return
	if vp.y > vp.x:
		camera.fov = 80.0
		cam.spring_length = 3.2
		cam.aim_spring_length = 1.8
		camera.h_offset = 0.15
	else:
		camera.fov = 75.0
		cam.spring_length = 2.6
		cam.aim_spring_length = 1.2
		camera.h_offset = 0.6

func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size

func _btn_scale() -> float:
	var vp := _vp()
	return clamp(min(vp.x, vp.y) / 420.0, 0.85, 1.6)

func _buttons() -> Dictionary:
	var vp := _vp()
	var w := vp.x
	var h := vp.y
	var s := _btn_scale()
	var d := {}
	var c1 = w - 78.0 * s
	var c2 = w - 168.0 * s
	var r1 = h - 120.0 * s
	var r2 = h - 220.0 * s
	var r3 = h - 320.0 * s
	var r4 = h - 420.0 * s
	d["attack"] = Vector2(c1, r1)
	d["guard"] = Vector2(c2, r1)
	d["dodge"] = Vector2(c1, r2)
	d["jump"] = Vector2(c2, r2)
	d["interact"] = Vector2(c1, r3)
	d["lockon"] = Vector2(c2, r3)
	d["item"] = Vector2(c1, r4)
	return d

func _draw() -> void:
	var s := _btn_scale()
	draw_circle(stick_center, STICK_RADIUS, Color(0, 0, 0, 0.28))
	draw_arc(stick_center, STICK_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 2.0)
	draw_circle(stick_center + stick_vec * STICK_RADIUS, KNOB_RADIUS, Color(1, 1, 1, 0.45))
	var font := get_theme_default_font()
	var labels := {"attack": "ATK", "guard": "GRD", "dodge": "DGE", "jump": "JMP", "interact": "USE", "lockon": "LCK", "item": "ITM"}
	var btns := _buttons()
	for bname in btns:
		var bp : Vector2 = btns[bname]
		var r : float = BTN_RADIUS * s
		var col := Color(0, 0, 0, 0.18)
		if held.get(bname, false):
			col = Color(0.9, 0.25, 0.2, 0.55)
		draw_circle(bp, r, col)
		draw_arc(bp, r, 0.0, TAU, 40, Color(1, 1, 1, 0.28), 2.0)
		if font:
			draw_string(font, bp + Vector2(-13, 5), labels.get(bname, bname), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.75))

## Public so test harnesses and automation press the real button centres.
func button_positions() -> Dictionary:
	return _buttons()

func _find_cam():
	if follow_cam and is_instance_valid(follow_cam):
		return follow_cam
	var root := get_tree().current_scene
	if root:
		follow_cam = root.find_child("FollowCam", true, false)
	return follow_cam

func _action_for_button(bname: String) -> String:
	match bname:
		"attack":
			return "use_weapon_light"
		"guard":
			return "use_gadget_light"
		"dodge":
			return "dodge_dash"
		"jump":
			return "jump"
		"interact":
			return "interact"
		"lockon":
			return "strafe_target"
		"item":
			return "use_item"
	return bname

func _send_action(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _press(bname: String) -> void:
	if held.get(bname, false):
		return
	held[bname] = true
	_send_action(_action_for_button(bname), true)
	queue_redraw()

func _release(bname: String) -> void:
	if not held.get(bname, false):
		return
	held[bname] = false
	_send_action(_action_for_button(bname), false)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var pos : Vector2 = event.position
		if event.pressed:
			var btns := _buttons()
			var hit := ""
			var best := BTN_RADIUS * _btn_scale() * 1.15
			for bname in btns:
				var d : float = pos.distance_to(btns[bname])
				if d <= best:
					best = d
					hit = bname
			if hit != "":
				button_touches[event.index] = hit
				_press(hit)
			elif pos.x < _vp().x * 0.45 and pos.y > _vp().y * 0.42:
				move_touch = event.index
				_update_stick(pos)
			else:
				look_touch = event.index
				look_last = pos
		else:
			if button_touches.has(event.index):
				_release(button_touches[event.index])
				button_touches.erase(event.index)
			if event.index == move_touch:
				move_touch = -1
				stick_vec = Vector2.ZERO
				_set_stick_actions(Vector2.ZERO)
				queue_redraw()
			if event.index == look_touch:
				look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == move_touch:
			_update_stick(event.position)
		elif event.index == look_touch:
			var d : Vector2 = event.position - look_last
			look_last = event.position
			var cam = _find_cam()
			if cam:
				cam.rotation.y -= d.x * LOOK_SENS
				cam.rotation.x = clamp(cam.rotation.x - d.y * LOOK_SENS, -0.8, 0.8)

func _update_stick(pos: Vector2) -> void:
	var v := (pos - stick_center) / STICK_RADIUS
	if v.length() > 1.0:
		v = v.normalized()
	stick_vec = v
	_set_stick_actions(v)
	queue_redraw()

func _set_stick_actions(v: Vector2) -> void:
	_set_axis("move_right", max(v.x, 0.0))
	_set_axis("move_left", max(-v.x, 0.0))
	_set_axis("move_down", max(v.y, 0.0))
	_set_axis("move_up", max(-v.y, 0.0))

func _set_axis(action: String, strength: float) -> void:
	if strength > 0.05:
		Input.action_press(action, clamp(strength, 0.0, 1.0))
	else:
		Input.action_release(action)
