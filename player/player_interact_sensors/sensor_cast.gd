extends ShapeCast3D

@onready var update_timer :Timer = Timer.new()
@onready var player : CharacterBody3D = get_parent()
# Called when the node enters the scene tree for the first time.
func _ready():
	update_timer.timeout.connect(_on_update_timer_timeout)
	update_timer.autostart = true
	update_timer.wait_time = .1
	add_child(update_timer)
	
	player.sensor_cast = self
	collision_mask = 9
	position = Vector3.UP
	## Forward is -Z in this project: the movement code turns the body toward its input with
	## atan2(-x, -z) and the walk test moves the hero along -basis.z. The template cast +Z, which is
	## behind the hero - measured in the village, the chest was only found when he stood with his back
	## to it (yaw 3.14 from the front, nothing at yaw 0).
	target_position = Vector3(0, 0, -1.5)



func _on_update_timer_timeout():
	if player.interactable: # try ot maintain the currently set interacactble
		look_at(Vector3(player.interactable.global_position.x,global_position.y,player.interactable.global_position.z),Vector3.UP,true)
	if self.is_colliding():
		var body = get_collider(0)
		if body.is_in_group("interactable"):
			player.interactable = body

	else: # Clear interactable and reset to looking forward
		player.interactable = null
		rotation = Vector3.ZERO

