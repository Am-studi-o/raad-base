extends Control
## Touch overlay for the Cat Souls template (Raad build).
## Left-bottom quadrant = virtual stick -> move_* actions.
## Right side drag = camera look.
## Right-hand arc = the five actions a thumb needs every second (attack, dodge, guard, jump,
## potion); the two deliberate ones (interact, lock-on) sit above them at a third of the area.
## Uses raw touch events; mouse-from-touch emulation is switched off in project.godot so a
## look-drag never fires an attack.

const LOOK_SENS := 0.0045

## Every measurement below is authored in design units on the 390x844 phone the HUD is graded
## on, then multiplied by _ui_scale(). What the design says is what ships.
const DESIGN_W := 390.0
## Distance from the bottom edge to the top of the highest button, in design units.
const CLUSTER_HEIGHT := 446.0

const STICK_INSET := 88.0
const STICK_LIFT := 140.0
const STICK_RADIUS := 52.0
const KNOB_RADIUS := 21.0

## Radius per button. Five keep a real disc; interact and lock-on are compact on purpose.
const BTN_R := {
	"attack": 36.5, "jump": 26.5, "guard": 26.5, "lockon": 24.5, "dodge": 24.5,
	"interact": 22.0, "item": 19.5,
}
## Offset of each button centre from the bottom-right corner of the viewport. Two aligned
## columns (attack/jump/potion in the right one, dodge/guard in the left) plus the two compact
## buttons hugging the edge above them: an arc, not a stack down the whole side of the screen.
const BTN_AT := {
	"attack": Vector2(-52.0, -132.0),
	"dodge": Vector2(-128.0, -88.0),
	"guard": Vector2(-128.0, -176.0),
	"jump": Vector2(-52.0, -222.0),
	"item": Vector2(-52.0, -292.0),
	"lockon": Vector2(-52.0, -364.0),
	"interact": Vector2(-52.0, -424.0),
}
const BTN_LABEL := {
	"attack": "ATK", "guard": "GRD", "dodge": "DGE", "jump": "JMP",
	"interact": "USE", "lockon": "LCK", "item": "ITM",
}

## Dark-fantasy palette: warm black glass inside a thin gold rim. No grey plastic.
const GOLD := Color("#C09A55")
const GOLD_BRIGHT := Color("#F0D79A")
const ICON := Color("#F2E2BC")
const LABEL := Color("#C9AC79")
const BTN_FILL := Color(0.051, 0.038, 0.030, 0.88)
const BTN_FILL_DOWN := Color(0.235, 0.176, 0.086, 0.88)
const STICK_RING := Color("#C9A96A")
## Same warm-black glass the buttons sit on. Without it the ring sat straight on the paving at
## 1.5:1 and the stick disappeared on bright stone.
const STICK_DISC := Color(0.051, 0.038, 0.030, 0.60)
const KNOB_TOP := Color("#EBDCBB")
const KNOB_BOTTOM := Color("#B9A583")
const KNOB_EDGE := Color("#F6EACA")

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
	var s := _ui_scale()
	stick_center = Vector2(STICK_INSET * s, _vp().y - STICK_LIFT * s)
	_apply_camera_framing(_vp())
	queue_redraw()

func _apply_camera_framing(_vp: Vector2) -> void:
	## Framing is owned by FollowCam (see follow_cam_3d.gd _apply_framing). This used to set its
	## own fov and spring length here, which fought the camera's own values and cropped the hero.
	return

func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size

func _ui_scale() -> float:
	## Width-driven, so a tall phone gets more clear screen instead of fatter buttons, but capped
	## by height: the whole cluster is 435 design units tall and has to clear the notch (44) and
	## the home indicator (34). At 390x844 neither bound binds; on a short landscape window the
	## height bound takes over and the cluster shrinks instead of running off the top.
	var vp := _vp()
	var by_width: float = clamp(vp.x / DESIGN_W, 0.80, 1.60)
	var by_height := maxf((vp.y - 78.0) / CLUSTER_HEIGHT, 0.60)
	return min(by_width, by_height)

func _btn_pos(bname: String, s: float) -> Vector2:
	var vp := _vp()
	var o: Vector2 = BTN_AT[bname]
	return Vector2(vp.x + o.x * s, vp.y + o.y * s)

func _hit_radius(bname: String, s: float) -> float:
	## A finger is wider than a 19 px disc: compact buttons get the same forgiving reach as the
	## big ones, capped so two neighbours can never both claim the same tap.
	return maxf(float(BTN_R[bname]) * 1.2, 25.0) * s

func _draw() -> void:
	var s := _ui_scale()
	_draw_stick(s)
	var font := get_theme_default_font()
	for bname in BTN_AT:
		_draw_button(bname, _btn_pos(bname, s), float(BTN_R[bname]) * s, s, font, BTN_LABEL.get(bname, bname))

