extends SceneTree
## Retarget every clip authored on hero_strong's 65-joint rig onto a Mixamo-named humanoid.
## Rotation only: the target keeps its own rest translations, so the character's proportions are its
## own. Bones are written parent-first, so each child reads an already-updated parent.

const SRC_SCENE := "res://assets/characters/cat_04.glb"
const TGT_SCENE := "res://assets/characters/hero_raad.glb"
const LIB_PATH := "res://player/animation_libraries/MeleeLib.res"
const OUT_PATH := "res://player/animation_libraries/MeleeLib_raad.res"

const MAP := {
	"_rootJoint": "Root", "hips_01": "Hips", "spine_012": "Spine", "chest_013": "Chest",
	"neck_061": "Neck", "head_062": "Head",
	"L_shoulder_014": "LeftShoulder", "L_arm_015": "LeftUpperArm", "L_elbow_016": "LeftLowerArm", "L_wrist_017": "LeftHand",
	"L_thumb1_018": "LeftThumbMetacarpal", "L_thumb2_019": "LeftThumbProximal", "L_thumb3_020": "LeftThumbDistal",
	"L_point1_034": "LeftIndexProximal", "L_point2_035": "LeftIndexIntermediate", "L_point3_036": "LeftIndexDistal",
	"L_middle1_030": "LeftMiddleProximal", "L_middle2_031": "LeftMiddleIntermediate", "L_middle3_032": "LeftMiddleDistal",
	"L_ring1_026": "LeftRingProximal", "L_ring2_027": "LeftRingIntermediate", "L_ring3_028": "LeftRingDistal",
	"L_pink1_022": "LeftLittleProximal", "L_pink2_023": "LeftLittleIntermediate", "L_pink3_024": "LeftLittleDistal",
	"R_shoulder_038": "RightShoulder", "R_arm_039": "RightUpperArm", "R_elbow_040": "RightLowerArm", "R_wrist_041": "RightHand",
	"R_thumb1_042": "RightThumbMetacarpal", "R_thumb2_043": "RightThumbProximal", "R_thumb3_044": "RightThumbDistal",
	"R_point1_057": "RightIndexProximal", "R_point2_058": "RightIndexIntermediate", "R_point3_059": "RightIndexDistal",
	"R_middle1_053": "RightMiddleProximal", "R_middle2_054": "RightMiddleIntermediate", "R_middle3_055": "RightMiddleDistal",
	"R_ring1_049": "RightRingProximal", "R_ring2_050": "RightRingIntermediate", "R_ring3_051": "RightRingDistal",
	"R_pink1_045": "RightLittleProximal", "R_pink2_046": "RightLittleIntermediate", "R_pink3_047": "RightLittleDistal",
	"L_leg_02": "LeftUpperLeg", "L_knee_03": "LeftLowerLeg", "L_anke_04": "LeftFoot", "L_foot_05": "LeftToes",
	"R_leg_07": "RightUpperLeg", "R_knee_08": "RightLowerLeg", "R_anke_09": "RightFoot", "R_foot_010": "RightToes",
}

var _src: Skeleton3D
var _tgt: Skeleton3D
var _pairs: Array = []          # [src_idx, tgt_idx]
var _order: Array = []          # tgt indices, parents first
var _src_rest: Array = []
var _tgt_rest: Array = []


func _initialize() -> void:
	var src_root: Node = load(SRC_SCENE).instantiate()
	var tgt_root: Node = load(TGT_SCENE).instantiate()
	_src = src_root.find_children("*", "Skeleton3D", true, false)[0]
	_tgt = tgt_root.find_children("*", "Skeleton3D", true, false)[0]
	var lib: AnimationLibrary = load(LIB_PATH)
	print("[RT] src bones=%d tgt bones=%d clips=%d" % [_src.get_bone_count(), _tgt.get_bone_count(), lib.get_animation_list().size()])
	var used: Dictionary = {}
	## Both rigs are Mixamo-named, so the map is the intersection of the bone names.
	for j in _tgt.get_bone_count():
		var tn := _tgt.get_bone_name(j)
		var si2 := _src.find_bone(tn)
		if si2 < 0:
			continue
		_pairs.append([si2, j])
		used[j] = true
	var missing: Array = []
	for j in _tgt.get_bone_count():
		if not used.has(j):
			missing.append(_tgt.get_bone_name(j))
	print("[RT] mapped=%d target bones left at rest: %s" % [_pairs.size(), str(missing)])
	for i in _src.get_bone_count():
		_src_rest.append(_src.get_bone_global_rest(i))
	for j in _tgt.get_bone_count():
		_tgt_rest.append(_tgt.get_bone_global_rest(j))
	_order.clear()
	for j in _tgt.get_bone_count():
		_order.append(j)
	var out := AnimationLibrary.new()
	var names: Array = lib.get_animation_list()
	names.sort()
	for nm in names:
		var a: Animation = lib.get_animation(nm)
		var b: Animation = _retarget(a, String(nm))
		out.add_animation(String(nm), b)
	var err := ResourceSaver.save(out, OUT_PATH)
	print("[RT] saved %s err=%d clips=%d" % [OUT_PATH, err, out.get_animation_list().size()])
	src_root.free()
	tgt_root.free()
	quit(0)


