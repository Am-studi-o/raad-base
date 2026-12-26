extends SceneTree
func _init():
	print("has speed_scale=", ClassDB.class_has_property("AnimationTree", "speed_scale"), " mixer=", ClassDB.class_has_property("AnimationMixer","speed_scale"))
	quit()
