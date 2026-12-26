extends SceneTree
## Compare a body's bone rest rotations against the clip's stored local rotations.
## Prints the numbers needed to decide how a Mixamo clip must be applied to a Godot skeleton.

func _initialize() -> void:
	var body: Node3D = load("res://assets/characters/hero_barbarian-warrior.glb").instantiate()
	get_root().add_child(body)
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	print("[D] bones=%d" % sk.get_bone_count())
	var lib: AnimationLibrary = load("res://player/animation_libraries/MeleeLib.res")
	var anim: Animation = lib.get_animation("Heavy1")
	var probe := ["Hips", "Spine", "Chest", "LeftUpperArm", "LeftLowerArm", "LeftHand", "LeftUpLeg", "Head", "Weapon"]
	for bn in probe:
		var bi := sk.find_bone(bn)
		if bi < 0:
			print("[D] %s MISSING" % bn)
			continue
		var rq := sk.get_bone_rest(bi).basis.get_rotation_quaternion()
		var ro := sk.get_bone_rest(bi).origin
		print("[D] %s rest_q=%s rest_o=%s parent=%s" % [bn, _f(rq), _f(ro), sk.get_bone_name(sk.get_bone_parent(bi))])
	# clip values
	for ti in anim.get_track_count():
		var np: NodePath = anim.track_get_path(ti)
		if np.get_subname_count() == 0:
			continue
		var bn2 := String(np.get_subname(np.get_subname_count() - 1))
		if not probe.has(bn2):
			continue
		var tt := anim.track_get_type(ti)
		if tt == Animation.TYPE_ROTATION_3D:
			print("[D] CLIP %s ROT@0.5=%s" % [bn2, _f(anim.rotation_track_interpolate(ti, 0.5))])
		elif tt == Animation.TYPE_POSITION_3D:
			print("[D] CLIP %s POS@0.5=%s" % [bn2, _f(anim.position_track_interpolate(ti, 0.5))])
	print("[D] clip_len=%.3f tracks=%d" % [anim.length, anim.get_track_count()])
	quit(0)


func _f(v) -> String:
	if v is Quaternion:
		return "(%.4f,%.4f,%.4f,%.4f)" % [v.x, v.y, v.z, v.w]
	if v is Vector3:
		return "(%.3f,%.3f,%.3f)" % [v.x, v.y, v.z]
	return str(v)
