extends Control
## Touch overlay for the Cat Souls template (Raad build).
## Left-bottom quadrant = virtual stick -> move_* actions.
## Right side drag = camera look. Round buttons = attack / guard / dodge / jump /
## interact / lock-on / item. Uses raw touch events; mouse-from-touch emulation
## is switched off in project.godot so a look-drag never fires an attack.

const STICK_RADIUS := 74.0
const KNOB_RADIUS := 32.0
const BTN_RADIUS := 56.0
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

func _apply_camera_framing(_vp: Vector2) -> void:
	## Framing is owned by FollowCam (see follow_cam_3d.gd _apply_framing). This used to set its
	## own fov and spring length here, which fought the camera's own values and cropped the hero.
	return

func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size

func _btn_scale() -> float:
	var vp := _vp()
	return clamp(min(vp.x, vp.y) / 420.0, 0.85, 1.6)

func _buttons() -> Dictionary:
	## One column on the far right. Two columns put a stack of buttons over the hero's body at
	## phone width; a single column keeps every button clear of him.
	var vp := _vp()
	var w := vp.x
	var h := vp.y
	var s := _btn_scale()
	var d := {}
	var cx = w - 48.0 * s
	var step = BTN_RADIUS * s * 2.0 + 12.0 * s
	var r0 = h - 70.0 * s
	var order := ["attack", "guard", "dodge", "jump", "interact", "lockon", "item"]
	for i in order.size():
		d[order[i]] = Vector2(cx, r0 - i * step)
	return d

func _draw() -> void:
	var s := _btn_scale()
	## The overlay sits on pale stone, so both discs carry a dark outline of their own. A light
	## ring alone measured 1.42:1 against the ground and the knob disappeared.
	draw_circle(stick_center, STICK_RADIUS, Color(0, 0, 0, 0.35))
	draw_arc(stick_center, STICK_RADIUS, 0.0, TAU, 48, Color(0, 0, 0, 0.5), 2.0)
	draw_arc(stick_center, STICK_RADIUS - 2.5, 0.0, TAU, 48, Color(1, 1, 1, 0.45), 2.0)
	var knob := stick_center + stick_vec * STICK_RADIUS
	draw_circle(knob, KNOB_RADIUS, Color(1, 1, 1, 0.45))
	draw_arc(knob, KNOB_RADIUS, 0.0, TAU, 48, Color(0, 0, 0, 0.5), 2.0)
	var font := get_theme_default_font()
	var labels := {"attack": "ATK", "guard": "GRD", "dodge": "DGE", "jump": "JMP", "interact": "USE", "lockon": "LCK", "item": "ITM"}
	var btns := _buttons()
	for bname in btns:
		var bp : Vector2 = btns[bname]
		var r : float = BTN_RADIUS * s
		var col := Color(0, 0, 0, 0.18)
		if held.get(bname, false):
			col = Color(0.9, 0.25, 0.2, 0.45)
		draw_circle(bp, r, col)
		draw_arc(bp, r, 0.0, TAU, 40, Color(1, 1, 1, 0.45), 2.0)
		if font:
			draw_string(font, bp + Vector2(-15, 6), labels.get(bname, bname), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1, 0.9))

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
			for bname in btns:
				if pos.distance_to(btns[bname]) <= BTN_RADIUS * _btn_scale() * 1.2:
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
