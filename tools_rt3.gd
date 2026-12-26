extends SceneTree
## Variant (a): the clip's rotation is a WORLD rotation for the bone, not a local one.
## Rebuild the local pose by walking the chain: local = world(parent)^-1 * world(bone).

const SRC := "res://assets/characters/hero_strong.glb"
const TGT := "res://assets/characters/hero_barbarian-warrior.glb"
const LIB := "res://player/animation_libraries/MeleeLib.res"
const OUT := "res://player/animation_libraries/MeleeLib_world.res"

const MAP := {
	"hips_01": "Hips", "spine_012": "Spine", "chest_013": "Chest", "neck_061": "Neck", "head_062": "Head",
	"L_shoulder_014": "LeftShoulder", "L_arm_015": "LeftUpperArm", "L_elbow_016": "LeftLowerArm", "L_wrist_017": "LeftHand",
	"R_shoulder_038": "RightShoulder", "R_arm_039": "RightUpperArm", "R_elbow_040": "RightLowerArm", "R_wrist_041": "RightHand",
	"L_leg_02": "LeftUpperLeg", "L_knee_03": "LeftLowerLeg", "L_anke_04": "LeftFoot", "L_foot_05": "LeftToes",
	"R_leg_07": "RightUpperLeg", "R_knee_08": "RightLowerLeg", "R_anke_09": "RightFoot", "R_foot_010": "RightToes",
}


func _initialize() -> void:
	var t: Node = load(TGT).instantiate()
	get_root().add_child(t)
	var sk: Skeleton3D = t.find_children("*", "Skeleton3D", true, false)[0]
	var lib: AnimationLibrary = load(LIB)
	var mx_to_j: Dictionary = {}
	for hs in MAP.keys():
		var j := sk.find_bone(MAP[hs])
		if j >= 0:
			mx_to_j[MAP[hs]] = j
	var order: Array = []
	for j2 in sk.get_bone_count():
		order.append(j2)
	var out := AnimationLibrary.new()
	var names: Array = lib.get_animation_list()
	names.sort()
	for nm in names:
		var a: Animation = lib.get_animation(nm)
		var b := Animation.new()
		b.length = a.length
		b.loop_mode = a.loop_mode
		var tracks: Dictionary = {}
		for mx in mx_to_j.keys():
			var tr := b.add_track(Animation.TYPE_ROTATION_3D)
			b.track_set_path(tr, NodePath("Skeleton3D:%s" % mx))
			tracks[mx] = tr
		var clip_rot: Dictionary = {}
		for ti in a.get_track_count():
			if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
				continue
			var np: NodePath = a.track_get_path(ti)
			if np.get_subname_count() == 0:
				continue
			clip_rot[String(np.get_subname(np.get_subname_count() - 1))] = ti
		var n := int(maxf(1.0, a.length * 30.0))
		for f in n + 1:
			var tt := minf(float(f) / 30.0, a.length)
			var world: Array = []
			world.resize(sk.get_bone_count())
			for j3 in order:
				var p := sk.get_bone_parent(j3)
				var rest_l: Transform3D = sk.get_bone_rest(j3)
				var pw: Basis = Basis.IDENTITY if p < 0 else (world[p] as Basis)
				var mx3 := sk.get_bone_name(j3)
				var w: Basis
				if clip_rot.has(mx3):
					w = Basis(a.rotation_track_interpolate(clip_rot[mx3], tt))
				else:
					w = pw * rest_l.basis
				world[j3] = w
				if tracks.has(mx3):
					b.rotation_track_insert_key(tracks[mx3], tt, (pw.inverse() * w).get_rotation_quaternion())
		out.add_animation(String(nm), b)
	var err := ResourceSaver.save(out, OUT)
	print("[R3] saved err=%d clips=%d" % [err, out.get_animation_list().size()])
	quit(0)
