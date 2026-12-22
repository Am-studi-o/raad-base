extends Node3D
## The exported sword reads as a dark wire from the front and as a burnt white sliver from behind:
## a low roughness with a hard highlight does both. The blade gets a plain steel colour at a
## moderate metallic and roughness, the other surfaces keep their own textures.

const METALLIC := 0.35
const ROUGHNESS := 0.45
## Multiplies the albedo texture, so above 1.0 brightens it rather than tinting it down.
const ALBEDO_GAIN := Color(1.4, 1.4, 1.45)

const STEEL_ALBEDO := Color(0.72, 0.74, 0.78, 1.0)
const STEEL_METALLIC := 0.25
const STEEL_ROUGHNESS := 0.55

func _ready() -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if not (src is BaseMaterial3D):
				continue
			var mat := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
			if mat.resource_name.to_lower().contains("steel"):
				mat.albedo_texture = null
				mat.albedo_color = STEEL_ALBEDO
				mat.metallic = STEEL_METALLIC
				mat.roughness = STEEL_ROUGHNESS
				## The dithered edge came from alpha on a material that never needed it.
				mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			else:
				mat.metallic = METALLIC
				mat.roughness = ROUGHNESS
				mat.albedo_color = ALBEDO_GAIN
			mi.set_surface_override_material(i, mat)
