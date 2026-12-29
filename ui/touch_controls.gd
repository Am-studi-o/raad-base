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
## The user's own layout, in design units on the 390x844 phone it was specified on.
const DESIGN := Vector2(390.0, 844.0)

const STICK_CENTRE := Vector2(88.0, 704.0)
const STICK_RADIUS := 52.0
const KNOB_RADIUS := 21.0

## The four the user placed himself: the sword under the right thumb, the potion above it, parry
## and dodge to its left. Radii are his numbers, not a scale of them.
const BTN_AT := {
	"attack": Vector2(320.0, 726.0),
	"item": Vector2(320.0, 634.0),
	"guard": Vector2(250.0, 662.0),
	"dodge": Vector2(240.0, 760.0),
	## The three the game still needs and the design does not name: a small arc above the sword,
	## same style, 24 px like the rest of the small ones.
	"jump": Vector2(320.0, 562.0),
	"lockon": Vector2(262.0, 578.0),
	"interact": Vector2(210.0, 618.0),
}
const BTN_R := {
	"attack": 42.0, "item": 24.0, "guard": 24.0, "dodge": 24.0,
	"jump": 24.0, "lockon": 24.0, "interact": 24.0,
}

## Dark-fantasy palette: warm black glass inside a thin gold rim. No grey plastic.
const GOLD := Color("#D6B25C")
const GOLD_BRIGHT := Color("#F0D79A")
const ICON := Color("#F2E2BC")
const LABEL := Color("#C9AC79")
const BTN_FILL := Color(0.051, 0.038, 0.030, 0.88)
const BTN_FILL_DOWN := Color(0.235, 0.176, 0.086, 0.88)
const STICK_RING := Color("#D6B25C")
## Same warm-black glass the buttons sit on. Without it the ring sat straight on the paving at
## 1.5:1 and the stick disappeared on bright stone.
const STICK_DISC := Color(0.051, 0.038, 0.030, 0.60)
const KNOB_TOP := Color("#EBDCBB")
const KNOB_BOTTOM := Color("#B9A583")
const KNOB_EDGE := Color("#F6EACA")

## The mouse is not a finger: it gets one index of its own so it can never collide with a touch.
const MOUSE_POINTER := -100
var move_touch := -1
var look_touch := -1
var stick_center := Vector2.ZERO
var stick_vec := Vector2.ZERO
var look_last := Vector2.ZERO
var button_touches := {}
var held := {}
var follow_cam : Node3D = null
## The top-right icon row belongs to ui/hud_raad.gd's drawing, but its taps are read here: the first
## icon (settings) opens the credits card.
signal settings_tapped
## The third icon in the top-right row is the pause glyph drawn by ui/hud_raad.gd; its tap is read
## here with the others.
signal pause_tapped
const SETTINGS_AT := Vector2(270.0, 25.0)
const PAUSE_AT := Vector2(366.0, 25.0)
## How many potions are left, straight from the player's inventory. -1 means "not told yet" and
## nothing is drawn, so the HUD never shows a count it made up.
var potion_count := -1
var potion_max := 3
## The interact button lights up when something in front of the hero can be used. Without it the chest
## in each level was invisible as an action: its button looked exactly like the six that do nothing.
var interact_ready := false
var _interact_poll := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().size_changed.connect(_relayout)
	_relayout()

var web_timer := 0.0

func _process(delta: float) -> void:
	_poll_interact(delta)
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

## Cheap poll, and a repaint only when the answer changes: the HUD is redrawn by hand, so asking for a
## frame every tick would cost more than the light is worth.
func _poll_interact(delta: float) -> void:
	_interact_poll += delta
	if _interact_poll < 0.12:
		return
	_interact_poll = 0.0
	var p := _player()
	var ready_now := p != null and p.get("interactable") != null
	if ready_now != interact_ready:
		interact_ready = ready_now
		queue_redraw()

