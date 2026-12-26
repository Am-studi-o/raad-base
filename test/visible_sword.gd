extends Node3D
## The sword the player actually sees is the one hero_bind instantiates (bastard_sword.glb), not the
## equipment-system sword. Measure that one: its parts, its blade profile and its materials.

var player: CharacterBody3D

func _ready() -> void:
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	await get_tree().process_frame
	await get_tree().process_frame
	var hb := player.get_node_or_null("HeroBind")
	var sword: Node3D = null
	if hb != null:
		sword = hb.get("_sword") as Node3D
	if sword == null:
		print("[VIS] no hero_bind sword"); get_tree().quit(); return
	print("[VIS] sword node=", sword.name, " scene=", sword.scene_file_path, " scale=", sword.scale)
	for n in sword.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var box := mi.get_aabb()
		print("[VIS] mesh=", mi.name, " local_aabb=", box.size, " override=", mi.get_surface_override_material(0))
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(s)
			var line := "[VIS]   surf=%d %s" % [s, m.get_class() if m != null else "null"]
			if m is StandardMaterial3D:
				var sm := m as StandardMaterial3D
				line += " albedo=%s metallic=%.2f rough=%.2f emission=%s tex=%s" % [str(sm.albedo_color),
					sm.metallic, sm.roughness, str(sm.emission_enabled),
					(sm.albedo_texture.resource_path if sm.albedo_texture != null else "none")]
			print(line)
		## Blade profile along the longest local axis.
		var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var zmin := 1e9
		var zmax := -1e9
		for v in verts:
			zmin = minf(zmin, v.z)
			zmax = maxf(zmax, v.z)
		print("[VIS] blade z=", snappedf(zmin, 0.01), "..", snappedf(zmax, 0.01), " len=", snappedf(zmax - zmin, 0.001),
			" (local units) x world scale=", snappedf(sword.scale.x, 0.0001))
		for i in 6:
			var z0 := zmin + (zmax - zmin) * float(i) / 6.0
			var z1 := zmin + (zmax - zmin) * float(i + 1) / 6.0
			var w := 0.0
			var cnt := 0
			for v in verts:
				if v.z >= z0 and v.z <= z1:
					w = maxf(w, absf(v.x) * 2.0)
					cnt += 1
			print("[VIS]   slice ", snappedf((z0 + z1) * 0.5, 0.01), " width_local=", snappedf(w, 0.001),
				" width_m=", snappedf(w * sword.scale.x, 0.001), " verts=", cnt)
	print("[VIS] done")
	get_tree().quit()
