extends CharacterBody3D

## The clip library addresses bones as %GeneralSkeleton:<Bone>. Godot's importer names the hero's
## skeleton node "Skeleton3D", so every track misses silently and the hero stands at rest. Rename
## it before any child's _ready runs, and hide the glb's own weapon/shield attachment nodes so the
## scene's sword and shield are the only ones drawn.
func _bind_hero_rig() -> void:
	for n in find_children("*", "Skeleton3D", true, false):
		var sk := n as Skeleton3D
		_skel = sk
		if sk.name != "GeneralSkeleton":
			sk.name = "GeneralSkeleton"
		sk.unique_name_in_owner = true
		_setup_foot_ik(sk)
		for hand_name in ["RightHand", "LeftHand"]:
			var hand := sk.find_child(hand_name, true, false)
			if hand == null:
				continue
			for extra in hand.get_children():
				if extra.name in ["Weapon", "Shield"]:
					(extra as Node3D).visible = false
		break

func _enter_tree() -> void:
	_bind_hero_rig()

@onready var sensor_cast : ShapeCast3D
@export var animation_tree : AnimationTree
@onready var anim_length = .5 # updates as new animnations start
signal event_finished
## default/1st camera is a follow cam.
@onready var current_camera = get_viewport().get_camera_3d()

## Aids strafe rotation when alternating between cameras. I found it best to keep
## track of whatever the starting camera was, rather than update it if camera's change.
@onready var orientation_target = current_camera

## Interactables that update based on entering a Ladder Area or, the sensor_cast
## colliding with an interactable.
@onready var interactable : Node3D
@onready var ladder
signal climb_started
signal interact_started(interact_type)

## A generic EquipmentSystem class, used to manage moving Weapons 
## between a hand and sheathed location as well as activating collision hitbox 
## monitoring and reporting hits have happened. Very handy.
@export var weapon_system : EquipmentSystem

## A helper variable, tracks the current weapon type for easier referencing from
## the animation_tree and anywhere else that may want to know what weapon type is held.
var weapon_type :String = "SLASH"
signal weapon_change_started ## to start the animation
signal weapon_change_ended(weapon_type:String) ## informing the change is complete
signal attack_started ## to start the animation


## A helper variable for keyboard events across 2 key inputs "shift+ attack", etc.
## there may be a better way to capture combo key presses across multiple device types,
## but this worked for me in a pinch.
var secondary_action

## Gadgets and guarding equipment system that manages moving nodes from the 
## off-hand, to their hip location, the same EquipmentSystem as the weapon system.
@export var gadget_system : EquipmentSystem
## A helper variable, tracks the current gadget type for easier referencing from
## the AnimationStateTree or anywhere else that may need to know what gadget type is held.
var gadget_type :String = "SHIELD"
signal gadget_change_started ## to start the animation
signal gadget_change_ended(gadget_type:String) ## to end the animation
signal gadget_started ## when the gadget attack starts


## When guarding this substate is true. Drives animation and hitbox logic for blocking.
## The first moments of guarding, the parry window is active, allowing to parry()
## attacks and avoid damage


## Turns on when the perfect parry window is active, making regular blocks turn into parries.
@onready var parry_active = false
## How brief the perfect parry window is in seconds.
@export var parry_window = .3
## Floor for the post-hit cooldown: even if no new clip was measured, a hero cannot be hit twice in
## the same instant.
const MIN_HURT_LOCK := 0.35
signal parry_started
signal block_started

## The HealthSystem node that will take in information about damage and healing received.
@export var health_system : HealthSystem

## Stamina, because the HUD has a bar for it and a bar that never moves is a lie. Dodging and
## swinging both spend it; it comes back on its own a moment after the last spend, and never while
## the player is mid-dodge.
signal stamina_changed(current: float, maximum: float)
@export var stamina_max : float = 100.0
@export var stamina_regen_per_second : float = 24.0
@export var stamina_regen_delay : float = 1.0
@export var stamina_cost_attack : float = 18.0
@export var stamina_cost_dodge : float = 26.0
var stamina : float = 100.0
var _stamina_hold : float = 0.0
@onready var hurt_cool_down = Timer.new() # while running, player can't be hurt
signal hurt_started # to start the animation
signal damage_taken(by_what:EquipmentObject) # to indicate the damage value
signal health_received(by_what:ItemObject)
signal death_started
var is_dead :bool = false

@export var inventory_system : InventorySystem
var current_item : ItemResource
signal item_change_started
signal item_change_ended(current_item:ItemObject)
signal use_item_started
signal item_used

# Jump and Gravity
var gravity = ProjectSettings.get_setting("physics/3d/default_gravity")
@export var jump_velocity = 4.5
@onready var last_altitude = global_position
@export var hard_landing_height :float = 4 # how far they can fall before 'hard landing'
signal landed_fall(hard_or_soft:String)
signal jump_started

## Dodge and Sprint Mechanics.
@onready var sprint_timer :Timer = Timer.new()
signal dodge_started
signal sprint_started

# Movement Mechanics
var input_dir : Vector2
## Measured stride correction. It used to be 0.76, which cut the root track of the Mixamo clips
## because that track overshot their real stride by a quarter. The CMU mocap clips carry no root
## track at all - their travel is baked out and the body is moved at the clip's own speed - so the
## correction is 1.0 and the measured clip speeds below are what set the pace.
## Measured by tools_cmu_retarget.gd: the walk covers 1.42 m in its 1.100 s cycle (1.283 m/s), the
## run 2.73 m in 0.733 s (3.679 m/s). At these values the clips play at rate 1.00, which is the
## setting the planted foot stays still at.
const LOCOMOTION_STRIDE_SCALE :float = 1.0
const LOCOMOTION_CLIP_SPEED :float = 1.283
## Sprint plays the same run clip, so it carries the run's measured speed rather than the old 3.0.
const SPRINT_CLIP_SPEED :float = 3.679
const LOCOMOTION_CLIP_RATE :float = 1.7
## The imported walk swings both arms out in front and lifts the pauldrons, which reads as dancing
## rather than as walking. AnimArmFix damps the arm tracks on the clips themselves.
const AnimArmFix := preload("res://player/anim_arm_fix.gd")
@export var default_speed = 4.0
## Set by the capture harness (--demo=speed,clip,seconds,prefix,dir); 0 disables it.
var demo_speed :float = 0.0
var demo_dir :Vector3 = Vector3.ZERO
## Has the hero actually travelled since the level loaded? Creatures that the level drops on top of
## him hold their spawn grace until he touches the controls, so a player who is still reading the
## screen cannot be killed by something that spawned on his head.
var hero_moved : bool = false
var _hero_start : Vector3 = Vector3.ZERO
var _hero_start_known : bool = false
@onready var speed = default_speed


