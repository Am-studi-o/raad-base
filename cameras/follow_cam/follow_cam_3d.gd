
extends SpringArm3D
class_name FollowCam

## Will follow the global_position of the follow_target and rotate based on 
## mouse or joystick input. If an optional targeting system is added and
## "targeting == true", this node will constantly look at a "look_target", 
## ignoring mouse movement.

## By toggling targeting to false, the camera will return to normal control.

## If the player is guarding, the spring arm lerps to a shorter aim length.
## when not guarding it lerps back to default position.

## The camera by default is has it's H Offset property set to move it over the
## right shoulder. Adjust offset there, not here so that the spring arm/camera
## don't clip through walls.


@export_range(1,50,1) var mouse_sensitivity = 15.0
@export_range(1,50,1) var joystick_sensitivity = 15.0

var targeting = false
signal targeting_changed
@export var camera_3d : Camera3D 
@export var follow_target : Node3D
@onready var default_spring :float = spring_length

## if no target is set, this node will attempt to find a CharacterBody3D to follow
var look_target : Node3D 
@onready var vertical_offset = global_position.y
@export var optional_targeting_system : Node

@export var aim_spring_length :float = .7
## Portrait-only shoulder offset, in metres at the camera. Calibrated so the front enemy's whole
## body clears the touch button column.
@export var portrait_h_offset :float = 0.25
signal target_cleared

var current_cam_buffer = true
var _portrait := false
var _cam_log_frames := 0
## Pointer lock is a native-desktop convenience only. In a browser it is refused unless it is
## asked for from a real user gesture, and phones cannot do it at all: requesting it in _ready()
## is what produced "NotAllowedError: A user gesture is required to request Pointer Lock".
## The web build looks with the touch overlay / mouse motion and never asks for it.
var _capture_on_click := false
## False until the camera has been placed at its final height once; see _follow_target().
var _settled := false
var _settle_frames := 0


## PORTRAIT: on a phone-shaped viewport the arm is shorter than the hero is tall and the frame
## crops him, so use fixed, generous values there instead of anything derived from the level.
## Landscape keeps the level's own framing.
func _apply_framing() -> void:
	var vp_size = get_viewport().get_visible_rect().size
	var aspect = vp_size.x / max(vp_size.y, 1.0)
	_portrait = aspect < 1.0
	if _portrait:
		## The camera sits at min(spring, hit) and hit measures 2.00 m in the village, so the
		## distance has to come in under that: 1.15 m puts the hero at roughly 37% of the frame.
		spring_length = 3.8
		vertical_offset = 1.7
		if camera_3d:
			## 72 keeps the hero around 40% of the frame without pushing the arm closer.
			camera_3d.fov = 72.0
			## The shoulder offset is not a desktop luxury: with the hero dead centre the front
			## enemy's only clear spot in the world lands behind the touch buttons. Moving the
			## frame left by the shoulder puts him in open screen instead.
			camera_3d.h_offset = portrait_h_offset
	print("[CAM] vp=%s aspect=%.2f spring=%.2f arm=%.2f h_off=%.2f v_off=%.2f fov=%.1f" % [str(vp_size), aspect, spring_length, _arm_length, camera_3d.h_offset if camera_3d else -1.0, vertical_offset, camera_3d.fov if camera_3d else -1.0])

func _ready():
	## The arm collides with the world again: with no collision the camera walked straight through
	## a house and the screen became a flat white wall. It stays a ray (no shape) so street props
	## and cobbles cannot shrink it to a few centimetres, and the hero is excluded or the ray would
	## stop on the body it starts inside.
	collision_mask = 1
	shape = null
	margin = 0.2
	if follow_target is CollisionObject3D:
		exclude_body((follow_target as CollisionObject3D).get_rid())
	## Placement is this script's job now (see _place_camera): stop the arm doing it too.
	set_physics_process_internal(false)
	## Never request pointer lock here: this runs before any user gesture, which the browser
	## refuses with NotAllowedError. A mouse-only device gets it on its first click instead.
	_capture_on_click = not OS.has_feature("web") and not DisplayServer.is_touchscreen_available()
			
	if follow_target.has_signal("strafe_toggled"): ## to avoid hard coding using a SignalSwitch
		follow_target.strafe_toggled.connect(_on_strafe_toggled)
	if follow_target.has_method("_on_target_cleared"):
		target_cleared.connect(follow_target._on_target_cleared)
	#
	if optional_targeting_system:
		optional_targeting_system.target_found.connect(_on_target_found)
		
	if camera_3d:
		camera_3d.current = true

	## Framing is recomputed whenever the viewport changes shape, so a phone that starts in
	## portrait and a desktop that is resized both get the values that fit.
	get_viewport().size_changed.connect(_apply_framing)
	_apply_framing()

	
	target_cleared.connect(_on_target_cleared)
	
