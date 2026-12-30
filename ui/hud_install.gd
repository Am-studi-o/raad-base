extends Node
## The HUD the user specified, in one place: two small bars, four flat icons, a cluster under the
## right thumb and a stick under the left, all drawn by ui/hud_raad.gd, with the template's own HUD
## hidden and its touch controls left alive so the buttons still drive the game.
##
## Both stages add this node, so stage 2 does not wear the template's HUD while stage 1 wears the
## accepted one. It is a node rather than a function because the phone readout keeps state.

## How long the four numbers and the render-scale switch stay on screen after the level starts.
const READOUT_MS := 30000

var player: Node3D
var open_credits := false

var _readout_label: Label = null
var _readout_button: Button = null
var _readout_timer: Timer = null
var _readout_until_ms := 0
var _first_frame_ms := -1


func _ready() -> void:
	_install()


func _process(_delta: float) -> void:
	if _first_frame_ms < 0:
		## Time since the engine started, at the first frame this level processes: the number the
		## "opens in three seconds" bar is about, and the one no desktop box can give.
		_first_frame_ms = Time.get_ticks_msec()


func _install() -> void:
	var layer := CanvasLayer.new()
	layer.name = "RaadHUD"
	layer.layer = 100
	add_child(layer)
	var hud := Control.new()
	hud.name = "RaadHudDraw"
	hud.set_script(load("res://ui/hud_raad.gd"))
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl == null or cl == layer or not cl.visible:
			continue
		var nm := str(cl.name).to_lower()
		if nm.contains("hud") or nm.contains("ui") or nm.contains("touch"):
			if not nm.contains("touch"):
				cl.visible = false
	## The template also draws a framed item slot in the corner; the user's HUD has the potion in the
	## cluster, so the old slot is switched off with the rest of the template's artwork.
	var hid := 0
	for n3 in get_tree().root.find_children("*", "Control", true, false):
		var c3 := n3 as Control
		if c3 == null or c3 == hud or not c3.visible:
			continue
		var nm3 := str(c3.name).to_lower()
		if nm3.contains("itemslot") or nm3.contains("item_slot") or nm3.contains("itembutton"):
			c3.visible = false
			hid += 1
	## The bars follow the player's own health the moment the HUD exists. Stamina has no source in
	## the player yet, so that bar is drawn full and will be wired when the stat exists.
	var hs = player.get("health_system") if player != null else null
	if hs != null and hud.has_method("set_bars"):
		var upd := func() -> void:
			var cur := float(hs.get("current_health"))
			var mx := float(hs.get("total_health"))
			var st := float(player.get("stamina")) if player.get("stamina") != null else mx
			var stm := float(player.get("stamina_max")) if player.get("stamina_max") != null else mx
			hud.call("set_bars", cur, mx, st, stm)
		upd.call()
		if hs.has_signal("health_updated"):
			hs.connect("health_updated", func(_a = null, _b = null) -> void: upd.call())
		if player.has_signal("stamina_changed"):
			player.connect("stamina_changed", func(_a = 0.0, _b = 0.0) -> void: upd.call())
	## The potion count is real: InventorySystem owns it, decrements it on use and re-emits the array.
	## The overlay draws one pip per potion left, because the user's HUD has no letters in it.
	var inv = player.get("inventory_system") if player != null else null
	var tc := get_tree().current_scene.find_child("TouchControls", true, false)
	if tc == null:
		for n in get_tree().root.find_children("*", "Control", true, false):
			if (n as Control).get_script() != null and str((n as Control).get_script().resource_path).ends_with("touch_controls.gd"):
				tc = n
				break
	if inv != null and tc != null and tc.has_method("set_potions"):
		var sync_potions := func(_a = null) -> void:
			var arr: Array = inv.get("inventory")
			var cur = arr[0] if arr.size() > 0 else null
			var cnt: int = int(cur.count) if cur != null else 0
			tc.call("set_potions", cnt, 3)
			print("[POTION] count=%d" % cnt)
		sync_potions.call()
		if inv.has_signal("inventory_updated"):
			inv.connect("inventory_updated", func(_arr = null) -> void: sync_potions.call())
		if player.has_signal("item_used"):
			player.connect("item_used", func() -> void: sync_potions.call())
		print("[HUD] potion pips wired to InventorySystem")
	## Credits: the CC BY attribution has to reach the player, not only the repo. The card lives on
	## the HUD layer and the settings icon in the top-right opens it.
	var credits := Control.new()
	credits.name = "CreditsScreen"
	credits.set_script(load("res://ui/credits_screen.gd"))
	layer.add_child(credits)
	if tc != null and tc.has_signal("settings_tapped"):
		tc.connect("settings_tapped", func() -> void: credits.call("toggle"))
	## The pause card: the third icon in the top-right row. It runs with the tree paused, which is the
	## only way its own button can be pressed while the world is stopped.
	var pause := CanvasLayer.new()
	pause.name = "PauseMenu"
	pause.set_script(load("res://ui/pause_menu.gd"))
	layer.add_child(pause)
	if tc != null and tc.has_signal("pause_tapped"):
		tc.connect("pause_tapped", func() -> void: pause.call("toggle"))
		print("[HUD] pause card wired to the top-right pause icon")
	if open_credits or "--credits" in OS.get_cmdline_user_args():
		credits.call("open")
	if _readout_wanted():
		_phone_readout(layer)
	print("[HUD] raad hud installed, template items hidden=", hid)
	if OS.get_environment("RAAD_HUDDIAG") != "":
		for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
			print("[HUD] canvaslayer ", str((n as CanvasLayer).name), " visible=", (n as CanvasLayer).visible, " path=", str((n as CanvasLayer).get_path()))
		for n2 in get_tree().root.find_children("*", "Control", true, false):
			var c2 := n2 as Control
			if c2.get_parent() is CanvasLayer or str(c2.name).to_lower().contains("hud") or str(c2.name).to_lower().contains("control"):
				print("[HUD] control ", str(c2.name), " parent=", str(c2.get_parent().name), " visible=", c2.visible, " path=", str(c2.get_path()))