func _draw_stick(s: float) -> void:
	var r := STICK_RADIUS * s
	# A dark halo first: the ring alone disappeared against dark grass and read as a hole.
	draw_circle(stick_center + Vector2(0, 2.0 * s), (r + 1.0 * s), Color(0, 0, 0, 0.30))
	draw_circle(stick_center, r, STICK_DISC)
	draw_arc(stick_center, r - 2.0 * s, 0.0, TAU, 64, Color(0, 0, 0, 0.40), 1.4 * s)
	draw_arc(stick_center, r, 0.0, TAU, 64, Color(STICK_RING, 0.85), 2.0 * s)
	var knob := stick_center + stick_vec * r
	_circle_gradient(knob, KNOB_RADIUS * s, KNOB_TOP, KNOB_BOTTOM)
	draw_arc(knob, KNOB_RADIUS * s, 0.0, TAU, 48, Color(KNOB_EDGE, 0.90), 1.6 * s)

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
	var center := at + (Vector2(0, 1.5 * s) if down else Vector2.ZERO)
	# Soft shadow so the rim still reads over bright paving, then warm-black glass, then gold.
	draw_circle(center + Vector2(0, 2.0 * s), radius + 1.0 * s, Color(0, 0, 0, 0.30))
	draw_circle(center, radius, BTN_FILL_DOWN if down else BTN_FILL)
	draw_arc(center, radius - 2.0 * s, 0.0, TAU, 56, Color(0, 0, 0, 0.40), 1.4 * s)
	if down:
		draw_arc(center, radius + 1.5 * s, 0.0, TAU, 56, Color(GOLD_BRIGHT, 0.32), 3.0 * s)
	draw_arc(center, radius, 0.0, TAU, 56, GOLD_BRIGHT if down else GOLD, (2.2 if radius > 21.0 * s else 1.7) * s)
	var ink := Color("#FFF3D6") if down else ICON
	## Icon sits above the label with clear air between them: at 1.05r centred at -0.25r the
	## lowest point of the shield was landing on the G.
	var icon_h := radius * 1.05
	_icon(bname, center + Vector2(0, -radius * 0.28), icon_h, ink)
	if font:
		var w := radius * 2.4
		var fs := int(maxf(radius * 0.42, 9.0))
		draw_string(font, center + Vector2(-w * 0.5, radius * 0.70), label, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color(GOLD_BRIGHT, 0.95) if down else LABEL)

func _icon(kind: String, c: Vector2, h: float, col: Color) -> void:
	## Simple line icons, drawn in a 28-unit box scaled by h/28.
	var u := h / 28.0
	var w := 2.0 * maxf(u, 0.9)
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
		"interact": # an open hand reaching for an item: the item above, four fingers, a thumb
			draw_circle(c + Vector2(0, -10) * u, 2.6 * u, col)
			for i in 4:
				var fx := (-5.0 + 3.4 * float(i)) * u
				var top := (-5.0 if i % 2 == 0 else -3.6) * u
				draw_line(c + Vector2(fx, 5) * u, c + Vector2(fx, 0) * u + Vector2(0, top), col, w)
			# thumb, angled off the palm: the asymmetry is what makes it read as a hand
			draw_line(c + Vector2(-6, 5) * u, c + Vector2(-11, -1) * u, col, w)
			draw_line(c + Vector2(-6, 5) * u, c + Vector2(6, 5) * u, col, w)
			# wrist, narrowing away from the fingers
			draw_line(c + Vector2(-6, 5) * u, c + Vector2(-4, 11) * u, col, w)
			draw_line(c + Vector2(6, 5) * u, c + Vector2(4, 11) * u, col, w)
			draw_line(c + Vector2(-4, 11) * u, c + Vector2(4, 11) * u, col, w)
		"lockon": # crosshair
			draw_arc(c, 8.0 * u, 0.0, TAU, 28, col, w)
			draw_line(c + Vector2(-11, 0) * u, c + Vector2(-3, 0) * u, col, w)
			draw_line(c + Vector2(3, 0) * u, c + Vector2(11, 0) * u, col, w)
			draw_line(c + Vector2(0, -11) * u, c + Vector2(0, -3) * u, col, w)
			draw_line(c + Vector2(0, 3) * u, c + Vector2(0, 11) * u, col, w)
		"item": # potion flask: neck, shoulder, belly
			draw_line(c + Vector2(-3, -11) * u, c + Vector2(-3, -6) * u, col, w)
			draw_line(c + Vector2(3, -11) * u, c + Vector2(3, -6) * u, col, w)
			draw_line(c + Vector2(-3, -11) * u, c + Vector2(3, -11) * u, col, w)
			var flask := PackedVector2Array([
				c + Vector2(-3, -6) * u, c + Vector2(-8, 2) * u, c + Vector2(-8, 7) * u,
				c + Vector2(-5, 11) * u, c + Vector2(5, 11) * u, c + Vector2(8, 7) * u,
				c + Vector2(8, 2) * u, c + Vector2(3, -6) * u, c + Vector2(-3, -6) * u])
			draw_polyline(flask, col, w)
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
			var s := _ui_scale()
			var hit := ""
			var best := INF
			for bname in BTN_AT:
				var d := pos.distance_to(_btn_pos(bname, s))
				if d <= _hit_radius(bname, s) and d < best:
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
	var v := (pos - stick_center) / (STICK_RADIUS * _ui_scale())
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
