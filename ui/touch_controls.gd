extends Control
## Touch overlay for the Cat Souls template (Raad build).
## Left-bottom quadrant = virtual stick -> move_* actions.
## Right side drag = camera look. Round buttons = attack / guard / dodge / jump /
## interact / lock-on / item. Uses raw touch events; mouse-from-touch emulation
## is switched off in project.godot so a look-drag never fires an attack.

const STICK_RADIUS := 60.0
const KNOB_RADIUS := 26.0
const BTN_RADIUS := 36.0
const LOOK_SENS := 0.0045

## Dark-fantasy palette: iron, leather, cloth. No neon, no plastic blue.
const STICK_RING := Color("#E8DCC0")
const STICK_FILL := Color(0.039, 0.031, 0.024, 0.4)
const KNOB_TOP := Color("#8A8378")
const KNOB_BOTTOM := Color("#4A453E")
const KNOB_EDGE := Color("#C9BFA8")
const BTN_FILL := Color(0.078, 0.063, 0.059, 0.78)
const BTN_EDGE := Color("#6B5B43")
const ICON := Color("#D9C9A8")
const PRESSED_FILL := Color("#3A2E22")
const PRESSED_EDGE := Color("#E8C87A")
const PRESSED_ICON := Color("#FFF3D6")
const LABEL := Color("#A89678")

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
	stick_center = Vector2(88.0 * _btn_scale(), vp.y - 120.0 * _btn_scale())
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
	var by_width: float = clamp(min(vp.x, vp.y) / 390.0, 0.85, 1.6)
	## Seven buttons in one column need (6 * step + 2 * radius) = 564 units of height at scale 1,
	## so the column shrinks rather than running off the top of a short viewport.
	var by_height: float = max((vp.y - 64.0) / 564.0, 0.6)
	return min(by_width, by_height)

func _buttons() -> Dictionary:
	## One column on the far right. Two columns put a stack of buttons over the hero's body at
	## phone width; a single column keeps every button clear of him.
	var vp := _vp()
	var w := vp.x
	var h := vp.y
	var s := _btn_scale()
	var d := {}
	var cx = w - 46.0 * s
	var step = (BTN_RADIUS * 2.0 + 10.0) * s
	var r0 = h - 56.0 * s
	var order := ["attack", "guard", "dodge", "jump", "interact", "lockon", "item"]
	for i in order.size():
		d[order[i]] = Vector2(cx, r0 - i * step)
	return d

func _draw() -> void:
	var s := _btn_scale()
	_draw_stick(s)
	var font := get_theme_default_font()
	var labels := {"attack": "ATK", "guard": "GRD", "dodge": "DGE", "jump": "JMP", "interact": "USE", "lockon": "LCK", "item": "ITM"}
	var btns := _buttons()
	for bname in btns:
		_draw_button(bname, btns[bname], BTN_RADIUS * s, s, font, labels.get(bname, bname))

func _draw_stick(s: float) -> void:
	var r := STICK_RADIUS * s
	# A dark halo first: the ring alone disappeared against dark grass and read as a hole.
	draw_circle(stick_center, 65.0 * s, Color(0, 0, 0, 0.3))
	draw_circle(stick_center, r, STICK_FILL)
	draw_arc(stick_center, r, 0.0, TAU, 64, Color(STICK_RING, 0.7), 2.5)
	var knob := stick_center + stick_vec * r
	_circle_gradient(knob, KNOB_RADIUS * s, KNOB_TOP, KNOB_BOTTOM)
	draw_arc(knob, KNOB_RADIUS * s, 0.0, TAU, 48, KNOB_EDGE, 2.0)

func _circle_gradient(center: Vector2, radius: float, top: Color, bottom: Color) -> void:
	## Vertical gradient clipped to a circle, drawn as horizontal strips.
	var steps := 16
	var h := radius * 2.0 / float(steps)
	for i in steps:
		var t := (float(i) + 0.5) / float(steps)
		var y := -radius + h * float(i)
		var half := sqrt(maxf(radius * radius - y * y, 0.0))
		draw_rect(Rect2(center.x - half, center.y + y, half * 2.0, h + 0.5), top.lerp(bottom, t))

