extends SceneTree

# Loads the player scene headless and prints what the animation actually binds to: the skeleton
# node name the clips address, the AnimationPlayer's libraries, and whether the state tree's
# animation player path resolves. Temporary CI scaffolding.

func _init() -> void:
	var ps := load("res://player/player_charbody3d.tscn") as PackedScene
	if ps == null:
		print("[PLAYER] cannot load player scene")
		quit(1)
		return
	var root := ps.instantiate()
	get_root().add_child(root)
	_dump(root, 0)
	var skels := root.find_children("*", "Skeleton3D", true, false)
	for sk in skels:
		print("[PLAYER] skeleton node=%s path=%s bones=%d first=%s" % [sk.name, str(root.get_path_to(sk)), sk.get_bone_count(), str(sk.get_bone_name(0))])
		print("[PLAYER] unique_in_owner=%s owner=%s" % [str(sk.unique_name_in_owner), str(sk.owner)])
	var aps := root.find_children("*", "AnimationPlayer", true, false)
	for ap in aps:
		var libs := []
		for k in ap.get_animation_library_list():
			var lib := ap.get_animation_library(k)
			libs.append("%s:%d" % [k, lib.get_animation_list().size()])
		print("[PLAYER] anim_player=%s root_node=%s libs=%s has_MeleeLib_LightIdle=%s" % [str(root.get_path_to(ap)), str(ap.root_node), str(libs), str(ap.has_animation("MeleeLib/LightIdle"))])
		var first := ""
		if ap.has_animation("MeleeLib/LightIdle"):
			var a := ap.get_animation("MeleeLib/LightIdle")
			if a.get_track_count() > 0:
				first = str(a.track_get_path(0))
			print("[PLAYER] LightIdle tracks=%d first_track=%s" % [a.get_track_count(), first])
	var trees := root.find_children("*", "AnimationTree", true, false)
	for t in trees:
		print("[PLAYER] tree=%s active=%s root_node=%s anim_player=%s" % [str(root.get_path_to(t)), str(t.active), str(t.root_node), str(t.get("anim_player"))])
	print("[PLAYER] done")
	quit()
