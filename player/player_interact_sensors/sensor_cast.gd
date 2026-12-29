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



## How many polls in a row the cast may miss before the target is dropped. One miss used to be
## How many empty polls in a row before the held target is dropped. One used to be enough, and the
## cast was aimed at the target it was holding, which can make it miss that target: the button then
## flickers at 10 Hz and a press landing in a "cleared" frame does nothing (measured at the tower
## stair, 1.59 m away: three presses, the first two dropped, the third climbed).
var _misses := 0


func _on_update_timer_timeout():
	## The forward cast first, and it is left pointing forward whenever it finds something. Aiming at
	## the held target while it was still in front is what made the sensor miss it on the next poll.
	if self.is_colliding():
		var body = get_collider(0)
		if body.is_in_group("interactable"):
			player.interactable = body
			_misses = 0
			rotation = Vector3.ZERO
			return
	## Nothing in front: hold what we have for one more poll, aimed at it, so a target that is only
	## found when the hero turns slightly does not drop out from under a press.
	if player.interactable != null and is_instance_valid(player.interactable):
		look_at(Vector3(player.interactable.global_position.x, global_position.y, player.interactable.global_position.z), Vector3.UP, true)
		if self.is_colliding():
			var held = get_collider(0)
			if held.is_in_group("interactable"):
				player.interactable = held
				return
		_misses += 1
		if _misses < 2:
			return
	player.interactable = null
	rotation = Vector3.ZERO
	_misses = 0
