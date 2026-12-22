extends Node3D
## The exported sword's blade reads as a thin grey line at night: its metallic and roughness
## come from a packed ORM texture that leaves the steel almost matte, so nothing catches the
## hero light. Give the steel surfaces a real sheen and leave iron, gold and leather alone.

const STEEL_METALLIC := 0.8
const STEEL_ROUGHNESS := 0.35

func _ready() -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is BaseMaterial3D and src.resource_name.to_lower().contains("steel"):
				var mat := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
				mat.metallic = STEEL_METALLIC
				mat.roughness = STEEL_ROUGHNESS
				mat.metallic_texture = null
				mat.roughness_texture = null
				mi.set_surface_override_material(i, mat)
