extends AnimationTree

## Drives the enemy's animation from the state the brain (enemy/enemy_base_root_motion.gd) is in.
## The tree itself is the template's: a Movement state machine (blend space + Dead), an ATTACK
## one-shot (Slash1/Slash2) and a HURT one-shot (Hurt1/Hurt2).

@onready var enemy : CharacterBody3D = get_parent()
@onready var last_oneshot = null
@onready var state_machine_node : AnimationNodeStateMachinePlayback = self["parameters/Movement/playback"]
signal animation_measured(anim_length)
@export var max_attack_count : int = 2
@onready var attack_count : int = 1
@onready var hurt_count : int = 1

## Read by the Movement2D -> Dead transition's advance expression. Keeping the condition on a
## plain property means the tree never has to reach into the brain's enum.
var dead : bool = false


func _ready() -> void:
	enemy.attack_started.connect(_on_attack_started)
	enemy.retreat_started.connect(_on_retreat_started)
	enemy.hurt_started.connect(_on_hurt_started)
	enemy.parried_started.connect(_on_parried_started)
	enemy.death_started.connect(_on_death_started)

	animation_started.connect(_on_animation_started)


func _process(_delta: float) -> void:
	set_movement()


func set_movement() -> void:
	var movement := Vector2.ZERO
	match enemy.current_state:
		enemy.state.CHASE:
			movement.y = 1.0
		enemy.state.ATTACK:
			movement.y = 0.0
		enemy.state.HURT:
			movement.y = 0.0
		_:
			movement.y = 0.0
	var blend = lerp(get("parameters/Movement/Movement2D/blend_position"), movement, .1)
	set("parameters/Movement/Movement2D/blend_position", blend)


func _on_attack_started() -> void:
	attack_count = randi_range(1, max_attack_count)
	request_oneshot("attack")


func _on_retreat_started() -> void:
	request_oneshot("retreat")


func request_oneshot(oneshot: String) -> void:
	last_oneshot = oneshot
	set("parameters/" + oneshot + "/request", true)


func abort_oneshot(oneshot) -> void:
	if oneshot == null:
		return
	set("parameters/" + str(oneshot) + "/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_ABORT)


func _on_hurt_started() -> void:
	hurt_count = randi_range(1, 2)
	abort_oneshot(last_oneshot)
	request_oneshot("hurt")


func _on_parried_started() -> void:
	abort_oneshot(last_oneshot)
	request_oneshot("parried")


func _on_death_started() -> void:
	dead = true
	abort_oneshot(last_oneshot)
	state_machine_node.travel("Dead")


func _on_animation_started(anim_name) -> void:
	var player := get_node_or_null(anim_player) as AnimationPlayer
	if player == null:
		return
	var clip := player.get_animation(anim_name)
	if clip == null:
		return
	animation_measured.emit(clip.length)
