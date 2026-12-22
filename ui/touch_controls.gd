extends Control
## Touch overlay for the Cat Souls base (Raad build).
##
## Everything is sized from the SHORTER screen side so a 390x844 phone and a
## 1080x2340 phone get the same proportions:
##   primary actions (ATK, GRD)  diameter 14% of the short side
##   secondary actions (DGE, JMP) diameter 11%
##   utility icons (ITM, LCK, USE) diameter 8%, along the top-right edge
##   stick diameter 36%, bottom-left
## The right cluster lives entirely in the right third of the screen; nothing
## overlaps and nothing crosses into the centre third where the player looks.
##
## Movement drives move_* actions through Input.action_press so
## Input.get_vector() in set_root_move() works. Dragging elsewhere turns the
## FollowCam. Buttons fire InputEventAction on the template's own action names.

const PRIMARY_D := 0.14
const SECONDARY_D := 0.11
const ICON_D := 0.08
const STICK_D := 0.36
const LOOK_SENS := 0.0045

var move_touch := -1
var look_touch := -1
var stick_center := Vector2.ZERO
var stick_radius := 70.0
var stick_vec := Vector2.ZERO
var look_last := Vector2.ZERO
var button_touches := {}
var held := {}
var follow_cam : Node3D = null
var web_timer := 0.0
var frame_timer := 0.0
var framed_cam : Node3D = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_viewport().size_changed.connect(_relayout)
	_relayout()

func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size

func _short() -> float:
	var vp := _vp()
	return min(vp.x, vp.y)

func _relayout() -> void:
	var vp := _vp()
	var s := _short()
	stick_radius = s * STICK_D * 0.5
	stick_center = Vector2(s * 0.09 + stick_radius, vp.y - s * 0.10 - stick_radius)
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
		cam.default_spring = 3.2
		cam.spring_length = 3.2
		camera.h_offset = 0.10
	else:
		camera.fov = 75.0
		cam.default_spring = 2.6
		cam.spring_length = 2.6
		camera.h_offset = 0.25

## name -> [centre, radius, label]
func _buttons() -> Dictionary:
	var vp := _vp()
	var w := vp.x
	var h := vp.y
	var s := _short()
	var rp : float = s * PRIMARY_D * 0.5
	var rs : float = s * SECONDARY_D * 0.5
	var ri : float = s * ICON_D * 0.5
	var col : float = s * 0.14
	var row : float = s * 0.17
	var bx : float = w - s * 0.13
	var by : float = h - s * 0.15
	var d := {}
	d["attack"] = [Vector2(bx, by), rp, "ATK"]
	d["guard"] = [Vector2(bx, by - row), rp, "GRD"]
	d["dodge"] = [Vector2(bx - col, by), rs, "DGE"]
	d["jump"] = [Vector2(bx - col, by - row), rs, "JMP"]
	var ix : float = w - s * 0.05 - ri
	var iy : float = s * 0.10 + ri
	var step : float = 2.0 * ri + s * 0.02
	d["interact"] = [Vector2(ix, iy), ri, "USE"]
	d["lockon"] = [Vector2(ix - step, iy), ri, "LCK"]
	d["item"] = [Vector2(ix - step * 2.0, iy), ri, "ITM"]
	return d

## Public so test harnesses and automation press the real button centres.
func button_positions() -> Dictionary:
	var out := {}
	for bname in _buttons():
		out[bname] = _buttons()[bname][0]
	return out

## Fraction of the screen covered by controls, for layout checks.
func control_area_fraction() -> float:
	var vp := _vp()
	var area : float = PI * stick_radius * stick_radius
	for bname in _buttons():
		var r : float = _buttons()[bname][1]
		area += PI * r * r
	return area / (vp.x * vp.y)

## Smallest gap between any two control circles (negative means overlap).
func min_control_gap() -> float:
	var items := []
	for bname in _buttons():
		items.append(_buttons()[bname])
	items.append([stick_center, stick_radius, "stick"])
	var best := 1e9
	for i in items.size():
		for j in range(i + 1, items.size()):
			var a = items[i]
			var b = items[j]
			var gap : float = a[0].distance_to(b[0]) - a[1] - b[1]
			if gap < best:
				best = gap
	return best

## Machine-readable layout facts for tests and reviews.
func layout_report() -> Dictionary:
	var vp := _vp()
	var s := _short()
	var btns := _buttons()
	var out := {}
	out["screen"] = [vp.x, vp.y]
	out["short_side"] = s
	out["area_fraction"] = control_area_fraction()
	out["min_gap"] = min_control_gap()
	out["stick"] = {"centre": stick_center, "radius": stick_radius, "diameter_pct": 2.0 * stick_radius / s * 100.0}
	var leftmost := 1e9
	for bname in btns:
		var bp : Vector2 = btns[bname][0]
		var r : float = btns[bname][1]
		out[bname] = {"centre": bp, "radius": r, "diameter_pct": 2.0 * r / s * 100.0}
		leftmost = min(leftmost, bp.x - r)
	out["right_cluster_left_edge"] = leftmost
	out["centre_third_left"] = vp.x / 3.0
	out["crosses_centre_third"] = leftmost < vp.x / 3.0
	return out

func _draw() -> void:
	draw_circle(stick_center, stick_radius, Color(0, 0, 0, 0.20))
	draw_arc(stick_center, stick_radius, 0.0, TAU, 48, Color(1, 1, 1, 0.25), 2.0)
	draw_circle(stick_center + stick_vec * stick_radius, stick_radius * 0.42, Color(1, 1, 1, 0.35))
	var font := get_theme_default_font()
	var btns := _buttons()
	for bname in btns:
		var bp : Vector2 = btns[bname][0]
		var r : float = btns[bname][1]
		var label : String = btns[bname][2]
		var col := Color(0, 0, 0, 0.16)
		if held.get(bname, false):
			col = Color(0.9, 0.25, 0.2, 0.5)
		draw_circle(bp, r, col)
		draw_arc(bp, r, 0.0, TAU, 36, Color(1, 1, 1, 0.22), 1.5)
		if font:
			var fs : int = max(9, int(r * 0.5))
			var tw : float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, bp + Vector2(-tw * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.7))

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

func _hit(pos: Vector2) -> String:
	var btns := _buttons()
	var hit := ""
	var best := 1e9
	for bname in btns:
		var bp : Vector2 = btns[bname][0]
		var r : float = btns[bname][1]
		var d : float = pos.distance_to(bp)
		if d <= r * 1.15 and d < best:
			best = d
			hit = bname
	return hit

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var pos : Vector2 = event.position
		if event.pressed:
			var hit := _hit(pos)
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
	var v := (pos - stick_center) / stick_radius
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

func _process(delta: float) -> void:
	## The player can be spawned after this autoload (village spawn site, scene
	## reload after death), so framing has to be re-applied whenever the camera
	## appears or changes. Without this the stock over-the-shoulder offset stays
	## on and the hero sits against the left edge in portrait.
	frame_timer += delta
	if frame_timer >= 0.5:
		frame_timer = 0.0
		var cam = _find_cam()
		if cam != null and cam != framed_cam:
			framed_cam = cam
			_apply_camera_framing(_vp())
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
