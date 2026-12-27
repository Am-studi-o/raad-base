extends Node
class_name HealthSystem

## Health for the player and for the enemies. A 'hit reporting node' (the player root, the enemy
## root) emits a damage signal that carries the attacking EquipmentResource; this node subtracts
## that resource's `power` from the current health and reports the change.
##
## It can also own a small floating bar (the enemy's bar above its head): it shows the bar while
## it is asked to (the enemy asks while the hero is in range) and for a moment after every hit.

@export var total_health : int = CombatConfig.DEFAULT_MAX_HEALTH
@export var hit_reporting_node : Node
@export var damage_signal : String = "damage_taken"

@export var heal_reporting_node : Node
@export var heal_signal : String = "health_received"

@export var health_bar_control : Node
@export var show_time : float = 2.0
## The reporting node's origin is at its feet, so the bar needs a head height or it draws on the
## floor in front of the body.
@export var bar_height : float = CombatConfig.ENEMY_BAR_HEIGHT

var current_health : int = 0
var show_timer : Timer
## 0 = auto (the bar shows for a moment after a hit), 1 = forced on, -1 = forced off. The enemy
## drives this every frame from its distance to the hero, and a forced off must beat the post-hit
## timer, otherwise the bar keeps reappearing over a body that is out of range.
var _bar_mode := 0
## Offset from the node origin to the middle of the meshes, measured once and kept.
var _centre_offset := Vector3.INF
## One bar for the whole fight: every enemy reports its distance and the closest one wins, so two
## bars never overlap each other or the touch column.
static var _dists := {}
var _last_ok := false
var _bar_diag := false
var _dead := false

signal health_updated(new_health)
signal died

func _ready() -> void:
	current_health = total_health
	if not _bar_diag and "--bardiag" in OS.get_cmdline_user_args():
		_bar_diag = true
	if not _bar_diag and OS.has_feature("web"):
		_bar_diag = String(JavaScriptBridge.eval("window.location.search", true)).contains("bardiag=1")
	if hit_reporting_node:
		if hit_reporting_node.has_signal(damage_signal):
			hit_reporting_node.connect(damage_signal, _on_damage_signal)

	if heal_reporting_node:
		if heal_reporting_node.has_signal(heal_signal):
			heal_reporting_node.connect(heal_signal, _on_health_signal)

	if health_bar_control:
		_style_bar()
		health_bar_control.hide()
		show_timer = Timer.new()
		show_timer.one_shot = true
		show_timer.wait_time = show_time
		show_timer.timeout.connect(_on_show_timer_timeout)
		add_child(show_timer)

func _physics_process(_delta: float) -> void:
	if health_bar_control == null:
		return
	if _bar_mode == 1:
		## A bar can outlive the body it belongs to: the Control keeps the last position it was
		## given and draws a red stripe over a wall with nothing under it. A dead or freed host
		## has no bar, whatever the mode says.
		if hit_reporting_node == null or not is_instance_valid(hit_reporting_node) or current_health <= 0.0:
			health_bar_control.hide()
			return
		if _place_bar():
			health_bar_control.show()
		else:
			health_bar_control.hide()
	elif _bar_mode == -1:
		health_bar_control.hide()
	elif show_timer != null and show_timer.time_left > 0.0:
		if _place_bar():
			health_bar_control.show()
		else:
			health_bar_control.hide()
	else:
		health_bar_control.hide()

func _on_damage_signal(_by_what) -> void:
	take_damage(_power_of(_by_what))

func _on_health_signal(_by_what) -> void:
	heal(_power_of(_by_what))

## Only an EquipmentResource or a thrown/drunk ItemObject carries a number; anything else counts as
## zero rather than reading a property off an unknown object. Without the ItemObject case a potion's
## heal arrived as 0 and was thrown away - the drink was consumed and gave nothing back.
func _power_of(_by_what) -> int:
	if _by_what is EquipmentResource:
		return (_by_what as EquipmentResource).power
	if _by_what is ItemObject:
		return (_by_what as ItemObject).power
	return 0

