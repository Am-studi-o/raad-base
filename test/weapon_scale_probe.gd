extends Node3D
## How big is the weapon in the hero's hand, in metres, next to a 1.97 m hero?

var player: CharacterBody3D

func _ready() -> void:
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	## Hero box without attachments: the skinned body mesh only.
	var hero_box := AABB()
	var have := false
	for n in player.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		hero_box = b if not have else hero_box.merge(b)
		have = true
	print("[WSCALE] hero body box size=", hero_box.size, " height=", snappedf(hero_box.size.y, 0.001), " m")
	## Everything parented under the weapon system and the hands.
	for path in ["WeaponSystem", "EquipmentSystem", "GadgetSystem"]:
		var root := player.get_node_or_null(path)
		if root == null:
			continue
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var b: AABB = mi.global_transform * mi.get_aabb()
			var long_axis: float = maxf(b.size.x, maxf(b.size.y, b.size.z))
			print("[WSCALE] ", path, "/", mi.name, " box=", b.size, " longest=", snappedf(long_axis, 0.001),
				" m ratio_to_hero=", snappedf(long_axis / maxf(hero_box.size.y, 0.001), 2.0),
				" world_scale=", mi.global_transform.basis.get_scale())
	## Socket scale chain for the sword.
	var sword := player.find_child("Sword", true, false)
	if sword != null:
		var node: Node = sword
		var chain := []
		while node != null and node != player:
			if node is Node3D:
				chain.append("%s=%s" % [node.name, (node as Node3D).scale])
			node = node.get_parent()
		print("[WSCALE] sword scale chain: ", " <- ".join(chain))
	print("[WSCALE] done")
	get_tree().quit()