# Strafing
var strafing :bool = false # substate
@onready var strafe_cross_product = 0.0
@onready var move_dot_product = 0.0
signal strafe_toggled(toggle:bool)

# Laddering
signal ladder_started(top_or_bottom:String)
signal ladder_finished(top_or_bottom:String)

# State management
enum state {FREE,STATIC,CLIMB}

@onready var busy : bool = false # substate: to prevent input spamming
@onready var guarding = false # substate
@onready var sprinting : bool = false # substate
@onready var dodging : bool = false # substate
@onready var slowed : bool = false # substate:  force a slower walking speed

@onready var current_state = state.STATIC : set = change_state
signal changed_state(new_state: state)

func _ready():
	process_priority = 100
	## Arm correction for the locomotion clips: the authored walk holds the arms out in front and
	## lifts the pauldrons, which reads as dancing. Applied once, on the clips themselves, so every
	## state that plays them gets the corrected curves.
	var _ap_fix := get_node_or_null("knight_manny/AnimationPlayer") as AnimationPlayer
	if _ap_fix != null:
		## Every forward locomotion clip, not just walk and run: the comparison video shows all seven,
		## and an uncorrected one next to a corrected one would not be a fair comparison.
		var _fixed := AnimArmFix.apply(_ap_fix, ["walk", "run", "sprint", "MeleeLib/HeavyWalking",
			"MeleeLib/LightWalking", "MeleeLib/HeavyRunning", "MeleeLib/LightRunning"])
		print("[ARMFIX] arm tracks corrected=", _fixed, " on walk and run")
		## The shoulder plates ride the clavicle bones; in the attack that bone turns 60 degrees and
		## the plate swings clear of the arm. Keeping 35 % of the clavicle swing keeps the plate on
		## the shoulder through the swing.
		var _sh := AnimArmFix.damp_shoulders(_ap_fix, ["attack_combo", "attack_slash", "attack_overhead", "attack_thrust", "attack_heavy", "attack_combo_2"], 0.35)
		print("[ARMFIX] clavicle swing damped on ", _sh, " shoulder tracks in the attack clips")

	## Corners: the movement here is root motion, so a body pressed into an inner corner has its
	## slide cancelled by the second wall and stands still while the player pushes. Sliding starts
	## at almost any contact angle, more slides are allowed per move, and a slightly larger safe
	## margin stops the capsule catching on the seam between two wall colliders.
	wall_min_slide_angle = deg_to_rad(1.0)
	max_slides = 8
	safe_margin = 0.01
	if animation_tree:
		animation_tree.animation_measured.connect(_on_animation_measured)
		
	if weapon_system:
		weapon_system.equipment_changed.connect(_on_weapon_equipment_changed)
		_on_weapon_equipment_changed(weapon_system.current_equipment)
		
	if gadget_system:
		gadget_system.equipment_changed.connect(_on_gadget_equipment_changed)
		_on_gadget_equipment_changed(gadget_system.current_equipment)
	
	if inventory_system:
		inventory_system.item_used.connect(_on_inventory_item_used)
			
	if health_system:
		health_system.died.connect(death)
		
	climb_started.connect(_on_climb_started)
		
	add_child(sprint_timer)
	sprint_timer.one_shot = true
	
	hurt_cool_down.one_shot = true
	hurt_cool_down.wait_time = .5
	add_child(hurt_cool_down)

	## The unlock waits for the first clip to be measured, but it must not wait forever: if that
	## signal is ever missed again the hero stays STATIC and no input action reaches the game at all.
	## A bounded wait costs at most one second at spawn and turns a silent dead build into a slow
	## start.
	if animation_tree:
		var waited := 0.0
		while waited < 1.0 and anim_length <= 0.5001:
			await get_tree().process_frame
			waited += get_process_delta_time()
	await get_tree().create_timer(anim_length).timeout
	current_state = state.FREE
	
	weapon_change_ended.emit(weapon_type)
	
## Makes variable changes for each state, primiarily used for updating movement speeds
func change_state(new_state):
	current_state = new_state
	changed_state.emit(current_state)
	
	match current_state:
		state.FREE:
			speed = default_speed

		state.STATIC:
			speed = 0.0
			velocity = Vector3.ZERO
	
	if current_state == state.CLIMB:
		system_visible(weapon_system,false)
		system_visible(gadget_system,false)
	else:
		system_visible(weapon_system,true)
		system_visible(gadget_system,true)
			
func _physics_process(_delta):
	match current_state:
		state.FREE:
			rotate_player()
			
		state.CLIMB:
			set_root_climb(_delta)
			
	set_root_move(_delta)
	move_and_slide()
	if not _hero_start_known:
		_hero_start = global_position
		_hero_start_known = true
	elif not hero_moved and global_position.distance_to(_hero_start) > 0.5:
		hero_moved = true
	## The map corner is where two wall boxes meet: a capsule pushed into that wedge has its slide
	## cancelled on both axes and stands still while the player pushes. Keep the body half a metre
	## inside the walls so the wedge is never reachable.
	global_position.x = clampf(global_position.x, RaadSpec.MAP_MIN.x + 0.5, RaadSpec.MAP_MAX.x - 0.5)
	global_position.z = clampf(global_position.z, RaadSpec.MAP_MIN.y + 0.5, RaadSpec.MAP_MAX.y - 0.5)
	apply_gravity(_delta)
	fall_check()
	
