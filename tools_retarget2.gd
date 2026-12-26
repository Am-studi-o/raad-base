extends SceneTree
## Retarget the 121-clip MeleeLib onto a Mixamo body, doing all the maths in script.
## The old version read poses back from the Skeleton3D; that read-back is stale, so every clip came
## out at rest. Here the source world rotations are accumulated by hand from the rest transforms.

const SRC_SCENE := "res://assets/catalog/strong/hero_strong.glb"
const TGT_SCENE := "res://assets/characters/hero_barbarian-warrior.glb"
const LIB_PATH := "res://player/animation_libraries/MeleeLib.res"
const USE_BONE_LOCAL := false
const WRITE_DELTA := false
const OUT_PATH2 := "res://player/animation_libraries/MeleeLib_mx2.res"
const OUT_PATH := "res://player/animation_libraries/MeleeLib_mx.res"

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
var _order: Array = []            # source bone indices, parents first
var _s_rest_local: Array = []
var _s_rest_world: Array = []
var _t_rest_local: Array = []
var _t_rest_world: Array = []
var _hs_to_mx: Dictionary = {}    # source bone index -> clip bone name
var _mx_to_ti: Dictionary = {}    # clip bone name -> target bone index
var _t_order: Array = []
var _t_src: Array = []
var _c: Basis = Basis.IDENTITY


func _initialize() -> void:
	var s_root: Node = load(SRC_SCENE).instantiate()
	var t_root: Node = load(TGT_SCENE).instantiate()
	_src = s_root.find_children("*", "Skeleton3D", true, false)[0]
	_tgt = t_root.find_children("*", "Skeleton3D", true, false)[0]
	var lib: AnimationLibrary = load(LIB_PATH)
	print("[R2] src bones=%d tgt bones=%d clips=%d" % [_src.get_bone_count(), _tgt.get_bone_count(), lib.get_animation_list().size()])
	_build_orders()
	var mapped := 0
	for i in _src.get_bone_count():
		var nm := _src.get_bone_name(i)
		if MAP.has(nm):
			var mx: String = MAP[nm]
			var ti := _tgt.find_bone(mx)
			if ti >= 0:
				_hs_to_mx[i] = mx
				_mx_to_ti[mx] = ti
				mapped += 1
	# axis bridge: the two rigs' world rest orientations differ by a constant, taken from the hips
	var hi_s := _src.find_bone("hips_01")
	var hi_t := _tgt.find_bone("Hips")
	if hi_s >= 0 and hi_t >= 0:
		_c = (_t_rest_world[hi_t].basis) * (_s_rest_world[hi_s].basis).inverse()
		print("[R2] axis_bridge=%s" % str(_c))
	_t_src.resize(_tgt.get_bone_count())
	for j in _tgt.get_bone_count():
		_t_src[j] = -1
	for i in _hs_to_mx.keys():
		_t_src[_mx_to_ti[_hs_to_mx[i]]] = i
	print("[R2] mapped=%d" % mapped)
	var out := AnimationLibrary.new()
	var names: Array = lib.get_animation_list()
	names.sort()
	for nm2 in names:
		out.add_animation(String(nm2), _retarget(lib.get_animation(nm2)))
		print("[R2] clip %s" % nm2)
	var err := ResourceSaver.save(out, OUT_PATH)
	print("[R2] saved %s err=%d clips=%d" % [OUT_PATH, err, out.get_animation_list().size()])
	var out2 := AnimationLibrary.new()
	for nm3 in out.get_animation_list():
		var a3: Animation = out.get_animation(nm3).duplicate(true)
		for ti3 in a3.get_track_count():
			if a3.track_get_type(ti3) != Animation.TYPE_ROTATION_3D:
				continue
			var np3: NodePath = a3.track_get_path(ti3)
			var bn3 := String(np3.get_subname(np3.get_subname_count() - 1))
			var bj := _tgt.find_bone(bn3)
			if bj < 0:
				continue
			var rl: Quaternion = _t_rest_local[bj].basis.get_rotation_quaternion()
			for k3 in a3.track_get_key_count(ti3):
				a3.track_set_key_value(ti3, k3, rl.inverse() * (a3.track_get_key_value(ti3, k3) as Quaternion))
		out2.add_animation(nm3, a3)
	var err2 := ResourceSaver.save(out2, OUT_PATH2)
	print("[R2] saved %s err=%d" % [OUT_PATH2, err2])
	_verify(lib, out)
	s_root.free()
	t_root.free()
	quit(0)