## Direct damage entry point, for anything that already knows the number (no attack resource).
func take_damage(amount: int) -> void:
	print("[HIT] t=%d damage APPLIED %d to %s hp=%d->%d" % [Time.get_ticks_msec(), amount, owner.name if owner != null else "?", current_health, maxi(0, current_health - amount)])
	if _dead or amount <= 0:
		return
	current_health = maxi(current_health - amount, 0)
	if health_bar_control and show_timer:
		show_timer.start()
	health_updated.emit(current_health)
	if current_health <= 0:
		_dead = true
		died.emit()

func heal(amount: int) -> void:
	if _dead or amount <= 0:
		return
	if health_bar_control and show_timer:
		show_timer.start()
	current_health = mini(current_health + amount, total_health)
	health_updated.emit(current_health)

func is_dead() -> bool:
	return _dead or current_health <= 0

## 0..1, for HUD and for tests.
func fraction() -> float:
	if total_health <= 0:
		return 0.0
	return clampf(float(current_health) / float(total_health), 0.0, 1.0)

## The enemy asks for this while the hero is in range: the bar stays up for as long as the flag is
## on, and drops back to the "show after a hit" behaviour when it goes off.
func set_bar_visible(on: bool) -> void:
	_bar_mode = 1 if on else -1
	if health_bar_control == null:
		return
	if on and _place_bar():
		health_bar_control.show()
	else:
		health_bar_control.hide()

func reset() -> void:
	_dead = false
	current_health = total_health
	health_updated.emit(current_health)

## Returns true only when the bar was actually placed on a live host in front of the lens. A bar
## that could not be placed must not be shown at all: the Control keeps whatever position it was
## last given, so showing it blind drew a red stripe across the middle of the screen with nothing
## under it.
func _place_bar() -> bool:
	if _bar_diag and (health_bar_control == null or hit_reporting_node == null):
		print("[BARWHY] control=", health_bar_control, " host=", hit_reporting_node)
	if health_bar_control == null or hit_reporting_node == null:
		return false
	if not is_instance_valid(hit_reporting_node) or current_health <= 0.0:
		health_bar_control.hide()
		return false
	var host := hit_reporting_node as Node3D
	if host == null:
		health_bar_control.hide()
		return false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		health_bar_control.hide()
		return false
	## The bar is centred on the body's visual centre, not on the node origin: the crow's origin sits
	## about a third of a metre off the middle of the mesh, which slid the bar 20 px left of the head.
	## Measured once: walking the mesh tree and its bounding boxes every frame for every enemy is a
	## cost the frame cannot pay, and the offset never changes.
	if _centre_offset == Vector3.INF:
		_centre_offset = _visual_centre(host) - host.global_position
	var world := host.global_position + Vector3(_centre_offset.x, bar_height, _centre_offset.z)
	## A bar belongs over a body the player can see. Behind the lens, or behind a stall, it reads as
	## a red stripe floating across the touch buttons with nothing under it.
	if cam.is_position_behind(world):
		if _bar_diag:
			print("[BARWHY] behind lens world=", world, " cam=", cam.global_position, " cam_basis_z=", cam.global_transform.basis.z)
		health_bar_control.hide()
		return false
	var space := host.get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, world)
		q.collide_with_areas = false
		var excl : Array[RID] = []
		if host is CollisionObject3D:
			excl.append((host as CollisionObject3D).get_rid())
		## The third-person camera sits behind the hero, so the hero's own body lies on the ray to
		## every enemy in front of him and every bar read as "occluded". He is the one looking, not
		## something in the way, so he never blocks a bar.
		for p in get_tree().get_nodes_in_group("player"):
			if p is CollisionObject3D:
				excl.append((p as CollisionObject3D).get_rid())
		q.exclude = excl
		var blocked := space.intersect_ray(q)
		## Temporary diagnosis, on only when the page asks for it with ?bardiag=1: who owns this
		## bar, where it and its host sit, and what the occlusion ray actually hit.
		if _bar_diag:
			print("[BARDIAG] host=%s host_pos=%s bar_world=%s cam=%s dist=%.1f ray=%s" % [
				str(host.name), str(host.global_position), str(world), str(cam.global_position),
				cam.global_position.distance_to(world),
				("clear" if blocked.is_empty() else "hit " + str(blocked.collider.name) + " at " + str(blocked.position))])
		if not blocked.is_empty():
			health_bar_control.hide()
			return false
	var screenspace := cam.unproject_position(world)
	var vp := get_viewport().get_visible_rect().size
	## An enemy off the side of the frame has no bar: clamping it to the edge drew half a stripe
	## with nothing under it, which reads as a glitch rather than as a warning.
	if screenspace.x < 0.0 or screenspace.x > vp.x:
		health_bar_control.hide()
		return false
	## The right-hand column is the touch buttons: it starts at about 79% of the width (308 px of
	## 390), and the bar must stop 12 px short of it, plus its own half width. The top strip is the
	## hero's own bar, so a bar that would land on it is not drawn at all.
	var right_edge_limit: float = vp.x * 0.79 - 12.0
	if screenspace.y < 56.0 or screenspace.y > vp.y * 0.82:
		health_bar_control.hide()
		return false
	screenspace.x = clampf(screenspace.x, 56.0, right_edge_limit - 52.0)
	health_bar_control.position = screenspace
	return true

