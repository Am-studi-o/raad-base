extends SceneTree
func _init() -> void:
	var lib: AnimationLibrary = load("res://player/animation_libraries/MeleeLib.res")
	var a: Animation = lib.get_animation("root-HeavyRunning")
	for t in a.get_track_count():
		if a.track_get_type(t) == Animation.TYPE_POSITION_3D and str(a.track_get_path(t)).contains(":Root"):
			print("[RP3] interp=%d loop=%d len=%.4f keys=%d" % [a.track_get_interpolation_type(t), a.loop_mode, a.length, a.track_get_key_count(t)])
			## integrate the curve at 60 Hz to get the real travelled distance per loop
			var total := 0.0
			var prev: Vector3 = a.position_track_interpolate(t, 0.0)
			var steps := 120
			for i in range(1, steps + 1):
				var tt := a.length * float(i) / float(steps)
				var cur: Vector3 = a.position_track_interpolate(t, tt)
				total += Vector2(cur.z - prev.z, cur.x - prev.x).length()
				prev = cur
			print("[RP3] integrated_travel=%.4f over %.4f s => %.3f m/s" % [total, a.length, total / a.length])
	quit()