func _draw_button(bname: String, at: Vector2, radius: float, s: float, font: Font, label: String) -> void:
	var down : bool = held.get(bname, false)
	var center := at + (Vector2(0, 2.0 * s) if down else Vector2.ZERO)
	var fill := PRESSED_FILL if down else BTN_FILL
	var edge := PRESSED_EDGE if down else BTN_EDGE
	var ink := PRESSED_ICON if down else ICON
	draw_circle(center, radius, fill)
	draw_arc(center, radius, 0.0, TAU, 48, edge, 2.0)
	_icon(bname, center + Vector2(0, -3.0 * s), 28.0 * s, ink)
	if font:
		var w := radius * 2.6
		draw_string(font, center + Vector2(-w * 0.5, radius * 0.64), label, HORIZONTAL_ALIGNMENT_CENTER, w, int(maxf(12.0 * s, 10.0)), LABEL)

func _icon(kind: String, c: Vector2, h: float, col: Color) -> void:
	## Simple line icons, drawn in a 28-unit box scaled by h/28.
	var u := h / 28.0
	var w := 2.0 * maxf(u, 0.8)
	match kind:
		"attack": # upright sword: tapered blade, crossguard, short grip
			draw_line(c + Vector2(0, -9) * u, c + Vector2(0, 6) * u, col, w)
			draw_line(c + Vector2(-2.5, -9) * u, c + Vector2(0, -14) * u, col, w)
			draw_line(c + Vector2(2.5, -9) * u, c + Vector2(0, -14) * u, col, w)
			draw_line(c + Vector2(-8, 6) * u, c + Vector2(8, 6) * u, col, w)
			draw_line(c + Vector2(0, 6) * u, c + Vector2(0, 12) * u, col, w)
		"guard": # kite shield
			var pts := PackedVector2Array([
				c + Vector2(0, -12) * u, c + Vector2(9, -6) * u, c + Vector2(7, 6) * u,
				c + Vector2(0, 12) * u, c + Vector2(-7, 6) * u, c + Vector2(-9, -6) * u,
				c + Vector2(0, -12) * u])
			draw_polyline(pts, col, w)
		"dodge": # arrow down
			draw_line(c + Vector2(0, -10) * u, c + Vector2(0, 10) * u, col, w)
			draw_line(c + Vector2(0, 10) * u, c + Vector2(-7, 3) * u, col, w)
			draw_line(c + Vector2(0, 10) * u, c + Vector2(7, 3) * u, col, w)
		"jump": # arrow up
			draw_line(c + Vector2(0, 10) * u, c + Vector2(0, -10) * u, col, w)
			draw_line(c + Vector2(0, -10) * u, c + Vector2(-7, -3) * u, col, w)
			draw_line(c + Vector2(0, -10) * u, c + Vector2(7, -3) * u, col, w)
		"interact": # open hand
			draw_line(c + Vector2(0, 12) * u, c + Vector2(0, 3) * u, col, w)
			draw_line(c + Vector2(-5, 4) * u, c + Vector2(-5, -8) * u, col, w)
			draw_line(c + Vector2(0, 3) * u, c + Vector2(0, -10) * u, col, w)
			draw_line(c + Vector2(5, 4) * u, c + Vector2(5, -8) * u, col, w)
			draw_line(c + Vector2(-5, 5) * u, c + Vector2(-9, 1) * u, col, w)
		"lockon": # crosshair
			draw_arc(c, 8.0 * u, 0.0, TAU, 28, col, w)
			draw_line(c + Vector2(-11, 0) * u, c + Vector2(-3, 0) * u, col, w)
			draw_line(c + Vector2(3, 0) * u, c + Vector2(11, 0) * u, col, w)
			draw_line(c + Vector2(0, -11) * u, c + Vector2(0, -3) * u, col, w)
			draw_line(c + Vector2(0, 3) * u, c + Vector2(0, 11) * u, col, w)
		"item": # satchel
			draw_rect(Rect2(c + Vector2(-9, 1) * u, Vector2(18, 10) * u), col, false, w)
			draw_arc(c + Vector2(0, 1) * u, 6.0 * u, PI, TAU, 20, col, w)
		_:
			draw_circle(c, 6.0 * u, col)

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
