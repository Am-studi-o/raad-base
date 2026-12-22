extends Node3D
## Gives every surface of the enemy body one PBR material from assets/enemies.
## Metallic stays at or below 0.45 on purpose: with only a dark sky to reflect, a material close
## to a pure metal renders as a black silhouette no matter how good its albedo is.

@export var skin : StandardMaterial3D

func _ready() -> void:
	if skin == null:
		return
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, skin)
