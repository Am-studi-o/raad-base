extends SceneTree
## Which skeleton does the mesh actually follow, and does a global pose change reach it?

var _f := 0
var ap: AnimationPlayer
var sk: Skeleton3D
var body: Node3D


func _initialize() -> void:
	body = load("res://assets/characters/hero_barbarian-warrior.glb").instantiate()
	get_root().add_child(body)
	var sks := body.find_children("*", "Skeleton3D", true, false)
	print("[B] skeleton_count=%d" % sks.size())
	for s in sks:
		print("[B] skel node=%s path=%s id=%d" % [s.name, str(body.get_path_to(s)), s.get_instance_id()])
	sk = sks[0]
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		print("[B] mesh=%s skeleton=%s skind=%d" % [String(mi.name), str(mi.skeleton), mi.skin.get_instance_id() if mi.skin else -1])
		var sp := mi.get_node_or_null(mi.skeleton)
		print("[B]   skeleton_resolves_to=%s same_as_sk=%s" % [str(sp), str(sp == sk)])
	var bi := sk.find_bone("LeftUpperArm")
	print("[B] bind global=%s" % _q(sk.get_bone_global_pose(bi).basis.get_rotation_quaternion()))
	sk.set_bone_pose_rotation(bi, Quaternion(0.0, 0.7071, 0.0, 0.7071))
	sk.force_update_all_bone_transforms()
	print("[B] after manual set global=%s" % _q(sk.get_bone_global_pose(bi).basis.get_rotation_quaternion()))
	var lib: AnimationLibrary = load("res://player/animation_libraries/MeleeLib.res")
	var a: Animation = lib.get_animation("Heavy1").duplicate(true)
	for ti in a.get_track_count():
		var np: NodePath = a.track_get_path(ti)
		if np.get_subname_count() == 0:
			continue
		a.track_set_path(ti, NodePath("%s:%s" % [String(body.get_path_to(sk)), String(np.get_subname(np.get_subname_count() - 1))]))
	ap = AnimationPlayer.new()
	body.add_child(ap)
	var l2 := AnimationLibrary.new()
	l2.add_animation("run", a)
	ap.add_animation_library("n", l2)
	ap.root_node = ap.get_path_to(body)
	ap.play("n/run")
	ap.seek(0.5, true)


func _process(_d: float) -> bool:
	_f += 1
	if _f == 6:
		var bi := sk.find_bone("LeftUpperArm")
		print("[B] anim pose=%s global=%s" % [_q(sk.get_bone_pose_rotation(bi)), _q(sk.get_bone_global_pose(bi).basis.get_rotation_quaternion())])
		return true
	return false


func _q(v: Quaternion) -> String:
	return "(%.4f,%.4f,%.4f,%.4f)" % [v.x, v.y, v.z, v.w]
