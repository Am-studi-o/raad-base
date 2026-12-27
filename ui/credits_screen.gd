extends Control
## In-game credits. Every third-party asset in the build is CC BY, and that licence asks the
## attribution to reach the person playing the game - not just the people reading the repo.
##
## Opened from the settings icon in the top-right of the HUD, closed by tapping anywhere.

const ENTRIES := [
	{
		"title": "Troll",
		"author": "SJunior3d",
		"licence": "CC BY 4.0",
		"url": "sketchfab.com/3d-models/troll-bceb1cb47186457c8571a23e6aff1b8e",
	},
	{
		"title": "Strong Knight",
		"author": "DJMaesen",
		"licence": "CC BY 4.0",
		"url": "sketchfab.com/3d-models/strong-knight-9d912e0fedb44b619fbd2a083bbf174f",
	},
	{
		"title": "Brother Knight",
		"author": "Vasian-Digital3D",
		"licence": "CC BY",
		"url": "sketchfab.com/3d-models/af70e26acb5146a9abf88d2cf59cc8b2",
	},
]

const GOLD := Color("#D6B25C")
const PAPER := Color("#E8DCC0")
const DIM := Color(0.0, 0.0, 0.0, 0.78)
const PLATE := Color(0.047, 0.043, 0.035, 0.96)

var _box: VBoxContainer

func _ready() -> void:
	## A Control added straight to a CanvasLayer keeps a zero rect: anchors are relative to a parent
	## Control, and there is none. Its own size has to be the viewport, and stay that way. The anchors
	## stay equal on both axes (top-left) on purpose: a full-rect preset would override that size after
	## _ready() and Godot logs "Nodes with non-equal opposite anchors will have their size overridden".
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	size = get_viewport_rect().size
	get_viewport().size_changed.connect(func() -> void: size = get_viewport_rect().size)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	## One plate with one wrapped label. The first two attempts used nested containers and the plate
	## collapsed to a one-character column, so the geometry is explicit now: full width minus 20 px
	## either side, centred vertically, tall enough for the entries.
	var frame := Panel.new()
	frame.anchor_left = 0.0
	frame.anchor_right = 1.0
	frame.anchor_top = 0.5
	frame.anchor_bottom = 0.5
	frame.offset_left = 20.0
	frame.offset_right = -20.0
	frame.offset_top = -190.0
	frame.offset_bottom = 190.0
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = PLATE
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(2)
	frame.add_theme_stylebox_override("panel", sb)
	add_child(frame)

	var text := "CREDITS\n\n"
	for e in ENTRIES:
		text += "%s - %s - %s\n%s\n\n" % [e["title"], e["author"], e["licence"], e["url"]]
	text += "Tap anywhere to close"

	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 16.0
	label.offset_top = 46.0
	label.offset_right = -16.0
	label.offset_bottom = -14.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", PAPER)
	label.add_theme_constant_override("line_spacing", 5)
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(label)

	## The title line is the only gold text; everything else stays in paper.
	var title := Label.new()
	title.text = "CREDITS"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", GOLD)
	title.position = Vector2(16, 14)
	frame.add_child(title)
	label.text = text.replace("CREDITS\n\n", "")

func _add_line(text: String, size: int, colour: Color) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	_box.add_child(l)

func open() -> void:
	visible = true
	move_to_front()

func close() -> void:
	visible = false

func toggle() -> void:
	if visible:
		close()
	else:
		open()

## Any tap closes the card: it is a read-only screen, and a stray tap should never leave the player
## stuck looking at credits in the middle of a fight.
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		close()
		accept_event()
	elif event is InputEventScreenTouch and event.pressed:
		close()
		accept_event()