func _build_orders() -> void:
	_order.clear()
	var done: Dictionary = {}
	var pending: Array = []
	for i in _src.get_bone_count():
		pending.append(i)
	while pending.size() > 0:
		var next: Array = []
		for i in pending:
			var p := _src.get_bone_parent(i)
			if p < 0 or done.has(p):
				done[i] = true
				_order.append(i)
			else:
				next.append(i)
		if next.size() == pending.size():
			for i in next:
				_order.append(i)
			break
		pending = next
	for i in _src.get_bone_count():
		_s_rest_local.append(_src.get_bone_rest(i))
		_t_rest_local.append(_tgt.get_bone_rest(i) if i < _tgt.get_bone_count() else Transform3D())
	_t_order.clear()
	for j in _tgt.get_bone_count():
		_t_order.append(j)
	# world rests, parents first
	_s_rest_world.resize(_src.get_bone_count())
	for i in _order:
		var p := _src.get_bone_parent(i)
		var m: Transform3D = _s_rest_local[i]
		if p >= 0:
			m = _s_rest_world[p] * m
		_s_rest_world[i] = m
	_t_rest_world.resize(_tgt.get_bone_count())
	for j in _t_order:
		var pj := _tgt.get_bone_parent(j)
		var mj: Transform3D = _t_rest_local[j]
		if pj >= 0:
			mj = _t_rest_world[pj] * mj
		_t_rest_world[j] = mj


func _retarget(a: Animation) -> Animation:
	var b := Animation.new()
	b.length = a.length
	b.loop_mode = a.loop_mode
	var rot_tracks: Dictionary = {}   # clip bone name -> track index
	for mx in _mx_to_ti.keys():
		var tr := b.add_track(Animation.TYPE_ROTATION_3D)
		b.track_set_path(tr, NodePath("Skeleton3D:%s" % mx))
		rot_tracks[mx] = tr
	# clip rotation tracks by bone name
	var clip_rot: Dictionary = {}
	for ti in a.get_track_count():
		if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var np: NodePath = a.track_get_path(ti)
		if np.get_subname_count() == 0:
			continue
		clip_rot[String(np.get_subname(np.get_subname_count() - 1))] = ti
	var fps := 30.0
	var n := int(maxf(1.0, a.length * fps))
	var s_world: Array = []
	s_world.resize(_src.get_bone_count())
	for f in n + 1:
		var t := minf(float(f) / fps, a.length)
		# source local rotations for this frame: clip value where mapped, else rest
		for i in _order:
			var q: Quaternion = _s_rest_local[i].basis.get_rotation_quaternion()
			if _hs_to_mx.has(i):
				var mx2: String = _hs_to_mx[i]
				if clip_rot.has(mx2):
					q = a.rotation_track_interpolate(clip_rot[mx2], t)
			var p := _src.get_bone_parent(i)
			var pw: Basis = Basis.IDENTITY if p < 0 else (s_world[p] as Basis)
			s_world[i] = pw * Basis(q)
		# world delta -> target world -> target local
		var t_world: Array = []
		t_world.resize(_tgt.get_bone_count())
		var t_local: Dictionary = {}
		for j in _t_order:
			var pw2: Basis = Basis.IDENTITY if _tgt.get_bone_parent(j) < 0 else (t_world[_tgt.get_bone_parent(j)] as Basis)
			var rest_w: Basis = _t_rest_world[j].basis
			var d: Basis = Basis.IDENTITY
			var si: int = _t_src[j]
			if si >= 0:
				if USE_BONE_LOCAL:
					# delta expressed in the bone's own rest frame: frame-agnostic, no axis bridge
					d = (_s_rest_world[si].basis).inverse() * (s_world[si] as Basis)
					var w2: Basis = (_t_rest_world[j].basis) * d
					t_world[j] = w2
					t_local[j] = (pw2.inverse() * w2).get_rotation_quaternion()
					continue
				d = _c * (s_world[si] as Basis) * (_s_rest_world[si].basis).inverse() * _c.inverse()
			var w: Basis = d * rest_w
			t_world[j] = w
			t_local[j] = (pw2.inverse() * w).get_rotation_quaternion()
		for mx3 in _mx_to_ti.keys():
			var j2: int = _mx_to_ti[mx3]
			b.rotation_track_insert_key(rot_tracks[mx3], t, t_local[j2])
	return b


func _find_src_for_target(j: int) -> int:
	var mx := _tgt.get_bone_name(j)
	for i in _hs_to_mx.keys():
		if String(_hs_to_mx[i]) == mx:
			return i
	return -1


func _verify(lib: AnimationLibrary, out: AnimationLibrary) -> void:
	for nm in ["Heavy1", "Slash1", "Sprint"]:
		var a: Animation = out.get_animation(nm)
		if a == null:
			continue
		var ti := -1
		for k in a.get_track_count():
			if String(a.track_get_path(k)).ends_with(":LeftHand"):
				ti = k
		if ti < 0:
			continue
		print("[R2] %s LeftHand@0.2=%s @0.5=%s @%.1f=%s" % [nm,
			_q(a.rotation_track_interpolate(ti, 0.2)),
			_q(a.rotation_track_interpolate(ti, 0.5)),
			a.length * 0.8, _q(a.rotation_track_interpolate(ti, a.length * 0.8))])


func _q(v: Quaternion) -> String:
	return "(%.3f,%.3f,%.3f,%.3f)" % [v.x, v.y, v.z, v.w]