func _player() -> Node:
	var root := get_tree().current_scene
	if root == null:
		return null
	var p: Node = root.find_child("PlayerCharacterBodySoulsBase", true, false)
	if p == null:
		p = root.find_child("Player", true, false)
	return p

func _relayout() -> void:
	var s := _ui_scale()
	stick_center = _design_offset() + STICK_CENTRE * s
	_apply_camera_framing(_vp())
	queue_redraw()

func _apply_camera_framing(_vp: Vector2) -> void:
	## Framing is owned by FollowCam (see follow_cam_3d.gd _apply_framing). This used to set its
	## own fov and spring length here, which fought the camera's own values and cropped the hero.
	return

func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size

func _design_scale() -> float:
	var vp := _vp()
	return minf(vp.x / DESIGN.x, vp.y / DESIGN.y)

func _design_offset() -> Vector2:
	var vp := _vp()
	var sc := _design_scale()
	return (vp - DESIGN * sc) * 0.5

func _ui_scale() -> float:
	## One scale for the whole overlay, taken from the design rectangle and centred, so the layout
	## the user specified lands where he put it on any window shape.
	return _design_scale()

func _btn_pos(bname: String, s: float) -> Vector2:
	return _design_offset() + (BTN_AT[bname] as Vector2) * s

func _hit_radius(bname: String, s: float) -> float:
	## A finger is wider than a 19 px disc: compact buttons get the same forgiving reach as the
	## big ones, capped so two neighbours can never both claim the same tap.
	return maxf(float(BTN_R[bname]) * 1.2, 25.0) * s

## The potion count, told by the inventory itself: one filled pip per potion left, the spent ones
## left as an empty ring. No digits, so the user's "no letters anywhere" rule still holds.
func set_potions(count: int, maximum: int) -> void:
	potion_count = count
	potion_max = maxi(maximum, 1)
	queue_redraw()

func _draw() -> void:
	var s := _ui_scale()
	_draw_stick(s)
	for bname in BTN_AT:
		_draw_button(bname, _btn_pos(bname, s), float(BTN_R[bname]) * s, s, null, "")
	_draw_potion_pips(s)

func _draw_potion_pips(s: float) -> void:
	if potion_count < 0:
		return
	var base := _btn_pos("item", s) + Vector2(0.0, 33.0 * s)
	var step := 9.0 * s
	var rad := 3.0 * s
	for i in potion_max:
		var c := base + Vector2((float(i) - float(potion_max - 1) * 0.5) * step, 0.0)
		if i < potion_count:
			draw_circle(c, rad, GOLD_BRIGHT)
		else:
			draw_arc(c, rad, 0.0, TAU, 16, Color(0.588, 0.471, 0.204, 0.55), maxf(1.0, 1.2 * s), true)