## The numbers only a phone can give, and the one switch that says which half of the frame is
## expensive. Four numbers, no words - the HUD carries no letters:
##   seconds since the engine started to the level's first frame, frames per second, that frame in
##   milliseconds, and the draw calls the frame is paying for.
## The button beside them flips the 3D render scale between 1.0 and 0.5. If the frame improves a lot
## at 0.5 the frame is fill-rate bound; if it barely moves, the cost is on the CPU side. Shown for
## thirty seconds and then removed, so the HUD the user accepted is exactly as he left it; tapping
## the button re-arms the window.
func _phone_readout(layer: CanvasLayer) -> void:
	var vp := get_viewport().get_visible_rect().size
	var label := Label.new()
	label.name = "PhoneReadout"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 17)
	label.add_theme_color_override("font_color", Color("#D6B25C"))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	## Below the two bars, above everything else the frame draws: a plain position and an explicit
	## size, because a Control added straight to a CanvasLayer keeps a zero rect.
	label.position = Vector2(0.0, vp.y * 0.052)
	label.size = Vector2(vp.x, 24.0)
	layer.add_child(label)
	_readout_label = label
	var btn := Button.new()
	btn.name = "RenderScaleToggle"
	btn.text = "1.0"
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color("#D6B25C"))
	btn.add_theme_color_override("font_hover_color", Color("#F0D79A"))
	btn.add_theme_color_override("font_pressed_color", Color("#F0D79A"))
	for st in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.051, 0.038, 0.030, 0.88)
		box.border_color = Color("#D6B25C")
		box.set_border_width_all(1)
		box.set_corner_radius_all(2)
		btn.add_theme_stylebox_override(st, box)
	btn.position = Vector2(vp.x * 0.5 + 76.0, vp.y * 0.052 - 4.0)
	btn.size = Vector2(48.0, 26.0)
	btn.pressed.connect(_toggle_render_scale.bind(btn))
	layer.add_child(btn)
	_readout_button = btn
	var timer := Timer.new()
	timer.wait_time = 0.2
	timer.autostart = true
	add_child(timer)
	timer.timeout.connect(_update_readout)
	_readout_timer = timer
	_readout_until_ms = Time.get_ticks_msec() + READOUT_MS
	_update_readout()


## The render-scale switch: 1.0 renders the 3D view at native resolution, 0.5 at half in each axis.
## On a phone, if the frame time collapses at 0.5 the frame is fill-rate bound; if it hardly moves,
## the cost is CPU and no amount of resolution will help.
func _toggle_render_scale(btn: Button) -> void:
	var vp := get_viewport()
	if vp.scaling_3d_scale > 0.75:
		vp.scaling_3d_scale = 0.5
		btn.text = "0.5"
	else:
		vp.scaling_3d_scale = 1.0
		btn.text = "1.0"
	_readout_until_ms = Time.get_ticks_msec() + READOUT_MS
	print("[PERF] scaling_3d_scale=", vp.scaling_3d_scale)


func _update_readout() -> void:
	if _readout_label == null or not is_instance_valid(_readout_label):
		return
	if Time.get_ticks_msec() > _readout_until_ms:
		_readout_label.queue_free()
		_readout_label = null
		if is_instance_valid(_readout_button):
			_readout_button.queue_free()
		_readout_button = null
		if is_instance_valid(_readout_timer):
			_readout_timer.queue_free()
		_readout_timer = null
		return
	if _first_frame_ms < 0:
		return
	var fps := Engine.get_frames_per_second()
	var ms := int(1000.0 / maxf(float(fps), 1.0))
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_readout_label.text = "%.1f · %d · %d · %d" % [float(_first_frame_ms) / 1000.0, fps, ms, draws]

## The phone readout is a measuring tool, not part of the game. It used to be installed on every run and
## sat in the middle of the frame for the first thirty seconds - the art review found "87.6 · 2 · 500 ·
## 383" and the render-scale button in a published build. Now it only appears when the page or the
## command line asks for it.
func _readout_wanted() -> bool:
	if OS.get_environment("RAAD_READOUT") != "":
		return true
	for a in OS.get_cmdline_user_args():
		if a == "--readout":
			return true
	if OS.has_feature("web"):
		var q := String(JavaScriptBridge.eval("window.location.search", true))
		return q.contains("readout=1")
	return false
