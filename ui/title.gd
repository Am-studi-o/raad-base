extends Control
## Title screen. The credits panel reads CREDITS.md from the project so the attribution lives in one
## place: adding an asset means editing that file, not this script.

const LEVEL := "res://demo_level/village.tscn"

var _panel : PanelContainer
var _text : RichTextLabel

func _ready() -> void:
	## A capture hook for the title screen, the same shape as the level's --frameshot: the font and
	## the Arabic shaping can only be judged from pixels.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--titleshot="):
			_title_shot(a.split("=", true, 1)[1])
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.07, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	box.custom_minimum_size = Vector2(300, 0)
	centre.add_child(box)

	var title := Label.new()
	title.text = "رعد"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	box.add_child(title)

	var sub := Label.new()
	sub.text = "RAAD — dark fantasy"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(0.75, 0.72, 0.70)
	box.add_child(sub)

	box.add_child(_button("ابدأ", _start))
	box.add_child(_button("الحقوق", _toggle_credits))
	## A browser tab has nothing to quit to. Pressing خروج there left a dead canvas and threw
	## "Cannot resume a context that has been closed" twice, so the button only exists off the web.
	if not OS.has_feature("web"):
		box.add_child(_button("خروج", func() -> void: get_tree().quit()))

	_panel = PanelContainer.new()
	_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.06, 0.07, 1.0)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.offset_left = 24
	_panel.offset_top = 24
	_panel.offset_right = -24
	_panel.offset_bottom = -24
	add_child(_panel)
	## A solid fill behind the text as well as the panel's own style: at 0.97 alpha the title showed
	## through the credits text.
	var fill := ColorRect.new()
	fill.color = Color(0.06, 0.06, 0.07)
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(fill)
	var scroll := ScrollContainer.new()
	_panel.add_child(scroll)
	_text = RichTextLabel.new()
	_text.fit_content = true
	_text.bbcode_enabled = false
	_text.text_direction = Control.TEXT_DIRECTION_LTR
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(300, 0)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_text)
	_panel.gui_input.connect(_on_panel_input)
	if "--credits" in OS.get_cmdline_user_args():
		_toggle_credits()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			var path := a.substr(7)
			await get_tree().process_frame
			await get_tree().process_frame
			await get_tree().process_frame
			get_viewport().get_texture().get_image().save_png(path)
			print("[TITLE] shot ", path, " size=", get_viewport().get_visible_rect().size)
			get_tree().quit()
	## The published build is the only place a query string exists: the smoke test needs to reach the
	## level without clicking a button it cannot see, so ?skip_title=1 goes straight in.
	if OS.has_feature("web"):
		var query := str(JavaScriptBridge.eval("window.location.search", true))
		if query.contains("skip_title"):
			print("[TITLE] skip_title from the URL, starting the level")
			_start()
	if "--autostart" in OS.get_cmdline_user_args():
		await get_tree().create_timer(0.5).timeout
		print("[TITLE] pressing start")
		_start()

func _button(label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(220, 52)
	b.pressed.connect(action)
	return b

## Deferred on purpose. The web build starts the level straight from `_ready()` when the URL asks
## for it (`?skip_title=1`), and changing the scene there removes the title from a tree that is still
## busy adding it - Godot answers "Parent node is busy adding/removing children, remove_child() can't
## be called at this time" and that was the only console error the published build ever reported.
## One message-queue tick later the tree is free, and a button press behaves the same way.
func _start() -> void:
	get_tree().call_deferred("change_scene_to_file", LEVEL)

func _toggle_credits() -> void:
	if not _panel.visible:
		_text.text = _credits()
	_panel.visible = not _panel.visible

func _on_panel_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_panel.visible = false

func _credits() -> String:
	if FileAccess.file_exists("res://CREDITS.md"):
		return FileAccess.get_file_as_string("res://CREDITS.md")
	return "CREDITS.md not found in the build."

func _title_shot(path: String) -> void:
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("[TITLE] wrote ", path)
	get_tree().quit(0)
