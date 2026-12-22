extends Node
## Camera-relative key + rim light for the hero.
##
## The level's own lighting left the character at ~8% brightness against 25% for
## the ground, so he read as a black silhouette on a phone. These two spotlights
## are parented to nothing and repositioned every frame relative to the CAMERA, so
## the hero is always lit from the viewer's side with a cold rim behind him,
## whatever direction he faces and whatever level he is instanced in.

var player : Node3D = null
var cam : Camera3D = null
var key_light : SpotLight3D = null
var rim_light : SpotLight3D = null

func _ready() -> void:
	key_light = SpotLight3D.new()
	key_light.name = "HeroKey"
	key_light.light_energy = 2.1
	key_light.light_color = Color(0.90, 0.94, 1.0)
	key_light.spot_angle = 42.0
	key_light.spot_range = 9.0
	key_light.spot_angle_attenuation = 1.2
	key_light.shadow_enabled = false
	add_child(key_light)

	## The cold rim is gone on purpose: on the web the renderer is GL Compatibility, where every
	## light is a forward pass on every fragment. One key on the viewer's side carries the hero; the
	## rim was the second most expensive pixel in the level and the least visible.

func _find_player() -> void:
	var nodes := get_tree().get_nodes_in_group("player")
	if nodes.size() > 0:
		player = nodes[0]
	else:
		player = null

func _physics_process(_delta: float) -> void:
	if player == null or not is_instance_valid(player):
		_find_player()
		if player == null:
			return
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	var basis := view.global_transform.basis
	var chest : Vector3 = player.global_position + Vector3(0, 1.1, 0)
	# key: above, on the camera side, slightly to the viewer's right
	key_light.global_position = chest + basis.z * 2.4 + basis.x * 0.9 + Vector3(0, 1.7, 0)
	key_light.look_at(chest, Vector3.UP)