func _on_show_timer_timeout() -> void:
	if _bar_mode == 1:
		return
	if health_bar_control:
		health_bar_control.hide()


## True for the one enemy closest to the hero. Called every physics frame by every enemy, whether
## or not it is in range, so the nearest one always wins.
func claim_bar(distance: float) -> bool:
	## ?pause=1 stops the physics loop, so the arbitration would freeze on a stale answer and the bar
	## would disappear from the frozen frame. Hold whatever the last live frame decided.
	if get_tree().paused:
		return _last_ok
	var now := Time.get_ticks_msec()
	_dists[get_instance_id()] = [distance, now]
	var best := INF
	for k in _dists.keys():
		var entry: Array = _dists[k]
		if now - int(entry[1]) > 1500:
			_dists.erase(k)
			continue
		best = minf(best, float(entry[0]))
	_last_ok = distance <= best
	return _last_ok


## The bar had no frame at all, so at night it read as a loose red line lying on the cobbles. A 20%
## black backing four pixels wider than the bar on every side, a one-pixel #2a0a08 border and a
## little more height make it read as a bar over a head.
func _style_bar() -> void:
	var bar := health_bar_control.get_node_or_null("HealthBarTexture") as TextureProgressBar
	if bar == null:
		return
	bar.offset_top = 0.0
	bar.offset_bottom = 10.0
	if health_bar_control.get_node_or_null("BarBacking") != null:
		return
	var backing := Panel.new()
	backing.name = "BarBacking"
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backing.show_behind_parent = true
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.2)
	sb.border_color = Color(0.541, 0.165, 0.133, 1.0)
	sb.set_border_width_all(1)
	backing.add_theme_stylebox_override("panel", sb)
	backing.anchor_left = 0.5
	backing.anchor_right = 0.5
	backing.anchor_top = 0.0
	backing.anchor_bottom = 0.0
	backing.offset_left = -52.0
	backing.offset_right = 52.0
	backing.offset_top = -4.0
	backing.offset_bottom = 14.0
	health_bar_control.add_child(backing)
	health_bar_control.move_child(backing, 0)


## Where the body actually is on screen: the average of the mesh bounding-box centres. Falls back to
## the node origin when the model carries no meshes yet.
func _visual_centre(host: Node3D) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for node in host.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		sum += mi.global_transform * mi.get_aabb().get_center()
		n += 1
	if n == 0:
		return host.global_position
	return sum / float(n)
