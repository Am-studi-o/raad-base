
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
signal target_cleared

var current_cam_buffer = true


func _ready():
	# Everything solid except the player (layer 2) and targets (layer 3): the arm must
	# collide with houses, crates and props, but never with the body it is following.
	collision_mask = 0
	if follow_target is CollisionObject3D:
		add_excluded_object(follow_target.get_rid())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			
	if follow_target.has_signal("strafe_toggled"): ## to avoid hard coding using a SignalSwitch
		follow_target.strafe_toggled.connect(_on_strafe_toggled)
	if follow_target.has_method("_on_target_cleared"):
		target_cleared.connect(follow_target._on_target_cleared)
	#
	if optional_targeting_system:
		optional_targeting_system.target_found.connect(_on_target_found)
		
	if camera_3d:
		camera_3d.current = true
	
	target_cleared.connect(_on_target_cleared)
	
func _input(event):
	mouse_control(event)
	
func _physics_process(_delta):
	joystick_control() # run in physics processr ather than event for smoother action
	_follow_target(follow_target)
	_avoid_geometry()
	_lookat_target()
	_detect_camera_change()

## Pull the spring arm in when something solid sits between the pivot and the camera.
## Works against any collider on the world/interactable layers, including level
## geometry that the SpringArm's own shape cast can miss (thin meshes, fast motion).
func _avoid_geometry():
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var pivot := global_position
	var back := global_transform.basis.z
	var want : float = max(spring_length, default_spring)
	var params := PhysicsRayQueryParameters3D.create(pivot, pivot + back * (want + 0.35))
	params.collision_mask = 0xFFFFFFF9   # every solid body except player and targets
	params.exclude = []
	if follow_target is CollisionObject3D:
		params.exclude.append(follow_target.get_rid())
	var hit := space.intersect_ray(params)
	var target_len : float = default_spring
	if hit:
		var d : float = pivot.distance_to(hit["position"]) - 0.5
		target_len = clamp(d, 1.2, default_spring)
	spring_length = lerp(spring_length, target_len, 0.6)
	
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
		var lerp_to_position = lerp(global_position, target_position,.07)
		global_position = lerp_to_position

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
			
	## Guard deliberately does NOT move the camera. The old aim-spring zoom pulled the
	## camera so close that the hero left the frame on phones, which made the parry
	## impossible to time. Keep the framing constant so the pose stays visible.

func _on_target_cleared():
	look_target = null
