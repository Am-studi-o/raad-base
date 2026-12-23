extends Control
class_name HudHealth
## Dark-fantasy health bar: a real framed bar under the notch, not a red line stuck to the first
## pixel of the screen. Iron bezel, thin gold rim, crimson fill with a top highlight, and a ghost
## bar that drains behind a fast drop so a hit reads at a glance.

const DESIGN_W := 390.0
const TOP := 58.0          ## clears the 59 px safe area of an iPhone 15 Pro at 390 wide
const BAR_HEIGHT := 22.0
const BAR_MARGIN := 14.0
const CORNER := 5.0
const INSET := 3.0         ## bezel width between the gold rim and the track
const DROP_SECONDS := 0.2
const GHOST_RATE := 0.45   ## fraction of the whole bar per second

const BEZEL := Color(0.055, 0.043, 0.035, 0.88)
const GOLD := Color("#B8934E")
const TRACK := Color("#23262A")
const FILL_TOP := Color("#CD4A3A")
const FILL_MID := Color("#B93C2E")
const FILL_BOTTOM := Color("#A03428")
const GHOST := Color(0.85, 0.42, 0.12, 0.38)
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

func _scale() -> float:
	return clamp(get_viewport().get_visible_rect().size.x / DESIGN_W, 0.80, 1.60)

func _relayout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var s := _scale()
	position = Vector2(BAR_MARGIN * s, TOP * s)
	size = Vector2(maxf(vp.x - BAR_MARGIN * 2.0 * s, 60.0), BAR_HEIGHT * s)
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

func _box(bg: Color, radius: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(int(radius))
	return sb

func _draw() -> void:
	var w := size.x
	var h := size.y
	var s := _scale()
	var inset := INSET * s
	var rad := CORNER * s

	# Drop shadow first, so the bar separates from a bright sky or a lit wall.
	draw_style_box(_box(Color(0, 0, 0, 0.32), rad), Rect2(0.0, 2.0 * s, w, h))
	# Iron bezel with a thin gold rim: the frame is what makes it read as a bar, not a smear.
	draw_style_box(_box(BEZEL, rad), Rect2(Vector2.ZERO, size))
	draw_rect(Rect2(0.75, 0.75, w - 1.5, h - 1.5), GOLD, false, 1.5)

	var inner := Rect2(inset, inset, w - inset * 2.0, h - inset * 2.0)
	var inner_rad := maxf(rad - inset, 1.0)
	draw_style_box(_box(TRACK, inner_rad), inner)

	var span := inner.size.x
	var ghost_w := span * clampf(_ghost / _max, 0.0, 1.0)
	if ghost_w > 2.0:
		draw_style_box(_box(GHOST, inner_rad), Rect2(inner.position, Vector2(ghost_w, inner.size.y)))

	var fill_w := span * clampf(_shown / _max, 0.0, 1.0)
	if fill_w > 2.0:
		var half := inner.size.y * 0.5
		var top := _box(FILL_TOP, inner_rad)
		top.corner_radius_bottom_left = 0
		top.corner_radius_bottom_right = 0
		draw_style_box(top, Rect2(inner.position, Vector2(fill_w, half)))
		var mid := _box(FILL_MID, 0.0)
		draw_style_box(mid, Rect2(inner.position + Vector2(0, half * 0.6), Vector2(fill_w, half * 0.5)))
		var bottom := _box(FILL_BOTTOM, inner_rad)
		bottom.corner_radius_top_left = 0
		bottom.corner_radius_top_right = 0
		draw_style_box(bottom, Rect2(inner.position + Vector2(0, half), Vector2(fill_w, inner.size.y - half)))
		# Bevel, not a painted-on stripe: a dark lip on the fill's top edge and the highlight one
		# pixel lower, both inset 2 px from the frame.
		var bevel_y := inner.position.y + 2.0 * s
		var line_end := maxf(inner.position.x + fill_w - inner_rad - 2.0 * s, inner.position.x + inner_rad + 3.0 * s)
		draw_line(Vector2(inner.position.x + inner_rad + 1.0 * s, bevel_y), Vector2(line_end, bevel_y), Color(0, 0, 0, 0.35), maxf(1.0, s))
		draw_line(Vector2(inner.position.x + inner_rad + 1.0 * s, bevel_y + maxf(1.0, s)), Vector2(line_end, bevel_y + maxf(1.0, s)), Color(HIGHLIGHT, 0.45), maxf(1.0, s))