func _input(_event:InputEvent):
		# Update current orientation to camera when nothing pressed
	if !Input.is_anything_pressed():
		current_camera = get_viewport().get_camera_3d()
	
	if _event.is_action_pressed("ui_cancel"):
		get_tree().quit()
		
	## strafe toggle on/off
	if _event.is_action_pressed("strafe_target"):
		set_strafe_targeting()
		
	# a helper for keyboard controls, not really used for joypad
	if Input.is_action_pressed("secondary_action"):
		secondary_action = true
	else:
		secondary_action = false
	
	if current_state == state.FREE:
		if _event.is_action_pressed("use_weapon_light"):
			attack()
		elif _event.is_action_pressed("use_weapon_strong"):
			attack_strong()
				
		if is_on_floor():
			# if interactable exists, activate its action
			if _event.is_action_pressed("interact"):
				interact()
			
			elif _event.is_action_pressed("jump"):
				jump()
				
			elif _event.is_action_pressed("dodge_dash"):
				dodge_or_sprint()
				
			elif _event.is_action_released("dodge_dash") \
			&& sprint_timer.time_left:
				dodge()
			
			elif _event.is_action_pressed("change_primary"):
				weapon_change()
			elif _event.is_action_pressed("change_secondary"):
				gadget_change()

			elif _event.is_action_pressed("use_gadget_strong"): 
				use_gadget()
					
			elif _event.is_action_pressed("use_gadget_light"):
				if secondary_action:
					use_gadget()
				else:
					start_guard()
			
			elif _event.is_action_pressed("change_item"):
				item_change()
			elif _event.is_action_pressed("use_item"): 
				use_item()
	
	elif current_state == state.CLIMB:
			#aiming = false
			if _event.is_action_pressed("interact"):
				abort_climb()
	
	if sprinting:
		
		if !input_dir:
			end_sprint()
		
		if _event.is_action_released("dodge_dash"):
			end_sprint()
				
	if _event.is_action_released("use_gadget_light"):
		if not secondary_action:
			end_guard()

func apply_gravity(_delta):
	if !is_on_floor() \
	&& current_state != state.CLIMB:
		velocity.y -= gravity * _delta
		
func rotate_player():
	if busy:
		return
	## Turn response. This slerp factor, not RaadSpec.TURN_RATE (which is declared and never read),
	## is the whole of the player's turn feel: it is the fraction of the way to the camera's yaw the
	## body covers each frame, so at 60 fps .15 needs about 14 frames to settle. The art direction
	## asked for the turn to come up by a third (their words: TURN_RATE 12 -> 16), and a third
	## faster here is .20. Strafing keeps its own .4 further down.
	var rate = .20
	
	var target_rotation
	var current_rotation = global_transform.basis.get_rotation_quaternion()
	# FreeCam rotation code, slerps to input oriented to the camera perspective, and only calculates when input is given
	if strafing:
		rate = .4
		# StrafeCam code - Look at target, slerping current rotation to the camera's rotation.
		target_rotation = current_rotation.slerp(Quaternion(Vector3.UP, orientation_target.global_rotation.y + PI), rate)
		global_transform.basis = Basis(target_rotation)
		var new_direction = calc_direction().normalized()
		
		var forward_vector = global_transform.basis.z.normalized() 
		strafe_cross_product = -forward_vector.cross(new_direction).y
		move_dot_product = forward_vector.dot(new_direction)
		return
	
	if input_dir:
		var new_direction = calc_direction().normalized()
		# Rotate the player per the perspective of the camera
		target_rotation = current_rotation.slerp(Quaternion(Vector3.UP, atan2(new_direction.x, new_direction.z)), rate)
		global_transform.basis = Basis(target_rotation)

func set_strafe_targeting():
	strafing = !strafing
	strafe_toggled.emit(strafing)
	
func _on_target_cleared():
	strafing = false

## True when the player could pay and did. A refused spend is the only thing that stops an action
## for stamina reasons - everything else about the move is unchanged.
func spend_stamina(amount: float) -> bool:
	if stamina < amount:
		print("[STAM] refused: need %.0f have %.0f" % [amount, stamina])
		return false
	stamina = maxf(0.0, stamina - amount)
	_stamina_hold = stamina_regen_delay
	if OS.get_environment("RAAD_STAMLOG") != "":
		print("[STAM] spent %.0f -> %.0f" % [amount, stamina])
	stamina_changed.emit(stamina, stamina_max)
	return true


func _regen_stamina(delta: float) -> void:
	if _stamina_hold > 0.0:
		_stamina_hold = maxf(0.0, _stamina_hold - delta)
		return
	if stamina < stamina_max:
		stamina = minf(stamina_max, stamina + stamina_regen_per_second * delta)
		stamina_changed.emit(stamina, stamina_max)


func attack():
	if busy or dodging or is_dead or _attack_playing:
		print("[HIT] t=%d attack BLOCKED busy=%s dodging=%s dead=%s playing=%s" % [Time.get_ticks_msec(), str(busy), str(dodging), str(is_dead), str(_attack_playing)])
		return
	## No clip, no attack: the strike is scheduled from the clip's own length, so an absent clip used
	## to leave the old length in place and land damage with nothing playing.
	if not _measure_attack_clip():
		print("[HIT] t=%d attack REFUSED: clip %s is missing" % [Time.get_ticks_msec(), ATTACK_CLIP])
		return
	if not spend_stamina(stamina_cost_attack):
		return
	busy = true
	attack_started.emit()
	var at := clampf(swing_strike_at, CombatConfig.HIT_WINDOW_START, CombatConfig.HIT_WINDOW_END)
	print("[HIT] t=%d attack START clip=%s len=%.3f strike_at=%.3f (window %.2f-%.2f)" % [Time.get_ticks_msec(), ATTACK_CLIP, anim_length, anim_length * at, CombatConfig.HIT_WINDOW_START, CombatConfig.HIT_WINDOW_END])
	_strike_after(anim_length * at)
	await _play_attack_clip()
	event_finished.emit()
	busy = false


## When the swing is at its widest the blade is in front of the hero, and that is the one moment it
## is allowed to hurt something. The blade's own Area3D is still live (equipment_system.gd), so a
## swing that really touches a body damages it; this check is what makes the swing land when the
## animation's own root motion has moved the hand past the target. Both paths hand the same
## EquipmentResource to the same enemy, and the enemy's own post-hit lock stops one swing from
## counting twice.
func _strike_after(delay: float, power: int = -1) -> void:
	await get_tree().create_timer(maxf(delay, 0.01)).timeout
	if is_dead:
		return
	_strike(power)

