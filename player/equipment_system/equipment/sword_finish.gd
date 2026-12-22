extends Node3D
## The exported sword's own materials read as a dark wire at night, and a flat metallic factor
## with no environment probe turned it into a black blob with one blown highlight. Lift the base
## colour, keep the packed metallic/roughness maps for the file's own detail, and use moderate
## factors on every surface of the sword so the steel reads as metal instead of a stick.

const METALLIC := 0.35
const ROUGHNESS := 0.45
## Multiplies the albedo texture, so above 1.0 brightens it rather than tinting it down.
const ALBEDO_GAIN := Color(1.4, 1.4, 1.45)

func _ready() -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is BaseMaterial3D:
				var mat := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
				mat.metallic = METALLIC
				mat.roughness = ROUGHNESS
				mat.albedo_color = ALBEDO_GAIN
				mi.set_surface_override_material(i, mat)
