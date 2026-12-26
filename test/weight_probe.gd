extends Node3D
## Which bones actually drive the shoulder armour? The pauldron swinging away from the body during the
## attack is a weight question, not an animation question.

var player: CharacterBody3D

func _ready() -> void:
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	await get_tree().process_frame
	var sk: Skeleton3D = null
	for n in player.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
		break
	if sk == null:
		print("[WEIGHT] no skeleton"); get_tree().quit(); return
	var arm_bones := {}
	for i in sk.get_bone_count():
		var bn := sk.get_bone_name(i)
		if bn.find("arm_") >= 0 or bn.find("shoulder") >= 0 or bn.find("elbow") >= 0:
			arm_bones[i] = bn
	print("[WEIGHT] arm/shoulder bones: ", arm_bones)
	var meshes := player.find_children("*", "MeshInstance3D", true, false)
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		var total := 0
		var on_arm := 0
		var on_chest := 0
		var by_bone := {}
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var bones = arr[Mesh.ARRAY_BONES]
			var weights = arr[Mesh.ARRAY_WEIGHTS]
			if bones == null or weights == null:
				continue
			var verts = arr[Mesh.ARRAY_VERTEX]
			var nv: int = (verts as PackedVector3Array).size()
			var per_vert: int = (bones as PackedInt32Array).size() / nv if nv > 0 else 0
			for v in nv:
				total += 1
				var best := -1
				var bw := -1.0
				for k in per_vert:
					var w: float = weights[v * per_vert + k]
					if w > bw:
						bw = w
						best = bones[v * per_vert + k]
				if arm_bones.has(best):
					on_arm += 1
					var bn := String(arm_bones[best])
					by_bone[bn] = int(by_bone.get(bn, 0)) + 1
		print("[WEIGHT] mesh=", mi.name, " verts=", total, " dominant on arm/shoulder bones=", on_arm)
		var parts := []
		for k in by_bone.keys():
			parts.append("%s=%d" % [k, by_bone[k]])
		print("[WEIGHT] ", mi.name, " breakdown: ", ", ".join(parts))
	print("[WEIGHT] done")
	get_tree().quit()
