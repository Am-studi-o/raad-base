extends Node
## One camera-side key light per enemy, so a body standing in the dark still reads as a body.
##
## The hero has had a rig like this for a while (ui/hero_light.gd); the enemies had none, which is
## why they rendered as black silhouettes at night even with the right material. One spotlight each,
## no shadows: the point is readability at fighting distance, not a second sun in the street.

@export var light_energy : float = 1.15
@export var light_range : float = 7.0
## A cold edge from behind. The helmet has a dark wooden building behind it at night and without
## this the silhouette and the wall are the same value.
@export var rim_energy : float = 0.3

var _host : Node3D
var _light : SpotLight3D
var _rim : SpotLight3D


func _ready() -> void:
	_host = get_parent() as Node3D
	_light = SpotLight3D.new()
	_light.name = "EnemyKey"
	_light.light_energy = light_energy
	_light.light_color = Color(0.95, 0.95, 1.0)
	_light.spot_angle = 46.0
	_light.spot_range = light_range
	_light.spot_angle_attenuation = 1.2
	_light.shadow_enabled = false
	add_child(_light)
	_rim = SpotLight3D.new()
	_rim.name = "EnemyRim"
	_rim.light_energy = rim_energy
	_rim.light_color = Color(0.72, 0.84, 1.0)
	_rim.spot_angle = 52.0
	_rim.spot_range = 6.0
	_rim.spot_angle_attenuation = 1.0
	_rim.shadow_enabled = false
	add_child(_rim)


func _physics_process(_delta: float) -> void:
	if _host == null or not is_instance_valid(_host):
		return
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	var basis := view.global_transform.basis
	var chest : Vector3 = _host.global_position + Vector3(0.0, 1.1, 0.0)
	## +basis.z is the camera's own backward vector, so the light always sits on the viewer's side.
	_light.global_position = chest + basis.z * 2.2 + basis.x * 0.7 + Vector3(0.0, 1.5, 0.0)
	_light.look_at(chest, Vector3.UP)
	## -basis.z is in front of the body from the viewer's side, so the rim sits behind it.
	_rim.global_position = chest - basis.z * 2.4 + Vector3(0.0, 1.3, 0.0)
	_rim.look_at(chest, Vector3.UP)
