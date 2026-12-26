extends Control
## The HUD the user asked for, drawn to his numbers: two small bars top-left, four flat icons
## top-right, a Dark-Souls style cluster under the right thumb and a stick under the left. Everything
## is line art on a transparent interior - the scene shows through every button - and there is not a
## letter anywhere.
##
## Authored on the 390x844 phone the design was graded on and scaled to whatever the viewport is.

const DESIGN := Vector2(390.0, 844.0)

const BAR_BG := Color(0.047, 0.043, 0.035, 0.85)   # #0C0B09 at 85%
const BAR_EDGE := Color("#967834")
const HP_FILL := Color("#AE241E")
const ST_FILL := Color("#6A8434")
const GOLD := Color("#D6B25C")
const GOLD_INNER := Color(0.588, 0.471, 0.204, 0.60)  # #967834 at 60%
const HALO := Color(0.0, 0.0, 0.0, 0.45)

## top-left bars, in design units
const HP_RECT := Rect2(12, 19, 132, 11)
const ST_RECT := Rect2(12, 36, 101, 8)

## top-right icon centres
const TOP_Y := 25.0
const TOP_X := [270.0, 302.0, 334.0, 366.0]
const TOP_SIZE := 24.0

## right-hand cluster
const SWORD := Vector2(320, 726)
const SWORD_R := 42.0
const POTION := Vector2(320, 634)
const PARRY := Vector2(250, 662)
const DODGE := Vector2(240, 760)
const SMALL_R := 24.0

## stick
const STICK_CENTRE := Vector2(88, 704)
const STICK_R := 52.0
const KNOB_R := 21.0

var _scale := 1.0
var _offset := Vector2.ZERO
## Where the top row starts, in design units. Not a fixed number: on a phone the status bar owns the
## first ~47 px and a hard-coded y would put the bars under it in fullscreen.
var _top_y := 19.0
var _hp := 1.0
var _st := 1.0
var _knob := Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	get_viewport().size_changed.connect(_relayout)
	_relayout()

func _relayout() -> void:
	var vp := get_viewport_rect().size
	_scale = minf(vp.x / DESIGN.x, vp.y / DESIGN.y)
	_offset = (vp - DESIGN * _scale) * 0.5
	## The safe-area inset plus 6, but never above the 19 the user asked for: on a phone with no
	## inset the row stays exactly where he put it, and on a notched one it clears the status bar.
	_top_y = maxf(_safe_top_design() + 6.0, HP_RECT.position.y)
	queue_redraw()

## The display's own top inset, converted to design units. Zero on desktop and in a headless run.
func _safe_top_design() -> float:
	if DisplayServer.get_name() == "headless" or _scale <= 0.0:
		return 0.0
	var sa := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.y <= 0 or sa.size.y <= 0:
		return 0.0
	var vp := get_viewport_rect().size
	return float(sa.position.y) * (vp.y / float(win.y)) / _scale

## The player's own numbers drive the bars when they exist.
func set_bars(health: float, health_max: float, stamina: float, stamina_max: float) -> void:
	_hp = clampf(health / maxf(health_max, 1.0), 0.0, 1.0)
	_st = clampf(stamina / maxf(stamina_max, 1.0), 0.0, 1.0)
	queue_redraw()

func _p(v: Vector2) -> Vector2:
	return _offset + v * _scale

func _r(r: Rect2) -> Rect2:
	return Rect2(_p(r.position), r.size * _scale)

func _draw() -> void:
	var dy := _top_y - HP_RECT.position.y
	_draw_bar(Rect2(HP_RECT.position + Vector2(0, dy), HP_RECT.size), _hp, HP_FILL)
	_draw_bar(Rect2(ST_RECT.position + Vector2(0, dy), ST_RECT.size), _st, ST_FILL)
	for i in TOP_X.size():
		_draw_top_icon(i, Vector2(float(TOP_X[i]), TOP_Y + dy))
	## The cluster and the stick are drawn by ui/touch_controls.gd, which also owns their input -
	## drawing them here as well would put two sets of rings on the screen.

func _draw_bar(r: Rect2, value: float, fill: Color) -> void:
	var rr := _r(r)
	# black halo outside the frame, then the dark plate, then a 1 px edge with a black line inside it,
	# then the fill: the gold never touches the scene, which is what made the bar vanish on light stone
	var two := _scale * 2.0
	draw_rect(Rect2(rr.position - Vector2(two, two), rr.size + Vector2(two, two) * 2.0), HALO, false, two)
	draw_rect(rr, BAR_BG, true)
	draw_rect(rr, BAR_EDGE, false, maxf(1.0, _scale))
	draw_rect(Rect2(rr.position + Vector2(_scale, _scale), rr.size - Vector2(_scale, _scale) * 2.0), HALO, false, maxf(1.0, _scale))
	var inner := Rect2(rr.position + Vector2(_scale, _scale), Vector2(rr.size.x - 2.0 * _scale, rr.size.y - 2.0 * _scale))
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * value, inner.size.y)), fill, true)

## A button: black halo, 2px gold rim, 1px dimmer inner line, and nothing inside.
func _draw_disc(c: Vector2, radius: float) -> void:
	var p := _p(c)
	var r := radius * _scale
	## Black halo outside the gold rim and another inside it: measured on the sword, the gold went
	## straight into the stone and the button disappeared at 13 luma.
	draw_arc(p, r + 2.0 * _scale, 0.0, TAU, 64, HALO, 2.0 * _scale, true)
	draw_arc(p, r, 0.0, TAU, 64, GOLD, 2.0 * _scale, true)
	draw_arc(p, r - 2.0 * _scale, 0.0, TAU, 64, GOLD_INNER, maxf(1.0, _scale), true)
	draw_arc(p, r - 3.5 * _scale, 0.0, TAU, 64, HALO, 1.5 * _scale, true)

