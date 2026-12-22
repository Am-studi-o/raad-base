class_name RaadFireBudget
extends Node
## Runs only the nearest fires. A street can hold a dozen torches; the GPU pays for four.

const LIMIT := 6

var camera: Camera3D


func _process(_delta: float) -> void:
	if camera == null:
		camera = get_viewport().get_camera_3d()
		if camera == null:
			return
	var here := camera.global_position
	var sorted := RaadFire.all.duplicate()
	sorted.sort_custom(func(a, b): return a.global_position.distance_to(here) < b.global_position.distance_to(here))
	for i in sorted.size():
		var f: RaadFire = sorted[i]
		if not is_instance_valid(f):
			continue
		f.set_burning(i < LIMIT)