func _strike(power: int = -1) -> void:
	var info := EquipmentResource.new()
	info.object_type = "SLASH"
	info.power = CombatConfig.SWORD_DAMAGE if power < 0 else power
	## The body faces +Z, not -Z. The old rig faced -Z and the cone was written for it; the hero
	## model this build wears (hero_strong.glb) is authored facing its own +Z, so the cone pointed
	## exactly behind him and every swing missed: --attacktest, twenty swings, front enemy at 1.9 m,
	## hp 100. The turning code already accounts for this (he visually faces the way he walks); the
	## cone was the one place that still assumed the old rig.
	var forward := global_transform.basis.z
	forward.y = 0.0
	if forward.length() < 0.001:
		return
	forward = forward.normalized()
	for node in get_tree().get_nodes_in_group("targets"):
		var body := node as Node3D
		if body == null or not body.has_method("hit"):
			continue
		var to_body := body.global_position - global_position
		to_body.y = 0.0
		var distance := to_body.length()
		if distance > CombatConfig.ATTACK_REACH or distance < 0.001:
			continue
		if forward.dot(to_body / distance) < cos(deg_to_rad(CombatConfig.ATTACK_HALF_ANGLE_DEG)):
			continue
		print("[HIT] t=%d source=cone LANDS on %s dist=%.2f dmg=%d" % [Time.get_ticks_msec(), body.name, distance, info.power])
		body.hit(self, info)

## The sword's hitbox opens on a fraction of `anim_length` (see equipment_system.gd), so that value
## has to be the length of the clip that is about to play. Leaving it at whatever animation started
## last is how a swing can open its hitbox after the blade has already gone past.
func _measure_attack_clip() -> bool:
	var ap := find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null or not ap.has_animation(ATTACK_CLIP):
		return false
	var clip := ap.get_animation(ATTACK_CLIP)
	if clip == null:
		return false
	anim_length = maxf(clip.length - 0.05, 0.1)
	return true
	
func attack_strong():
	if busy or dodging or is_dead or _attack_playing:
		return
	var heavy := "MeleeLib/Heavy1"
	var ap := find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null or not ap.has_animation(heavy):
		print("[HIT] t=%d heavy REFUSED: clip %s missing" % [Time.get_ticks_msec(), heavy])
		return
	busy = true
	attack_started.emit()
	var clip := ap.get_animation(heavy)
	anim_length = maxf(clip.length - 0.05, 0.1)
	var at := clampf(swing_strike_at, CombatConfig.HIT_WINDOW_START, CombatConfig.HIT_WINDOW_END)
	## The mocap heavy is 0.95 s and the clip it replaced was 1.15 s. Played slower it keeps the weight:
	## main's call, 0.86, so 0.95 / 0.86 = 1.10 s of swing with the same 25 damage. The strike has to
	## slide with it, or the damage lands while the blade is still coming down.
	var rate := HEAVY_CLIP_RATE
	print("[HIT] t=%d heavy START clip=%s len=%.3f rate=%.2f real_len=%.3f strike_at=%.3f dmg=%d" % [
		Time.get_ticks_msec(), heavy, anim_length, rate, anim_length / rate, anim_length * at / rate,
		CombatConfig.HEAVY_SWORD_DAMAGE])
	_strike_after(anim_length * at / rate, CombatConfig.HEAVY_SWORD_DAMAGE)
	_attack_playing = true
	ap.play(heavy, -1.0, rate)
	await ap.animation_finished
	_attack_playing = false
	busy = false
	
	
func fall_check():
	## If you leave the floor, store last position.
	## When you land again, compare the distances of both location y values, if greater
	## than the hard_landing_height, then trigger a hard landing. Otherwise, 
	## clear the last_altitude variable.

	if !is_on_floor() && last_altitude == null: 
		last_altitude = global_position
	if is_on_floor() && last_altitude != null:
		var fall_distance = abs(last_altitude.y - global_position.y)
		if fall_distance > hard_landing_height:
			trigger_event("landed_fall")
		last_altitude = null

func dodge_or_sprint():
	if sprint_timer.is_stopped():
		sprint_timer.start(.3)
		await sprint_timer.timeout
		if !dodging && input_dir:
				sprinting = true
				sprint_started.emit() # triggers the change in anim tree
		
func end_sprint():
	sprinting = false
		
	
func dodge(): 
	if dodging:
		return
	if not spend_stamina(stamina_cost_dodge):
		return
		
	var strafe_status = strafing
	strafing = false
	## Where the roll goes: the direction the stick asks for, or straight back when it asks for nothing.
	## A dodge with no direction still has to move the hero out of the swing.
	var dir := Vector3.ZERO
	if current_camera != null:
		dir = calc_direction()
	if dir.length() < 0.01:
		dir = global_transform.basis.z
	dir.y = 0.0
	_dodge_dir = dir.normalized() if dir.length() > 0.001 else Vector3.BACK
	_dodge_t = 0.0
	dodging = true
	sprint_timer.stop()
	dodge_started.emit()
	if animation_tree:
		await animation_tree.animation_measured
	hurt_cool_down.start(anim_length*.7)
	await get_tree().create_timer(anim_length).timeout
	
	strafing = strafe_status
	dodging = false


func _on_animation_measured(_new_length):
	anim_length = _new_length - .05 # offset slightly for the process frame

func interact():
	if is_on_floor() && !busy:
		if interactable:
			interactable.activate(self)
		elif ladder:
			ladder.activate(self)

func _on_climb_started():
	#interactable = null
	current_state = state.CLIMB
	
func abort_climb():
	if current_state == state.CLIMB:
		last_altitude = global_position
		current_state = state.FREE
	

func weapon_change():
	slowed = true
	trigger_event("weapon_change_started")
	await event_finished
	print(weapon_type)
	weapon_change_ended.emit(weapon_type)
	slowed = false
	
## The equipment system emits this signal with a null object when a slot is emptied, and reading
## `equipment_info` off that null threw "Invalid access to property or key 'equipment_info' on a base
## object of type 'Nil'" on every level load. An empty slot keeps the last known type instead.
func _on_weapon_equipment_changed(_new_weapon:EquipmentObject):
	if _new_weapon == null or _new_weapon.equipment_info == null:
		return
	weapon_type = _new_weapon.equipment_info.object_type

