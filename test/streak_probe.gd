extends Node3D
## What is the long thin line coming off the hand? Measure the sword model itself and the streak mesh.

var player: CharacterBody3D

func _ready() -> void:
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	await get_tree().process_frame
	await get_tree().process_frame
	var sword := player.find_child("Sword", true, false)
	if sword != null:
		for n in (sword as Node).find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var la: AABB = mi.get_aabb()
			print("[STREAK] sword part ", mi.name, " local_aabb size=", la.size, " longest=",
				snappedf(maxf(la.size.x, maxf(la.size.y, la.size.z)), 0.001),
				" scale=", mi.global_transform.basis.get_scale())
	var streak := player.find_child("WeaponStreak", true, false)
	if streak != null:
		var si := streak as MeshInstance3D
		print("[STREAK] WeaponStreak visible=", si.visible, " mesh=", si.mesh, " local_aabb=",
			(si.get_aabb().size if si.mesh != null else Vector3.ZERO),
			" global_aabb=", (si.global_transform * si.get_aabb()).size)
		print("[STREAK] streak script props: ", si.get_property_list().filter(func(p): return String(p.name).find("streak") >= 0 or String(p.name).find("trail") >= 0))
	print("[STREAK] done")
	get_tree().quit()
