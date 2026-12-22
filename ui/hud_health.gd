extends Control
class_name HudHealth
## Dark-fantasy health bar: one rounded bar across the top, iron-dark track, crimson fill with a
## thin top highlight, and a ghost bar that drains behind a fast drop so a hit reads at a glance.

const BAR_HEIGHT := 18.0
const BAR_MARGIN := 12.0
const CORNER := 9.0
const DROP_SECONDS := 0.2
const GHOST_RATE := 0.45 ## fraction of the whole bar per second

const TRACK := Color("#1A1618")
const EDGE := Color(0.08, 0.07, 0.09, 1.0)
const FILL_TOP := Color("#C0392B")
const FILL_MID := Color("#9E2B20")
const FILL_BOTTOM := Color("#7B1E14")
const GHOST := Color(0.85, 0.42, 0.12, 0.42)
const HIGHLIGHT := Color("#E8746A")

@export var health_system : HealthSystem

var _max := 1.0
var _value := 1.0
var _shown := 1.0
var _ghost := 1.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if health_system:
		_max = maxf(float(health_system.total_health), 1.0)
		_value = clampf(float(health_system.total_health), 0.0, _max)
		_shown = _value
		_ghost = _value
		health_system.health_updated.connect(_on_health_updated)
	get_viewport().size_changed.connect(_relayout)
	_relayout()

func _relayout() -> void:
	var vp := get_viewport().get_visible_rect().size
	position = Vector2(BAR_MARGIN, BAR_MARGIN)
	size = Vector2(maxf(vp.x - BAR_MARGIN * 2.0, 60.0), BAR_HEIGHT)
	queue_redraw()

func _on_health_updated(new_health) -> void:
	_value = clampf(float(new_health), 0.0, _max)
	if _value > _ghost:
		_ghost = _value
	queue_redraw()

func _process(delta: float) -> void:
	if _shown > _value:
		_shown = maxf(_value, _shown - delta / DROP_SECONDS * maxf(_max, 1.0))
	elif _shown < _value:
		_shown = _value
	if _ghost > _shown:
		_ghost = maxf(_shown, _ghost - delta * GHOST_RATE * maxf(_max, 1.0))
	queue_redraw()

func _box(bg: Color, radii := true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	if radii:
		sb.corner_radius_top_left = int(CORNER)
		sb.corner_radius_top_right = int(CORNER)
		sb.corner_radius_bottom_left = int(CORNER)
		sb.corner_radius_bottom_right = int(CORNER)
	return sb

func _edge_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.draw_center = false
	sb.border_color = EDGE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(CORNER))
	return sb

func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_style_box(_box(TRACK), Rect2(Vector2.ZERO, size))

	var ghost_w := w * clampf(_ghost / _max, 0.0, 1.0)
	if ghost_w > 2.0:
		draw_style_box(_box(GHOST), Rect2(0.0, 0.0, ghost_w, h))

	var fill_w := w * clampf(_shown / _max, 0.0, 1.0)
	if fill_w > 2.0:
		var half := h * 0.5
		# Top half keeps the top corners rounded, bottom half keeps the bottom ones, so the fill
		# stays inside the track's outline at both ends.
		var top := _box(FILL_TOP)
		top.corner_radius_bottom_left = 0
		top.corner_radius_bottom_right = 0
		draw_style_box(top, Rect2(0.0, 0.0, fill_w, half))
		var mid := _box(FILL_MID)
		mid.set_corner_radius_all(0)
		draw_style_box(mid, Rect2(0.0, half * 0.6, fill_w, half * 0.5))
		var bottom := _box(FILL_BOTTOM)
		bottom.corner_radius_top_left = 0
		bottom.corner_radius_top_right = 0
		draw_style_box(bottom, Rect2(0.0, half, fill_w, h - half))
		var line_end := maxf(fill_w - CORNER, CORNER + 1.0)
		draw_line(Vector2(CORNER, 2.0), Vector2(line_end, 2.0), Color(HIGHLIGHT, 0.6), 1.0)

	draw_style_box(_edge_box(), Rect2(Vector2.ZERO, size))
