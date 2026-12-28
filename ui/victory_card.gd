extends CanvasLayer
## The card that ends stage 2. The warden on the roof was the last fight in the stage, and until this
## card existed killing it did nothing at all: no sound, no card, nothing to tell the player the fight
## was over rather than the game stuck. It is drawn in the same warm-black glass and gold rim as the
## pause card, because it belongs to the same HUD and not to a different game.

signal restarted

const FILL := Color(0.051, 0.038, 0.030, 0.96)
const GOLD := Color("#D6B25C")
const INK := Color("#F2E2BC")
const DIM := Color(0, 0, 0, 0.62)

var _root: Control
var _button: Button


func _ready() -> void:
	layer = 96
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel(FILL))
	card.custom_minimum_size = Vector2(260, 0)
	card.set_anchors_preset(Control.PRESET_CENTER)
	_root.add_child(card)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	var title := Label.new()
	title.text = "انتهت المرحلة"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", INK)
	box.add_child(title)

	var line := Label.new()
	line.text = "الواردن وقع"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size", 17)
	line.add_theme_color_override("font_color", Color("#B79B62"))
	box.add_child(line)

	_button = Button.new()
	_button.name = "Again"
	_button.text = "من الأول"
	_button.focus_mode = Control.FOCUS_NONE
	_button.custom_minimum_size = Vector2(200, 52)
	_button.add_theme_font_size_override("font_size", 22)
	_button.add_theme_color_override("font_color", INK)
	_button.add_theme_color_override("font_hover_color", Color("#FFF3D6"))
	_button.add_theme_color_override("font_pressed_color", Color("#FFF3D6"))
	_button.add_theme_stylebox_override("normal", _panel(Color(0.09, 0.07, 0.05, 0.98)))
	_button.add_theme_stylebox_override("hover", _panel(Color(0.13, 0.10, 0.08, 0.98)))
	_button.add_theme_stylebox_override("pressed", _panel(Color(0.20, 0.15, 0.10, 0.98)))
	_button.pressed.connect(_on_restart)
	box.add_child(_button)

	## Centred by hand for the same reason as the pause card: PRESET_CENTER on a PanelContainer keeps
	## its minimum size, so the anchor alone leaves it at the top-left corner.
	get_viewport().size_changed.connect(_place)
	_place()


func _place() -> void:
	if _root == null or _root.get_child_count() < 2:
		return
	var card := _root.get_child(1) as Control
	if card == null:
		return
	card.size = card.get_combined_minimum_size()
	card.position = (get_viewport().get_visible_rect().size - card.size) * 0.5


func _panel(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 16
	sb.content_margin_bottom = 16
	return sb


func open() -> void:
	visible = true
	get_tree().paused = true
	_place()


func _on_restart() -> void:
	## A hit that landed on the killing blow can still be holding the time scale down.
	HitStop.reset()
	get_tree().paused = false
	restarted.emit()
	get_tree().reload_current_scene()