func _on_gadget_equipment_changed(_new_gadget:EquipmentObject):
	if _new_gadget == null or _new_gadget.equipment_info == null:
		return
	gadget_type = _new_gadget.equipment_info.object_type

func _on_inventory_item_used(_item):
	current_item = _item
	
func gadget_change():
	slowed = true
	trigger_event("gadget_change_started")
	await event_finished
	print(gadget_type)
	gadget_change_ended.emit(gadget_type)
	await get_tree().create_timer(anim_length *.5).timeout
	slowed = false

func item_change():
	slowed = true
	trigger_event("item_change_started")
	await event_finished
	item_change_ended.emit(current_item)
	slowed = false
	
func start_guard(): # Guarding, and for a short window, parring is possible
	slowed = true
	guarding = true
	parry_active = true
	await get_tree().create_timer(parry_window).timeout
	parry_active = false
	
func end_guard():
	guarding = false
	parry_active = false
	slowed = false

func use_gadget(): # emits to start the gadget, and runs some timers before stopping the gadget
	trigger_event("gadget_started")

func hit(_who, _by_what):
	if is_dead:
		return
	if hurt_cool_down.time_left > 0:
		return
	if parry_active:
		parry()
		if _who.has_method("parried"):
			_who.parried()
		return
	elif guarding:
		block()
	else:
		damage_taken.emit(_by_what)
		hurt()

func heal(_by_what):
	health_received.emit(_by_what)

func block():
	block_started.emit()

func parry():
	parry_started.emit()
	hurt_cool_down.start(maxf(anim_length, MIN_HURT_LOCK))

func hurt():
	hurt_started.emit() # before state change in case on ladder,etc
	hurt_cool_down.start(maxf(anim_length, MIN_HURT_LOCK))

func use_item():
	slowed = true
	
	use_item_started.emit()
	if animation_tree:
		await animation_tree.animation_measured
	await get_tree().create_timer(anim_length * .5).timeout
	item_used.emit()
	await get_tree().create_timer(anim_length * .5).timeout
	slowed = false

## The base scene used to reload itself three seconds after death, which threw the player straight
## back into the fight without ever letting him see that he lost. Now the card stays up and the
## restart is the player's own choice (combat/death_screen.gd).
func death():
	if is_dead:
		return
	current_state = state.STATIC
	hurt_cool_down.start(10)
	is_dead = true
	velocity = Vector3.ZERO
	death_started.emit()
	_hide_hud()
	_show_death_screen()


## Death is its own screen. The health bar, the touch controls and an enemy bar sitting on top of
## the words turn "GAME OVER" into a mess, so everything else goes away until the scene reloads.
func _hide_hud() -> void:
	var gui := get_node_or_null("GUI") as CanvasLayer
	if gui != null:
		gui.visible = false
	var tc := get_node_or_null("/root/TouchControls")
	if tc != null:
		if tc is CanvasLayer:
			(tc as CanvasLayer).visible = false
		elif tc is Control:
			(tc as Control).visible = false
		else:
			for c in tc.get_children():
				if c is CanvasItem:
					(c as CanvasItem).visible = false
	get_tree().call_group("targets", "mute_bar")

func _show_death_screen() -> void:
	var host := get_tree().current_scene
	if host == null or host.has_node("DeathScreen"):
		return
	var screen_script := load("res://combat/death_screen.gd") as Script
	if screen_script == null:
		return
	var screen := screen_script.new() as Node
	screen.name = "DeathScreen"
	host.add_child(screen)
		
func system_visible(_system_node,_new_toggle):
		if _system_node:
			_system_node.visible = _new_toggle

func trigger_interact(interact_type:String):
	if busy:
		return
	busy = true
	interact_started.emit(interact_type)
	await animation_tree.animation_measured
	await get_tree().create_timer(anim_length).timeout
	busy = false
		
func trigger_event(signal_name:String):
	if busy or dodging:
		return
	busy = true
	emit_signal(signal_name)
	await animation_tree.animation_measured
	await get_tree().create_timer(anim_length).timeout
	event_finished.emit()
	busy = false


func jump():
	# Handle jump.
	if is_on_floor():
		jump_started.emit()
		await get_tree().create_timer(.2).timeout # for the windup
		velocity.y = jump_velocity

## ---------------------------------------------------------------- foot lock (IK)
## The locomotion clips themselves skate: inside one contact the planted foot's backward speed ramps
## from 3 to 7 m/s and the two feet differ by ~15 %, so no body speed can hold them. Instead each foot
## is pinned to the world position it had when it touched down, and a TwoBoneIK3D modifier lets the
## thigh and shin absorb the difference. When the foot is swinging the IK target simply follows it, so
## the modifier is a no-op.
const FOOT_LOCK_ENABLED :bool = true
const IK_START :bool = true
const FOOT_CONTACT_BAND :float = 0.045
## foot-bone height above the capsule origin at which the sole still counts as touching down
const FOOT_GROUND_BAND :float = 0.235
## A real stance in these clips lasts 9-11 frames at 60 fps. Locking longer than that makes the leg
## run out of reach and drag the foot instead of holding it, so the pin is released on the same
## schedule the clip uses and the foot is free to swing.
const FOOT_LOCK_MAX_FRAMES :int = 10
var _skel : Skeleton3D
var _foot_ik_target : Array[Node3D] = [null, null]
var _foot_sik : Array[SkeletonIK3D] = [null, null]
var _foot_tik : Array[TwoBoneIK3D] = [null, null]
var _ik_linked : bool = false
var _b_up : Array[int] = [-1, -1]
var _b_mid : Array[int] = [-1, -1]
var _foot_lock_pos : Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _foot_locked : Array[bool] = [false, false]
var _foot_min_y : Array[float] = [999.0, 999.0]
var _foot_lock_frames : Array[int] = [0, 0]
var _foot_cooldown : Array[bool] = [false, false]
var _foot_cool_frames : Array[int] = [0, 0]
var _dbg_locked : Array[int] = [0, 0]
var _dbg_lockspd : Array[float] = [0.0, 0.0]
var _dbg_lockn : Array[int] = [0, 0]
var _dbg_over : Array[int] = [0, 0]
var _dbg_reachsum : Array[float] = [0.0, 0.0]
var _dbg_prev : Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _dbg_speed : Array[float] = [0.0, 0.0]
var _dbg_n2 : int = 0
var _dbg_lockh : Array = [[], []]
var _dbg_err : Array[float] = [0.0, 0.0]
var _dbg_n : int = 0
var _b_ft : Array[int] = [-1, -1]
var _dbg : bool = false

