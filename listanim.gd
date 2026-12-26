extends SceneTree
func _init():
	var lib = load("res://player/animation_libraries/MeleeLib.res")
	if lib != null:
		var names = lib.get_animation_list()
		print("MELEELIB count=", names.size())
		print("MELEELIB names=", names)
	var ps = load("res://assets/catalog/strong/hero_strong.glb")
	if ps != null:
		var n = ps.instantiate()
		var ap = n.find_child("AnimationPlayer", true, false)
		if ap != null:
			print("HERO count=", ap.get_animation_list().size(), " names=", ap.get_animation_list())
	quit()
