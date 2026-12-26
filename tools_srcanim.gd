extends SceneTree
## What animations ship inside hero_strong.glb itself, and do their paths match its own bones?

func _initialize() -> void:
	var n: Node = load("res://assets/catalog/strong/hero_strong.glb").instantiate()
	get_root().add_child(n)
	var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
	print("[S] bones=%d first=%s" % [sk.get_bone_count(), sk.get_bone_name(0)])
	for ap in n.find_children("*", "AnimationPlayer", true, false):
		var lst: Array = (ap as AnimationPlayer).get_animation_list()
		print("[S] player=%s clips=%d" % [ap.name, lst.size()])
		if lst.size() > 0:
			var a: Animation = (ap as AnimationPlayer).get_animation(lst[0])
			print("[S] first=%s tracks=%d path0=%s" % [lst[0], a.get_track_count(), str(a.track_get_path(0))])
			var np: NodePath = a.track_get_path(0)
			if np.get_subname_count() > 0:
				var bn := String(np.get_subname(np.get_subname_count() - 1))
				print("[S] bone %s exists=%d" % [bn, sk.find_bone(bn)])
	quit(0)
