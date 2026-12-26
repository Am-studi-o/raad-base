extends SceneTree
## Does the native AnimationPlayer actually drive the skeleton? Print pose vs rest, and whether
## the rewritten track paths resolve from the player's root node.

var _f := 0
var ap: AnimationPlayer
var sk: Skeleton3D
var body: Node3D


func _initialize() -> void:
	body = load("res://assets/characters/hero_barbarian-warrior.glb").instantiate()
	get_root().add_child(body)
	sk = body.find_children("*", "Skeleton3D", true, false)[0]
	print("[N] skel=%s parent=%s" % [sk.name, sk.get_parent().name])
	var lib: AnimationLibrary = load("res://player/animation_libraries/MeleeLib.res")
	var a: Animation = lib.get_animation("Heavy1").duplicate(true)
	var skrel := "GeneralSkeleton/Skeleton3D"
	for ti in a.get_track_count():
		var np: NodePath = a.track_get_path(ti)
		if np.get_subname_count() == 0:
			continue
		a.track_set_path(ti, NodePath("%s:%s" % [skrel, String(np.get_subname(np.get_subname_count() - 1))]))
	print("[N] track0=%s track1=%s" % [str(a.track_get_path(0)), str(a.track_get_path(1))])
	ap = AnimationPlayer.new()
	body.add_child(ap)
	var l2 := AnimationLibrary.new()
	l2.add_animation("run", a)
	ap.add_animation_library("n", l2)
	ap.root_node = ap.get_path_to(body)
	print("[N] root_node=%s" % str(ap.root_node))
	var np0: NodePath = a.track_get_path(0)
	var node_only := NodePath(skrel)
	print("[N] resolves=%s" % str(body.get_node_or_null(node_only)))
	ap.play("n/run")
	ap.seek(0.5, true)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 5:
		var bi := sk.find_bone("LeftUpperArm")
		print("[N] playing=%s pos=%.3f pose_q=%s rest_q=%s" % [ap.is_playing(), ap.current_animation_position, _q(sk.get_bone_pose_rotation(bi)), _q(sk.get_bone_rest(bi).basis.get_rotation_quaternion())])
		print("[N] hips_pose=%s hips_rest=%s" % [_q(sk.get_bone_pose_rotation(sk.find_bone("Hips"))), _q(sk.get_bone_rest(sk.find_bone("Hips")).basis.get_rotation_quaternion())])
		return true
	return false


func _q(v: Quaternion) -> String:
	return "(%.4f,%.4f,%.4f,%.4f)" % [v.x, v.y, v.z, v.w]
