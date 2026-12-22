extends Label
## A label laid out with fixed pixel offsets clips on a phone: GAME OVER at 572 px read as
## "AME OVER" at 390 px wide. This scales the font to the viewport instead.

@export var width_divisor := 7.0
@export var min_size := 26
@export var max_size := 120

func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	_fit()

func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	var px := int(clampf(vp.x / width_divisor, float(min_size), float(max_size)))
	var ls: LabelSettings = label_settings.duplicate() as LabelSettings if label_settings != null else LabelSettings.new()
	## The scene's LabelSettings points at a FontFile sub-resource that carries cache settings but no
	## font data, so every glyph fell back to an empty box: "GAME OVER" rendered as a row of hollow
	## rectangles over the health bar. A font with no bytes is not a font; use the engine's own.
	var f: Font = ls.font
	if f == null:
		ls.font = ThemeDB.fallback_font
	elif f is FontFile and (f as FontFile).data.is_empty():
		ls.font = ThemeDB.fallback_font
	## Pale blue on black was barely readable; a warm near-white with a dark outline reads at a
	## glance, which is the whole job of this label.
	ls.font_color = Color(1.0, 0.94, 0.82)
	ls.outline_size = 8
	ls.outline_color = Color(0.04, 0.03, 0.02, 1.0)
	ls.shadow_size = 4
	ls.shadow_color = Color(0.0, 0.0, 0.0, 0.85)
	ls.font_size = px
	label_settings = ls
