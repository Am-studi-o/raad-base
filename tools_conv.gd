extends SceneTree
## Establish the composition convention: is Skeleton3D's bone pose absolute-local or a delta from rest?

func _initialize() -> void:
	var body: Node3D = load("res://assets/characters/hero_barbarian-warrior.glb").instantiate()
	get_root().add_child(body)
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var bi := sk.find_bone("LeftUpperArm")
	var rq := sk.get_bone_rest(bi).basis.get_rotation_quaternion()
	print("[C] rest_q=%s" % _q(rq))
	print("[C] global_at_rest=%s" % _q(sk.get_bone_global_pose(bi).basis.get_rotation_quaternion()))
	sk.set_bone_pose_rotation(bi, Quaternion.IDENTITY)
	sk.force_update_all_bone_transforms()
	print("[C] global_after_pose_identity=%s" % _q(sk.get_bone_global_pose(bi).basis.get_rotation_quaternion()))
	sk.set_bone_pose_rotation(bi, rq)
	sk.force_update_all_bone_transforms()
	print("[C] global_after_pose_rest=%s" % _q(sk.get_bone_global_pose(bi).basis.get_rotation_quaternion()))
	# names actually present
	var names: Array[String] = []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
	print("[C] bone_names=%s" % str(names))
	# ground truth: an imported clip on its own rig
	var cat: Node3D = load("res://assets/characters/cat_04.glb").instantiate()
	get_root().add_child(cat)
	var sk2: Skeleton3D = cat.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = cat.find_children("*", "AnimationPlayer", true, false)[0]
	var an: String = ap.get_animation_list()[0]
	var a: Animation = ap.get_animation(an)
	print("[C] cat anim=%s len=%.2f tracks=%d bones=%d" % [an, a.length, a.get_track_count(), sk2.get_bone_count()])
	var seen := 0
	for ti in a.get_track_count():
		var np: NodePath = a.track_get_path(ti)
		if np.get_subname_count() == 0 or a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var bn := String(np.get_subname(np.get_subname_count() - 1))
		var b2 := sk2.find_bone(bn)
		if b2 < 0 or seen >= 5:
			continue
		seen += 1
		var rq2 := sk2.get_bone_rest(b2).basis.get_rotation_quaternion()
		print("[C] cat %s rest=%s track@0.5=%s" % [bn, _q(rq2), _q(a.rotation_track_interpolate(ti, a.length * 0.5))])
	quit(0)


func _q(v: Quaternion) -> String:
	return "(%.4f,%.4f,%.4f,%.4f)" % [v.x, v.y, v.z, v.w]
