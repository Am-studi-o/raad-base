extends Node3D
## What material is the blade actually using, and why does it read as white?

func _ready() -> void:
	var scene := load("res://player/equipment_system/equipment/sword.tscn")
	var sw := (scene as PackedScene).instantiate()
	add_child(sw)
	await get_tree().process_frame
	for n in sw.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		print("[MAT] mesh=", mi.name, " surfaces=", mi.mesh.get_surface_count())
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.mesh.surface_get_material(s)
			if m == null:
				print("[MAT]   surface ", s, " material=null (default white)")
				continue
			var line := "[MAT]   surface %d %s %s" % [s, m.get_class(), m.resource_name]
			if m is StandardMaterial3D:
				var sm := m as StandardMaterial3D
				line += " albedo=%s metallic=%.2f roughness=%.2f emission=%s emission_energy=%.2f" % [
					str(sm.albedo_color), sm.metallic, sm.roughness, str(sm.emission_enabled), sm.emission_energy_multiplier]
				line += " tex=%s" % (str(sm.albedo_texture.resource_path) if sm.albedo_texture != null else "none")
			print(line)
	print("[MAT] done")
	get_tree().quit()
