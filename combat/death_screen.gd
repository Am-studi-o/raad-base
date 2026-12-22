extends CanvasLayer
class_name DeathScreen

## Shown when the hero's health reaches zero: the base scene's own card fades in the black
## background and the GAME OVER label, and this layer adds the one thing it is missing, a button
## that starts the fight again from the top.
##
## Restarting reloads the current scene, which is the whole reset: hero health and position, every
## enemy, the HUD, the item slot, the world. Nothing is carried over.
##
## The label is Latin on purpose: the project ships no font with Arabic glyphs, so Arabic text
## renders as empty boxes. Add a font and this string can become "من الأول".

const LABEL := "RESTART"
const FADE_IN := 1.6

## Same iron-and-parchment palette as the touch overlay, so the button belongs to the HUD.
const FILL := Color(0.078, 0.063, 0.059, 0.92)
const EDGE := Color("#6B5B43")
const INK := Color("#E8DCC0")

var _button : Button
var _root : Control


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	_button = Button.new()
	_button.name = "Restart"
	_button.text = LABEL
	_button.focus_mode = Control.FOCUS_NONE
	_button.add_theme_font_size_override("font_size", 22)
	_button.add_theme_color_override("font_color", INK)
	_button.add_theme_color_override("font_hover_color", Color("#FFF3D6"))
	_button.add_theme_color_override("font_pressed_color", Color("#FFF3D6"))
	_button.add_theme_stylebox_override("normal", _panel(FILL))
	_button.add_theme_stylebox_override("hover", _panel(Color(0.13, 0.10, 0.08, 0.95)))
	_button.add_theme_stylebox_override("pressed", _panel(Color(0.20, 0.15, 0.10, 0.98)))
	_button.add_theme_stylebox_override("focus", _panel(FILL))
	_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_button.custom_minimum_size = Vector2(196.0, 56.0)
	_button.pressed.connect(_on_restart)
	_button.modulate = Color(1, 1, 1, 0)
	_root.add_child(_button)
	_place()

	get_viewport().size_changed.connect(_place)
	# let the base scene's black fade and GAME OVER land before the button arrives. The tween
	# ignores the time scale: a hit that landed on the killing blow can still be holding the world
	# in slow motion, and the button must not crawl in because of it.
	var tween := create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_interval(FADE_IN)
	tween.tween_property(_button, "modulate:a", 1.0, 0.35)


func _place() -> void:
	if _button == null:
		return
	var view := get_viewport().get_visible_rect().size
	_button.size = Vector2(196.0, 56.0)
	_button.position = Vector2(view.x * 0.5 - _button.size.x * 0.5, view.y * 0.66)


func _panel(bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(2)
	sb.border_color = EDGE
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	return sb


func _on_restart() -> void:
	# A hit that landed on the killing blow can still be holding the time scale down.
	HitStop.reset()
	get_tree().reload_current_scene()
