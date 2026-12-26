extends Node3D
## The sword's own materials are metal, and metal with no environment to reflect is what made the
## blade read as a black wire from one side and a blown-out white strip from the other. The whole
## sword is now a matte surface instead: with metallic at zero it is pure diffuse, so it cannot
## reach pure white without a direct light on it, and the edges stop dithering because the
## material never uses alpha.

## Steel grey, not white: at 0.55-0.62 the blade sat brighter than the night sky around it and read
## as a glowing needle. A mid steel keeps it clearly metal while staying darker than the light behind
## it. Metallic stays at zero on purpose: the sword is used in a night level with little to reflect,
## and a metallic surface here flipped between black and blown-out white depending on the angle.
const ALBEDO := Color(0.30, 0.32, 0.36, 1.0)
const ROUGHNESS := 0.45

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
			mat.albedo_color = ALBEDO
			mat.metallic = 0.0
			mat.metallic_specular = 0.25
			mat.roughness = ROUGHNESS
			mat.emission_enabled = false
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.cull_mode = BaseMaterial3D.CULL_BACK
			mi.set_surface_override_material(i, mat)
