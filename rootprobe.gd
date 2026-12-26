extends SceneTree
func _init() -> void:
	var lib: AnimationLibrary = load("res://player/animation_libraries/MeleeLib.res")
	if lib == null:
		print("[RP] no lib"); quit(); return
	for nm in ["root-HeavyWalking", "root-HeavyRunning", "root-Sprint"]:
		if not lib.has_animation(nm):
			print("[RP] missing ", nm); continue
		var a: Animation = lib.get_animation(nm)
		var out := "[RP] %s len=%.3f tracks=%d" % [nm, a.length, a.get_track_count()]
		for t in a.get_track_count():
			var path := str(a.track_get_path(t))
			var ty := a.track_get_type(t)
			if ty == Animation.TYPE_POSITION_3D and (path.to_lower().contains("root") or path.to_lower().contains("hip")):
				var n := a.track_get_key_count(t)
				var p0: Vector3 = a.track_get_key_value(t, 0)
				var p1: Vector3 = a.track_get_key_value(t, n - 1)
				out += "\n    %s n=%d first=%s last=%s delta=%.4f" % [path, n, str(p0), str(p1), (p1 - p0).length()]
		print(out)
	quit()