## Bone names of the leg chain, per rig. The shipped knight_manny rig uses the Unreal/Manny names;
## the dark-fantasy hero is a Sketchfab rig whose bones are numbered (L_leg_02 ...). Without the
## fallback the foot lock silently found no bones and the planted foot skated.
const LEG_BONES := [
	["LeftUpperLeg", "L_leg_02"],
	["RightUpperLeg", "R_leg_07"],
	["LeftLowerLeg", "L_knee_03"],
	["RightLowerLeg", "R_knee_08"],
	["LeftFoot", "L_anke_04"],
	["RightFoot", "R_anke_09"],
]

func _find_leg_bone(sk:Skeleton3D, pair:Array) -> int:
	for nm in pair:
		var i := sk.find_bone(String(nm))
		if i >= 0:
			return i
	return -1

func _setup_foot_ik(sk:Skeleton3D) -> void:
	var up := [LEG_BONES[0], LEG_BONES[1]]
	var mid := [LEG_BONES[2], LEG_BONES[3]]
	var ft := [LEG_BONES[4], LEG_BONES[5]]
	for side in 2:
		if _find_leg_bone(sk, ft[side]) < 0:
			continue
		_b_up[side] = _find_leg_bone(sk, up[side])
		_b_mid[side] = _find_leg_bone(sk, mid[side])
		_b_ft[side] = _find_leg_bone(sk, ft[side])
		var tgt := Node3D.new()
		tgt.name = "FootIKTarget%d" % side
		add_child(tgt)
		_foot_ik_target[side] = tgt
		var ba := BoneAttachment3D.new()
		ba.name = "FootProbe%d" % side
		ba.bone_name = sk.get_bone_name(_b_ft[side])
		sk.add_child(ba)
		var ik := SkeletonIK3D.new()
		ik.name = "FootIK%d" % side
		sk.add_child(ik)
		ik.root_bone = sk.get_bone_name(_b_up[side])
		ik.tip_bone = sk.get_bone_name(_b_ft[side])
		ik.override_tip_basis = false
		ik.max_iterations = 24
		_foot_sik[side] = ik


func _foot_world(side:int) -> Vector3:
	return _skel.global_transform * _skel.get_bone_global_pose(_b_ft[side]).origin

func _update_foot_lock(_delta:float) -> void:
	if _skel == null or (_b_ft[0] < 0 and _b_ft[1] < 0):
		return
	var on_ground := is_on_floor()
	for side in 2:
		var fp := _foot_world(side)
		var contact := on_ground and (fp.y - global_position.y) <= FOOT_GROUND_BAND
		if not contact:
			_foot_cooldown[side] = false
		elif _foot_cooldown[side]:
			_foot_cool_frames[side] += 1
			if _foot_cool_frames[side] > 2:
				_foot_cooldown[side] = false
				_foot_cool_frames[side] = 0
		if contact and not _foot_locked[side] and not _foot_cooldown[side]:
			## Only pin the foot if the leg can actually reach that spot. Locking a spot the leg cannot
			## hold drags the foot along the ground instead of planting it, which is the skate we are
			## trying to remove - the right leg hit this about three times as often as the left.
			if _in_reach(side, fp, 1.0):
				_foot_locked[side] = true
				_foot_lock_pos[side] = fp
				_foot_lock_frames[side] = 0
				_dbg_lockh[side].append(snappedf(fp.y - global_position.y, 0.001))
		elif _foot_locked[side]:
			_foot_lock_frames[side] += 1
			if _foot_lock_frames[side] > FOOT_LOCK_MAX_FRAMES:
				_foot_locked[side] = false
				_foot_cooldown[side] = true
				_foot_cool_frames[side] = 0
		if _foot_locked[side]:
			if _solve_leg(side, _foot_lock_pos[side]):
				var ba := _skel.get_node_or_null("FootProbe%d" % side) as Node3D
				if ba != null:
					_dbg_err[side] += (ba.global_position - _foot_lock_pos[side]).length()
				_dbg_lockn[side] += 1
			else:
				_foot_locked[side] = false
				_foot_cooldown[side] = true
				_foot_cool_frames[side] = 0
				_release_leg(side)
		else:
			_release_leg(side)


func _release_leg(side:int) -> void:
	for b in [_b_up[side], _b_mid[side], _b_ft[side]]:
		if b >= 0:
			_skel.set_bone_global_pose_override(b, Transform3D(), 0.0, false)

## Two-bone IK written into the OVERRIDE layer. The base pose the animation wrote is only ever READ, so
## the solver cannot feed back on its own output.
func _leg_reach(side:int) -> float:
	var up_t := _skel.get_bone_global_pose(_b_up[side])
	var mid_t := _skel.get_bone_global_pose(_b_mid[side])
	var ft_t := _skel.get_bone_global_pose(_b_ft[side])
	return up_t.origin.distance_to(mid_t.origin) + mid_t.origin.distance_to(ft_t.origin)

func _in_reach(side:int, target_world:Vector3, slack:float) -> bool:
	var hip := _skel.get_bone_global_pose(_b_up[side]).origin
	var tgt := _skel.global_transform.affine_inverse() * target_world
	return hip.distance_to(tgt) <= _leg_reach(side) * slack

