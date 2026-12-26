extends Node3D
## Blade proportions: how wide is the blade along its length, and how does that compare with a real
## greatsword (blade ~9-11 cm wide at the base, ~1.1-1.4 m long)?

var player: CharacterBody3D

func _ready() -> void:
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	await get_tree().process_frame
	var sword := player.find_child("Sword", true, false)
	if sword == null:
		print("[BLADE] no sword"); get_tree().quit(); return
	for n in (sword as Node).find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			if verts.size() == 0:
				continue
			var zmin := 1e9
			var zmax := -1e9
			for v in verts:
				zmin = minf(zmin, v.z)
				zmax = maxf(zmax, v.z)
			print("[BLADE] ", mi.name, " surf=", s, " verts=", verts.size(), " z=", snappedf(zmin, 0.01),
				"..", snappedf(zmax, 0.01), " len=", snappedf(zmax - zmin, 0.001), " m")
			## Width (x) per slice along z.
			var slices := 10
			for i in slices:
				var z0 := zmin + (zmax - zmin) * float(i) / float(slices)
				var z1 := zmin + (zmax - zmin) * float(i + 1) / float(slices)
				var wmax := 0.0
				var tmax := 0.0
				var count := 0
				for v in verts:
					if v.z < z0 or v.z > z1:
						continue
					count += 1
					wmax = maxf(wmax, absf(v.x) * 2.0)
					tmax = maxf(tmax, absf(v.y) * 2.0)
				print("[BLADE]   slice z=", snappedf((z0 + z1) * 0.5, 0.01), " width=", snappedf(wmax, 0.001),
					" m thickness=", snappedf(tmax, 0.001), " m verts=", count)
	print("[BLADE] done")
	get_tree().quit()
