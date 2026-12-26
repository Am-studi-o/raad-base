extends SceneTree
## Are the Mixamo bodies' bone rest orientations the same, and do the clips agree with any of them?

const BODIES := [
	"res://assets/characters/hero_barbarian-warrior.glb",
	"res://assets/characters/hero_t.glb",
	"res://assets/characters/ht_human-warrior-tpose.glb",
	"res://assets/characters/hero_medieval-knight.glb",
]
const PROBE := ["Hips", "Spine", "Chest", "LeftUpperArm", "LeftLowerArm", "LeftUpLeg", "LeftUpperLeg"]


func _initialize() -> void:
	var rows: Dictionary = {}
	for p in BODIES:
		var n: Node = load(p).instantiate()
		get_root().add_child(n)
		var sk: Skeleton3D = n.find_children("*", "Skeleton3D", true, false)[0]
		var line := ""
		for bn in PROBE:
			var bi := sk.find_bone(bn)
			if bi < 0:
				continue
			var q := sk.get_bone_rest(bi).basis.get_rotation_quaternion()
			line += "%s=%s " % [bn, _q(q)]
		print("[RC] %s bones=%d %s" % [p.get_file(), sk.get_bone_count(), line])
		n.free()
	var lib: AnimationLibrary = load("res://player/animation_libraries/MeleeLib.res")
	var names: Array = lib.get_animation_list()
	var pick := ""
	for nm in names:
		if String(nm).to_lower().contains("idle"):
			pick = String(nm)
			break
	if pick == "":
		pick = String(names[0])
	var a: Animation = lib.get_animation(pick)
	var line2 := ""
	for bn2 in PROBE:
		for ti in a.get_track_count():
			if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
				continue
			var np: NodePath = a.track_get_path(ti)
			if np.get_subname_count() == 0:
				continue
			if String(np.get_subname(np.get_subname_count() - 1)) != bn2:
				continue
			line2 += "%s@0=%s " % [bn2, _q(a.rotation_track_interpolate(ti, 0.0))]
			break
	print("[RC] clip %s len=%.2f %s" % [pick, a.length, line2])
	quit(0)


func _q(v: Quaternion) -> String:
	return "(%.3f,%.3f,%.3f,%.3f)" % [v.x, v.y, v.z, v.w]