func _solve_leg(side:int, target_world:Vector3) -> bool:
	var up := _b_up[side]
	var mid := _b_mid[side]
	var ft := _b_ft[side]
	var up_t := _skel.get_bone_global_pose(up)
	var mid_t := _skel.get_bone_global_pose(mid)
	var ft_t := _skel.get_bone_global_pose(ft)
	var hip := up_t.origin
	var knee := mid_t.origin
	var ankle := ft_t.origin
	var tgt := _skel.global_transform.affine_inverse() * target_world
	var l1 := hip.distance_to(knee)
	var l2 := knee.distance_to(ankle)
	if l1 < 0.001 or l2 < 0.001:
		return false
	var to_t := tgt - hip
	if to_t.length() < 0.001:
		return false
	var reach := l1 + l2
	var want := to_t.length()
	## If the target is past the leg's reach the foot has to leave the ground. Stretch the two bones a
	## little instead (capped at 10 %), which keeps the sole planted and is invisible at this distance.
	if want > reach:
		_dbg_over[side] += 1
	_dbg_reachsum[side] += want / reach
	var stretch := clampf(want / reach, 1.0, 1.10)
	var d := clampf(want, 0.05, reach * stretch * 0.999)
	var dir := to_t.normalized()
	var cur := (knee - hip).normalized()
	## A stable bend axis: the thigh's own X axis. Deriving it from cur x dir made the knee solution flip
	## frame to frame on the mirrored leg, which is why that foot never settled.
	var axis := up_t.basis.x.normalized()
	var cos_a := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var a := acos(cos_a)
	var thigh_dir := dir.rotated(axis, -a if side == 0 else a)
	var q := Quaternion(up_t.basis.y.normalized(), thigh_dir)
	var up_basis := Basis(q) * up_t.basis
	if stretch > 1.0:
		up_basis = up_basis.scaled(Vector3(1.0, stretch, 1.0))
	_skel.set_bone_global_pose_override(up, Transform3D(up_basis, hip), 1.0, true)
	var knee2 := hip + thigh_dir * l1
	var shin_dir := (tgt - knee2).normalized()
	var mid_basis_now := Basis(q) * mid_t.basis
	var q2 := Quaternion(mid_basis_now.y.normalized(), shin_dir)
	var mid_basis := Basis(q2) * mid_basis_now
	if stretch > 1.0:
		mid_basis = mid_basis.scaled(Vector3(1.0, stretch, 1.0))
	_skel.set_bone_global_pose_override(mid, Transform3D(mid_basis, knee2), 1.0, true)
	_skel.set_bone_global_pose_override(ft, Transform3D(ft_t.basis, knee2 + shin_dir * l2), 1.0, true)
	return want <= reach

## AnimationTree has no speed_scale in this Godot build, so the playback rate is set on the clips
## themselves: the stride and the body speed are scaled by the same factor, which keeps the planted
## fraction where it was while making the walk a normal 1.6 m/s instead of a 0.9 m/s crawl.
func _report_lockh() -> void:
	print("[REACH] L over=", _dbg_over[0], " ratio=", snappedf(_dbg_reachsum[0] / maxf(1.0, float(_dbg_lockn[0])), 0.001), " | R over=", _dbg_over[1], " ratio=", snappedf(_dbg_reachsum[1] / maxf(1.0, float(_dbg_lockn[1])), 0.001))
	print("[LOCKH] L n=", _dbg_lockn[0], " err=", snappedf(_dbg_err[0] / maxf(1.0, float(_dbg_lockn[0])), 0.001),
		" | R n=", _dbg_lockn[1], " err=", snappedf(_dbg_err[1] / maxf(1.0, float(_dbg_lockn[1])), 0.001))

var _dbg_cn : int = 0

func _walk_tree(n:AnimationNode, path:String) -> void:
	if n is AnimationNodeBlendSpace1D or n is AnimationNodeBlendSpace2D:
		var bp = null
		if path != "":
			bp = animation_tree.get("parameters/" + path + "/blend_position")
		var names := []
		var cnt := 0
		if n is AnimationNodeBlendSpace1D:
			cnt = (n as AnimationNodeBlendSpace1D).get_blend_point_count()
			for i in cnt:
				var c: AnimationNode = (n as AnimationNodeBlendSpace1D).get_blend_point_node(i)
				if c is AnimationNodeAnimation:
					names.append(String((c as AnimationNodeAnimation).animation).replace("MeleeLib/", ""))
		else:
			cnt = (n as AnimationNodeBlendSpace2D).get_blend_point_count()
			for i in cnt:
				var c: AnimationNode = (n as AnimationNodeBlendSpace2D).get_blend_point_node(i)
				if c is AnimationNodeAnimation:
					names.append(String((c as AnimationNodeAnimation).animation).replace("MeleeLib/", ""))
		print("[CLIP] space=", path, " blend=", bp, " points=", names)
	if n is AnimationNodeStateMachine:
		var pb = animation_tree.get("parameters/" + path + "/playback")
		var cur: String = "?"
		if pb != null and pb.has_method("get_current_node"):
			cur = String(pb.get_current_node())
		var sm := n as AnimationNodeStateMachine
		var sts := []
		for sn in sm.get_node_list():
			var st: AnimationNode = sm.get_node(sn)
			var anim := ""
			if st is AnimationNodeAnimation:
				anim = String((st as AnimationNodeAnimation).animation).replace("MeleeLib/", "")
			sts.append(String(sn) + (("=" + anim) if anim != "" else ""))
		print("[CLIP] SM ", path, " cur=", cur, " states=", sts)
		for sn in sm.get_node_list():
			var st2: AnimationNode = sm.get_node(sn)
			if st2 != null:
				_walk_tree(st2, path + "/" + String(sn))
	if n is AnimationNodeBlendTree:
		var kids := (n as AnimationNodeBlendTree).get_node_list()

		for nm in kids:
			var child: AnimationNode = (n as AnimationNodeBlendTree).get_node(nm)
			if child != null:

				_walk_tree(child, String(nm) if path == "" else path + "/" + String(nm))

func _report_clip() -> void:
	var tr = animation_tree
	if tr == null:
		print("[CLIP] no tree"); return
	var root = tr.get("tree_root")
	_walk_tree(root, "")

func _process(_delta:float) -> void:
	_regen_stamina(_delta)
	if FOOT_LOCK_ENABLED:
		_update_foot_lock(_delta)
	_dbg_cn += 1
	if _dbg_cn == 200 or _dbg_cn == 520:
		print("[CLIP] frame=", _dbg_cn, " vel=", snappedf(velocity.length(), 0.01), " input=", Input.is_action_pressed("move_up"))
		_report_clip()
		if false:
			print("[LOCK] n=", _dbg_n, " cntL=", _dbg_lockn[0], " avgL=", snappedf(_dbg_lockspd[0] / float(_dbg_lockn[0]), 0.01),
				" avgR=", snappedf(_dbg_lockspd[1] / maxf(1.0, float(_dbg_lockn[1])), 0.01))

