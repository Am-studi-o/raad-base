extends Node3D
## Is the weapon streak ribbon drawing while the hero is just walking?

var player: CharacterBody3D

func _ready() -> void:
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	var hb := player.get_node_or_null("HeroBind")
	if hb != null:
		hb.set("_solo_clip", "walk")
		hb.set("_hero_clip", "walk")
	var streak := player.find_child("WeaponStreak", true, false) as MeshInstance3D
	if streak == null:
		print("[STREAKS] no WeaponStreak"); get_tree().quit(); return
	for i in 6:
		await get_tree().create_timer(0.5).timeout
		var verts := 0
		if streak.mesh != null:
			for s in streak.mesh.get_surface_count():
				verts += (streak.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		print("[STREAKS] t=", snappedf(float(i) * 0.5 + 0.5, 0.1), " emitting=", streak.get("emitting"),
			" visible=", streak.visible, " mesh_verts=", verts,
			" global_aabb=", (streak.global_transform * streak.get_aabb()).size)
	print("[STREAKS] done")
	get_tree().quit()