func _input(event):
	if _capture_on_click and event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	mouse_control(event)
	
## Bodies the arm must ignore: the hero (the ray starts inside him) and every enemy (they live on
## collision layer 1, so one standing behind the hero would pull the camera into his back).
var _arm_excluded: Array[RID] = []
var _place_log := 0
## The arm length this script placed the camera at, so the framing maths below uses a real number
## even though the arm's own internal process is off.
var _arm_length : float = 2.0


func exclude_body(rid: RID) -> void:
	_arm_excluded.append(rid)


## The floor the arm may not go under. A corner can still pull the ray in to nothing, and a camera
## sitting inside masonry is worse than one clipping a little: keep a body's length of arm.
@export var min_arm_length : float = 2.5
## How far inside the village walls the lens is allowed to sit.
@export var map_margin : float = 1.5


## The arm places its own child inside its internal process. Anything written afterwards in the same
## frame is overwritten by it, and anything written before it is overwritten too: measured with the
## floor at 5.0 m the camera still sat at the hit length, so neither _process nor _notification can
## enforce a floor. The arm keeps its ray and its properties; this script does the placement.
## A creature taller than `big_enemy_height` within `big_enemy_range` gets its own framing: the arm
## eases out and up so the whole body fits. At the default 2.5 m arm a 3.78 m troll filled the frame
## with its legs and its head sat above the top edge, which made a real fight unreadable.
@export var big_enemy_height : float = 2.5
@export var big_enemy_range : float = 16.0
@export var big_arm_extra : float = 3.4
@export var big_rise : float = 1.3
var _big_mix : float = 0.0
var _base_spring : float = -1.0
var _base_vertical : float = -1.0
var _big_log : int = 0


func _big_enemy_framing(delta: float) -> void:
	if _base_spring < 0.0:
		_base_spring = spring_length
		_base_vertical = vertical_offset
	if follow_target == null or not is_inside_tree():
		return
	var want := 0.0
	for n in get_tree().get_nodes_in_group("targets"):
		var b := n as Node3D
		if b == null or not is_instance_valid(b):
			continue
		if b.get("dead") == true:
			continue
		if b.global_position.distance_to(follow_target.global_position) > big_enemy_range:
			continue
		var h : float = 1.8
		var bh = b.get("body_height")
		if bh != null:
			h = float(bh)
		if h >= big_enemy_height:
			want = 1.0
			break
	_big_mix = move_toward(_big_mix, want, delta * 1.5)
	spring_length = _base_spring + big_arm_extra * _big_mix
	vertical_offset = _base_vertical + big_rise * _big_mix
	if want > 0.0 and _big_log < 2:
		_big_log += 1
		print("[CAM] big enemy framing on: spring=%.2f rise=%.2f" % [spring_length, vertical_offset])


func _place_camera() -> void:
	if camera_3d == null:
		return
	var length: float = spring_length
	if collision_mask != 0 and is_inside_tree():
		var space := get_world_3d().direct_space_state
		if space != null:
			var from: Vector3 = global_position
			var to: Vector3 = from + global_transform.basis.z * spring_length
			var q := PhysicsRayQueryParameters3D.create(from, to)
			q.collision_mask = collision_mask
			q.exclude = _arm_excluded
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				length = from.distance_to(hit.position) - margin
	_arm_length = clampf(length, min_arm_length, spring_length)
	camera_3d.position = Vector3(0.0, 0.0, _arm_length)
	## The arm length alone cannot keep the camera inside the world: at the village wall the hero
	## stands a metre from the edge and any arm at all puts the lens outside, where there is no
	## geometry and the screen becomes a flat void. Clamp the lens itself, a margin inside the wall.
	var wp: Vector3 = camera_3d.global_position
	wp.x = clampf(wp.x, RaadSpec.MAP_MIN.x + map_margin, RaadSpec.MAP_MAX.x - map_margin)
	wp.z = clampf(wp.z, RaadSpec.MAP_MIN.y + map_margin, RaadSpec.MAP_MAX.y - map_margin)
	camera_3d.global_position = wp
	if _place_log < 2:
		_place_log += 1
		print("[CAM] place length=%.2f min=%.2f spring=%.2f z=%.2f" % [length, min_arm_length, spring_length, camera_3d.position.z])