func _draw_stick(s: float) -> void:
	var r := STICK_RADIUS * s
	# A dark halo first: the ring alone disappeared against dark grass and read as a hole.
	## Same rule as the buttons: nothing inside. The stick is a ring, the paving shows through.
	draw_arc(stick_center, r + 2.0 * s, 0.0, TAU, 64, Color(0, 0, 0, 0.45), 2.0 * s, true)
	draw_arc(stick_center, r, 0.0, TAU, 64, STICK_RING, 2.0 * s, true)
	draw_arc(stick_center, r - 2.0 * s, 0.0, TAU, 64, Color(0.588, 0.471, 0.204, 0.60), maxf(1.0, s), true)
	draw_arc(stick_center, r - 3.5 * s, 0.0, TAU, 64, Color(0, 0, 0, 0.45), 1.5 * s, true)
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
	## The user's rule for the interior: nothing in it. The scene shows through the button, and the
	## button is a black halo, a 2 px gold rim and a 1 px dimmer inner line around a gold icon.
	## Black halo 2 px outside the rim and another inside it. Measured on the sword: without it the
	## gold went straight into the stone (13 luma apart) and into the torch flame (255) and the
	## button disappeared in both.
	draw_circle(center + Vector2(0, 1.5 * s), radius + 1.0 * s, Color(0, 0, 0, 0.45))
	draw_arc(center, radius + 2.0 * s, 0.0, TAU, 64, Color(0, 0, 0, 0.45), 2.0 * s, true)
	draw_arc(center, radius, 0.0, TAU, 64, GOLD_BRIGHT if down else GOLD, 2.0 * s, true)
	draw_arc(center, radius - 2.0 * s, 0.0, TAU, 64, Color(0.588, 0.471, 0.204, 0.60), maxf(1.0, 1.0 * s), true)
	draw_arc(center, radius - 3.5 * s, 0.0, TAU, 64, Color(0, 0, 0, 0.45), 1.5 * s, true)
	## Lit: a wider gold halo outside the rim and a brighter icon. Only the interact button can light up,
	## and only while something is actually in reach, so the one live button is where the eye lands.
	var lit : bool = bname == "interact" and interact_ready
	if lit:
		draw_arc(center, radius + 5.5 * s, 0.0, TAU, 64, Color(GOLD_BRIGHT, 0.55), 3.0 * s, true)
	var ink := Color("#FFF3D6") if (down or lit) else Color("#D6B25C")
	## Icon size is the user's: 48 units for the sword, 24 for everything else.
	var icon_h := (48.0 if bname == "attack" else 24.0) * s
	_icon(bname, center, icon_h, ink)

func _icon(kind: String, c: Vector2, h: float, col: Color) -> void:
	## Simple line icons, drawn in a 28-unit box scaled by h/28.
	var u := h / 28.0
	## The user's spec is a 3 px gold stroke for every icon; 1.8 measured as 1 px and read as a
	## shaky hairline next to the 48-unit sword.
	var w := 3.0 * _design_scale()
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
			if pos.distance_to(_design_offset() + SETTINGS_AT * s) <= 18.0 * s:
				settings_tapped.emit()
				return
			if pos.distance_to(_design_offset() + PAUSE_AT * s) <= 18.0 * s:
				pause_tapped.emit()
				return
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
	elif event is InputEventMouseButton:
		## In a browser or on a desktop there is no touch device at all: every event here is a mouse,
		## and the overlay used to ignore all of them, so the pause icon and the seven action buttons
		## could not be pressed and the game could not be paused or attacked without a keyboard.
		## emulate_touch_from_mouse was tried first and did not deliver the events to this node, so the
		## hit test is shared instead: one pointer, one index, the same buttons.
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_down(mb.position)
			elif button_touches.has(MOUSE_POINTER):
				_release(button_touches[MOUSE_POINTER])
				button_touches.erase(MOUSE_POINTER)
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

## A mouse press on the overlay: settings, pause, or one of the seven action buttons. The movement
## stick and the look drag stay touch-only; a desktop player has WASD and the mouse camera.
func _mouse_down(pos: Vector2) -> void:
	var s := _ui_scale()
	## The mouse is also the hero's sword: `use_weapon_light` is bound to the left button. A click that
	## lands on the overlay must not swing as well, so a hit is marked handled and the player's own
	## `_input` never sees it. A click on the world is left alone and still attacks.
	if pos.distance_to(_design_offset() + SETTINGS_AT * s) <= 18.0 * s:
		get_viewport().set_input_as_handled()
		settings_tapped.emit()
		return
	if pos.distance_to(_design_offset() + PAUSE_AT * s) <= 18.0 * s:
		get_viewport().set_input_as_handled()
		pause_tapped.emit()
		return
	var hit := ""
	var best := INF
	for bname in BTN_AT:
		var d := pos.distance_to(_btn_pos(bname, s))
		if d <= _hit_radius(bname, s) and d < best:
			best = d
			hit = bname
	if hit != "":
		get_viewport().set_input_as_handled()
		button_touches[MOUSE_POINTER] = hit
		_press(hit)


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