func _draw_knob() -> void:
	var p := _p(STICK_CENTRE + _knob)
	draw_circle(p, KNOB_R * _scale, Color(0.0, 0.0, 0.0, 0.30))
	draw_arc(p, KNOB_R * _scale, 0.0, TAU, 48, GOLD, 2.0 * _scale, true)

func _stroke(w: float) -> float:
	return w * _scale

func _draw_top_icon(i: int, c: Vector2) -> void:
	var p := _p(c)
	var s := TOP_SIZE * 0.5 * _scale
	var col := GOLD
	match i:
		0:  # settings: a gear as a ring with eight teeth
			draw_arc(p, s * 0.55, 0.0, TAU, 32, col, _stroke(2.4), true)
			for k in 8:
				var a := TAU * float(k) / 8.0
				draw_line(p + Vector2(cos(a), sin(a)) * s * 0.62, p + Vector2(cos(a), sin(a)) * s, col, _stroke(2.4))
		1:  # bag: a box with a handle
			draw_rect(Rect2(p + Vector2(-s * 0.7, -s * 0.35), Vector2(s * 1.4, s * 1.15)), col, false, _stroke(2.4))
			draw_arc(p + Vector2(0, -s * 0.35), s * 0.4, PI, TAU, 16, col, _stroke(2.4), true)
		2:  # map: folded paper
			var w := s * 1.4
			var h := s * 1.1
			draw_polyline(PackedVector2Array([
				p + Vector2(-w * 0.5, -h * 0.5), p + Vector2(-w * 0.17, -h * 0.35),
				p + Vector2(w * 0.17, -h * 0.5), p + Vector2(w * 0.5, -h * 0.35),
				p + Vector2(w * 0.5, h * 0.5), p + Vector2(w * 0.17, h * 0.35),
				p + Vector2(-w * 0.17, h * 0.5), p + Vector2(-w * 0.5, h * 0.35),
				p + Vector2(-w * 0.5, -h * 0.5)]), col, _stroke(2.4), true)
			draw_line(p + Vector2(-w * 0.17, -h * 0.35), p + Vector2(-w * 0.17, h * 0.5), col, _stroke(2.0))
			draw_line(p + Vector2(w * 0.17, -h * 0.5), p + Vector2(w * 0.17, h * 0.35), col, _stroke(2.0))
		3:  # pause: two vertical lines, not two solid bars - a filled block read as a blob next to
			# the line-art icons (density 0.80 against their 0.26-0.38)
			draw_line(p + Vector2(-s * 0.30, -s * 0.8), p + Vector2(-s * 0.30, s * 0.8), col, _stroke(2.4))
			draw_line(p + Vector2(s * 0.30, -s * 0.8), p + Vector2(s * 0.30, s * 0.8), col, _stroke(2.4))

func _draw_icon_sword(p: Vector2, r: float) -> void:
	var col := GOLD
	var tip := p + Vector2(r * 0.55, -r * 0.55)
	var base := p + Vector2(-r * 0.45, r * 0.45)
	draw_line(base, tip, col, _stroke(3.0))
	draw_line(p + Vector2(-r * 0.62, r * 0.10), p + Vector2(-r * 0.10, r * 0.62), col, _stroke(3.0))
	draw_line(p + Vector2(-r * 0.55, r * 0.55), p + Vector2(-r * 0.28, r * 0.28), col, _stroke(3.0))

func _draw_icon_potion(p: Vector2, r: float) -> void:
	var col := GOLD
	draw_polyline(PackedVector2Array([
		p + Vector2(-r * 0.18, -r * 0.55), p + Vector2(-r * 0.18, -r * 0.15),
		p + Vector2(-r * 0.45, r * 0.45), p + Vector2(r * 0.45, r * 0.45),
		p + Vector2(r * 0.18, -r * 0.15), p + Vector2(r * 0.18, -r * 0.55)]), col, _stroke(2.6), true)
	draw_line(p + Vector2(-r * 0.26, -r * 0.55), p + Vector2(r * 0.26, -r * 0.55), col, _stroke(2.6))

func _draw_icon_parry(p: Vector2, r: float) -> void:
	var col := GOLD
	draw_polyline(PackedVector2Array([
		p + Vector2(-r * 0.5, -r * 0.35), p + Vector2(0, -r * 0.6),
		p + Vector2(r * 0.5, -r * 0.35), p + Vector2(r * 0.35, r * 0.35),
		p + Vector2(0, r * 0.6), p + Vector2(-r * 0.35, r * 0.35),
		p + Vector2(-r * 0.5, -r * 0.35)]), col, _stroke(2.6), true)

func _draw_icon_dodge(p: Vector2, r: float) -> void:
	var col := GOLD
	draw_arc(p + Vector2(r * 0.1, 0), r * 0.42, PI * 0.55, PI * 1.55, 20, col, _stroke(2.6), true)
	draw_polyline(PackedVector2Array([
		p + Vector2(-r * 0.5, -r * 0.28), p + Vector2(-r * 0.18, 0.0),
		p + Vector2(-r * 0.5, r * 0.28)]), col, _stroke(2.6), true)