func _retarget(a: Animation, nm: String) -> Animation:
	var b := Animation.new()
	b.length = a.length
	b.loop_mode = a.loop_mode
	var fps := 30.0
	var n := int(maxf(1.0, a.length * fps))
	var tracks: Dictionary = {}
	for p in _pairs:
		var ti: int = p[1]
		var path := NodePath("Skeleton3D:%s" % _tgt.get_bone_name(ti))
		var tr := b.add_track(Animation.TYPE_ROTATION_3D)
		b.track_set_path(tr, path)
		tracks[ti] = tr
	var pos_tracks: Dictionary = {}
	for nm2 in ["Root", "Hips"]:
		var ti2 := _tgt.find_bone(nm2)
		if ti2 < 0:
			continue
		var trp := b.add_track(Animation.TYPE_POSITION_3D)
		b.track_set_path(trp, NodePath("Skeleton3D:%s" % nm2))
		pos_tracks[ti2] = trp
	if false:
		for ti0 in mini(4, a.get_track_count()):
			print("[RTPATH] %d type=%d path=%s subnames=%d" % [ti0, a.track_get_type(ti0), str(a.track_get_path(ti0)), a.track_get_path(ti0).get_subname_count()])
	var src_anim: AnimationPlayer = null
	for f in n + 1:
		var t := float(f) / fps
		if t > a.length:
			t = a.length
		## Pose the source skeleton at time t straight from its own tracks.
		for i in _src.get_bone_count():
			_src.set_bone_pose_rotation(i, _src_rest[i].basis.get_rotation_quaternion())
			_src.set_bone_pose_position(i, _src_rest[i].origin)
		for ti3 in a.get_track_count():
			var ty := a.track_get_type(ti3)
			if ty != Animation.TYPE_ROTATION_3D and ty != Animation.TYPE_POSITION_3D:
				continue
			var np: NodePath = a.track_get_path(ti3)
			var bn := ""
			if np.get_subname_count() > 0:
				bn = String(np.get_subname(np.get_subname_count() - 1))
			var bi: int = _src.find_bone(bn)
			if bi < 0:
				continue
			if ty == Animation.TYPE_ROTATION_3D:
				_src.set_bone_pose_rotation(bi, a.rotation_track_interpolate(ti3, t))
			else:
				_src.set_bone_pose_position(bi, a.position_track_interpolate(ti3, t))
		_src.force_update_all_bone_transforms()
		if false:
			var si_dbg := _src.find_bone("L_arm_015")
			print("[RTDBG] src_pose=%s rest=%s local=%s" % [str(_src.get_bone_global_pose(si_dbg).basis.get_rotation_quaternion()), str(_src_rest[si_dbg].basis.get_rotation_quaternion()), str(_src.get_bone_pose_rotation(si_dbg))])
		## Push the source's armature-space rotation delta onto the target, parents first.
		for j in _order:
			var pj := _tgt.get_bone_parent(j)
			if pj >= 0:
				_tgt.set_bone_global_pose(j, _tgt.get_bone_global_pose(j))
		var delta: Dictionary = {}
		for p in _pairs:
			var si: int = p[0]
			var ti: int = p[1]
			var d: Basis = (_src.get_bone_global_pose(si).basis as Basis) * (_src_rest[si].basis as Basis).inverse()
			delta[ti] = d
		for j in _order:
			if not delta.has(j):
				continue
			var gb: Basis = (delta[j] as Basis) * (_tgt_rest[j].basis as Basis)
			_tgt.set_bone_global_pose(j, Transform3D(gb.orthonormalized(), _tgt_rest[j].origin))
		_tgt.force_update_all_bone_transforms()
		for p in _pairs:
			var ti4: int = p[1]
			b.rotation_track_insert_key(tracks[ti4], t, _tgt.get_bone_pose_rotation(ti4))
		for ti5 in pos_tracks.keys():
			b.position_track_insert_key(pos_tracks[ti5], t, _tgt.get_bone_pose_position(ti5))
	print("[RT] %-24s len=%.2fs frames=%d tracks=%d" % [nm, a.length, n + 1, b.get_track_count()])
	return b
