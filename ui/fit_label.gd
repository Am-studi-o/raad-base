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
	ls.font_size = px
	label_settings = ls