func set_root_move(delta):
	input_dir = Input.get_vector("move_left","move_right","move_up","move_down")
	if dodging:
		## Straight to the roll speed, not eased into it: a dodge that accelerates is not a dodge. The
		## travel stops before the clip does, so the roll ends where a roll should.
		## Counted in game seconds, not wall seconds: this box renders about ten frames a second under
		## the fixed step, and a wall-clock window let the hero travel a fifth of the roll.
		_dodge_t += delta
		if _dodge_t < DODGE_TIME:
			velocity.x = _dodge_dir.x * DODGE_SPEED
			velocity.z = _dodge_dir.z * DODGE_SPEED
		else:
			velocity.x = 0.0
			velocity.z = 0.0
		return
	#set_quaternion(get_quaternion() * animation_tree.get_root_motion_rotation())
	var rate : float # imiates directional change acceleration rate
	if is_on_floor():
		rate = .5
	else:
		rate = .1
	var new_velocity = get_quaternion() * animation_tree.get_root_motion_position() / delta
	if demo_speed > 0.0:
		## A fixed ground speed and heading for capture runs: the clip is played in place, so the
		## body has to travel at the clip's own stride speed for the planted foot to stay put.
		var dd := demo_dir if demo_dir.length() > 0.01 else calc_direction()
		new_velocity = dd.normalized() * demo_speed
	elif new_velocity.length() < 0.5:
		new_velocity = calc_direction() * (SPRINT_CLIP_SPEED if sprinting else LOCOMOTION_CLIP_SPEED)
	## The clips' root track travels further than their own stride: measured on root-HeavyWalking and
	## root-HeavyRunning, the planted foot drifts 15-23 cm per contact while the body advances 0.86-0.98 m.
	## Scaling the root motion down by the measured ratio makes the foot stay put on the ground.
	new_velocity *= LOCOMOTION_STRIDE_SCALE
	if demo_speed > 0.0:
		var dd2 := demo_dir if demo_dir.length() > 0.01 else calc_direction()
		new_velocity = dd2.normalized() * demo_speed

	if is_on_floor():
		velocity.x = move_toward(velocity.x, new_velocity.x, rate)
		velocity.y = move_toward(velocity.y, new_velocity.y, rate)
		velocity.z = move_toward(velocity.z, new_velocity.z, rate)
	else:
		velocity.x = move_toward(velocity.x, calc_direction().x * speed, rate)
		velocity.z = move_toward(velocity.z, calc_direction().z * speed, rate)

	
func set_root_climb(delta):
	input_dir = Input.get_vector("move_left","move_right","move_up","move_down")
	
	var rate = 2
	var new_velocity = get_quaternion() * animation_tree.get_root_motion_rotation() * animation_tree.get_root_motion_position() / delta
	
	#velocity = lerp (velocity,new_velocity,rate) #buggier than move_toward
	velocity.x = move_toward(velocity.x, new_velocity.x, rate)
	velocity.y = move_toward(velocity.y, new_velocity.y, rate)
	velocity.z = move_toward(velocity.z, new_velocity.z, rate)
	# dismount logic
	if !sensor_cast.is_colliding():
		#print("cast not colliding")
		current_state = state.FREE
		last_altitude = global_position
		var dismount_pos = to_global(Vector3.BACK)
		dismount_pos.y += .5
		var tween = create_tween()

		tween.tween_property(self,"global_position",dismount_pos,.3)
	if is_on_floor():
		current_state = state.FREE
		#free_started.emit()
	
		
func calc_direction() -> Vector3 :
	var new_direction = (current_camera.global_transform.basis.z * input_dir.y + \
	current_camera.global_transform.basis.x * input_dir.x)
	return new_direction


## The animation tree never travels in this scene, so the attack is played straight on the
## AnimationPlayer: the clip runs once, then playback returns to the idle clip.
const ATTACK_CLIP := "MeleeLib/SlashL1"
## The heavy mocap clip is 0.95 s against the 1.15 s clip it replaced. Main's call: play it at 0.86 so it
## keeps the old weight - 1.10 s of swing, same 25 damage.
const HEAVY_CLIP_RATE := 0.86
## Where in the swing the blade is in front of the hero, as a fraction of the clip.
## The strike time is derived from the configured hit window, never from a duplicated number:
## CombatConfig.HIT_WINDOW_START/END are the single source of truth for when a swing may hurt.
var swing_strike_at : float = (CombatConfig.HIT_WINDOW_START + CombatConfig.HIT_WINDOW_END) * 0.5
var _attack_playing := false
## The dodge dash. The roll clip's travel lives in its own root-motion track, and the animation
## tree's root motion is switched off in this build (hero_bind.gd:379), so the clip played on the
## spot: the dodge spent 16 stamina and moved the hero 0.00 m, measured with --dodgetest. The body
## travels the roll itself, in the direction the stick was asking for.
const DODGE_SPEED := 6.0
## How long the body travels. The roll clip is longer than the travel should be: at the clip's own
## length the hero slid 5.66 m, which is a sprint, not a dodge. Half a second at 6 m/s is the three
## metres a roll is worth.
const DODGE_TIME := 0.5
var _dodge_dir := Vector3.ZERO
var _dodge_t := 0.0

func _play_attack_clip() -> void:
	if _attack_playing:
		return
	var ap := find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	if not ap.has_animation(ATTACK_CLIP):
		return
	_attack_playing = true
	ap.play(ATTACK_CLIP)
	## Wait out the clip by its own length instead of waiting for animation_finished. That signal
	## only fires when a clip runs to its end: anything that plays over the swing (the fallback body
	## in hero_bind, a hurt reaction) interrupts it and the signal never comes, so busy stayed true
	## and the hero could swing exactly once per page load. Measured: --arenafight, one hit landed
	## and thirty-five swings came back BLOCKED busy=true.
	await get_tree().create_timer(maxf(anim_length, 0.1)).timeout
	_attack_playing = false
	if ap.has_animation("MeleeLib/LightIdle"):
		ap.play("MeleeLib/LightIdle")
