extends SceneTree
func _init() -> void:
	var lib: AnimationLibrary = load("res://player/animation_libraries/MeleeLib.res")
	for nm in ["root-HeavyRunning", "root-HeavyWalking"]:
		var a: Animation = lib.get_animation(nm)
		print("[RP2] %s length=%.4f" % [nm, a.length])
		for t in a.get_track_count():
			if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).contains(":Root"):
				var n := a.track_get_key_count(t)
				var line := "   keys=%d: " % n
				for k in n:
					line += "t=%.4f z=%.4f | " % [a.track_get_key_time(t, k), a.track_get_key_value(t, k).z]
				print(line)
	quit()