func _physics_process(_delta):
	_big_enemy_framing(_delta)
	joystick_control() # run in physics processr ather than event for smoother action
	_follow_target(follow_target)
	_lookat_target()
	_detect_camera_change()
	_place_camera()
	
## Normal free camera control
func mouse_control(_event):

	if _event is InputEventMouseMotion:
		var new_rotation = rotation.x - _event.relative.y / 10000 * mouse_sensitivity
		rotation.y -= _event.relative.x /  10000 * mouse_sensitivity

		var clamped_rotation = clamp(new_rotation, -.8, 0.8) #rotation clamp
		rotation.x = clamped_rotation
		_lookat_target()
		return

func joystick_control(): # For controlling freecam rotation on gamepad

		#if Input.get_vector("look_left","look_right","look_up","look_down"):
	# Calculate the target rotation
	var joy_input = Input.get_vector("look_left","look_right","look_up","look_down")
	var temporary_rotation = rotation.x + joy_input.y / 400 * joystick_sensitivity
	rotation.y -= joy_input.x / 300 * joystick_sensitivity
	
	var clamped_rotation = clamp(temporary_rotation, -.8, .8)
	rotation.x = clamped_rotation
	_lookat_target()

func _detect_camera_change():
	if camera_3d != get_viewport().get_camera_3d() \
	&& current_cam_buffer:
		current_cam_buffer = false
	elif camera_3d == get_viewport().get_camera_3d() \
	&& current_cam_buffer == false:
		global_rotation.y = follow_target.global_rotation.y + PI
		current_cam_buffer = true
	
func _follow_target(new_target):
	if new_target:
		var target_position = new_target.global_position
		target_position.y += vertical_offset
		## Snap on every axis until the camera has settled once. Easing Y in from the spawn height
		## meant the first frame a player saw depended on how many frames had run: two loads of the
		## same build gave two different framings, which makes any A/B comparison by pixel worthless.
		if not _settled:
			global_position = target_position
			_settle_frames += 1
			if _settle_frames >= 2:
				_settled = true
		else:
			global_position.x = target_position.x
			global_position.z = target_position.z
			global_position.y = lerp(global_position.y, target_position.y, .2)
		## The shoulder offset is a lateral shift in metres: at 0.6 m of arm it swings
		## the hero right out of a phone frame, so scale it with the usable arm length.
		if camera_3d:
			## A portrait viewport is narrower than the arm is long, so the same lateral
			## shift pushes the hero past the left edge. Fade the offset out as the
			## viewport gets taller than it is wide; landscape keeps the full offset.
			var vp_size = get_viewport().get_visible_rect().size
			var aspect = vp_size.x / max(vp_size.y, 1.0)
			## Portrait: centre the hero instead of shifting him to the left third.
			_cam_log_frames += 1
			if _cam_log_frames % 120 == 0:
				print("[CAM] dist=%.2f spring=%.2f arm=%.2f fov=%.1f" % [camera_3d.global_position.distance_to(new_target.global_position), spring_length, _arm_length, camera_3d.fov])
			camera_3d.h_offset = portrait_h_offset if _portrait else 0.6 * clamp(_arm_length / 2.0, 0.0, 1.0) * min(1.0, aspect)

#### STRAFE / TARGET CAM LOGIC ####
## this section ties heavily into using an optional targeting system node.

func _on_strafe_toggled(_toggle):
	targeting = _toggle
	targeting_changed.emit(targeting)
	if targeting == false:
		target_cleared.emit()
	
func _on_target_found(new_target):
	if new_target:
		look_target = new_target
		
func _lookat_target():
	if look_target: # needed to make sure you don't try to target a freed node.
		#if look_target.is_queued_for_deletion():
		if !look_target.is_in_group("targets"):
			target_cleared.emit()
			
	if targeting: # otherwise track the target
		if look_target: 
			var vertical_look_offset = Vector3(0,1,0) ## to not look at the target's feet.
			look_at(look_target.global_position + vertical_look_offset ,Vector3.UP)
			
	## Guard deliberately does NOT move the camera. The old aim-spring zoom pulled the camera in
	## so far that the hero left the frame on phones, which made the parry impossible to time.
	## Keep the framing constant so the pose stays visible. (Only this hunk is taken from the
	## camera commit: the raycast pull-in is not applied.)

func _on_target_cleared():
	look_target = null
