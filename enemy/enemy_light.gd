extends Node
## One camera-side key light per enemy, so a body standing in the dark still reads as a body.
##
## The hero has had a rig like this for a while (ui/hero_light.gd); the enemies had none, which is
## why they rendered as black silhouettes at night even with the right material. One spotlight each,
## no shadows: the point is readability at fighting distance, not a second sun in the street.

@export var light_energy : float = 1.15
@export var light_range : float = 7.0
var _host : Node3D
var _light : SpotLight3D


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
	## Off until the brain says this is the enemy the player is looking at. One enemy light in the
	## whole level: on GL Compatibility every extra light is a pass on every fragment it touches.
	_light.visible = false
	add_child(_light)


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


## The brain switches this on for the one enemy that owns the health bar.
func set_enabled(on: bool) -> void:
	if _light != null:
		_light.visible = on
