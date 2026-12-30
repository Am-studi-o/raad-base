extends SceneTree
## Retarget CMU mocap (BVH) onto the hero rig and save it as an AnimationLibrary the game loads
## instead of the Mixamo-derived clips.
##
##   godot --headless --path . --script tools_cmu_retarget.gd [-- --clip=walk]
##
## Source: CMU Graphics Lab Motion Capture Database (mocap.cs.cmu.edu), Bruce Hahne's
## MotionBuilder-friendly BVH conversion (120 fps, T-pose on frame 0). Free to use.
##
## The retarget transfers WORLD rotations, not local ones: the source's world rotation of a joint,
## expressed relative to that joint's own T-pose, is applied to the hero bone's own rest frame. Both
## rigs are therefore compared in a T-pose, which is what keeps the hero's A-pose bind from stacking
## onto the mocap's arm angles (that is what read as a twisted arm).

const HERO := "res://assets/catalog/strong/hero_strong.glb"
const OUT := "res://player/animation_libraries/CmuLib.res"
const FPS := 30.0

## clip -> [bvh, first frame, frames, loop]. Frame numbers are 120 fps source frames. The loop
## segment of each locomotion clip is the pair (start, length) whose pose best matches itself one
## cycle later, measured over hip-relative joint positions.
const CLIPS := [
	["idle", "res://assets/mocap/cmu/77_02.bvh", 104, 180, true],
	["walk", "res://assets/mocap/cmu/02_01.bvh", 106, 133, true],
	["run", "res://assets/mocap/cmu/09_02.bvh", 20, 89, true],
	["attack_slash", "res://assets/mocap/cmu/02_07.bvh", 1380, 120, false],
	["attack_heavy", "res://assets/mocap/cmu/02_08.bvh", 1080, 120, false],
]

## hero bone -> cmu joint. The hero's 65 joints carry authored names (hips_01, L_knee_03, ...); the
## finger ends (Joint_3_*) and the prop bones (Maul, dagger) have no mocap counterpart and keep their
## rest pose. CMU has one joint per finger chain, so the hero's fingers are left at rest too.
const BONES := {
	"hips_01": "Hips",
	"spine_012": "Spine",
	"chest_013": "Spine1",
	"neck_061": "Neck",
	"head_062": "Head",
	"L_shoulder_014": "LeftShoulder",
	"L_arm_015": "LeftArm",
	"L_elbow_016": "LeftForeArm",
	"L_wrist_017": "LeftHand",
	"R_shoulder_038": "RightShoulder",
	"R_arm_039": "RightArm",
	"R_elbow_040": "RightForeArm",
	"R_wrist_041": "RightHand",
	"L_leg_02": "LeftUpLeg",
	"L_knee_03": "LeftLeg",
	"L_anke_04": "LeftFoot",
	"L_foot_05": "LeftToeBase",
	"R_leg_07": "RightUpLeg",
	"R_knee_08": "RightLeg",
	"R_anke_09": "RightFoot",
	"R_foot_010": "RightToeBase",
}

var _skel: Skeleton3D
var _bones: Array = []            # hero bone names in skeleton order
var _parent: Array = []           # hero bone parent index
var _grest: Array = []            # hero rest global transform (Basis/Vector3)
var _map_ti: Array = []           # hero bone index -> cmu joint index (-1 = unmapped)
var _map_si: Array = []           # cmu joint index -> hero bone index (-1 = unmapped)
var _offset: Array = []           # hero bone index -> constant world-rotation offset Basis
var _hips_i := -1
var _scale := 1.0                 # cm per source unit
var _hips_rest := Vector3.ZERO

func _initialize() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--clip="):
			only = a.substr(7)
	var hero: Node = load(HERO).instantiate()
	_skel = hero.find_children("*", "Skeleton3D", true, false)[0]
	_dump_rig()
	var out := AnimationLibrary.new()
	for c in CLIPS:
		var name: String = c[0]
		if only != "" and only != name:
			continue
		var anim := _retarget(String(c[1]), int(c[2]), int(c[3]), bool(c[4]), name)
		out.add_animation(name, anim)
	var err := ResourceSaver.save(out, OUT)
	print("[CMU] saved ", OUT, " err=", err, " clips=", out.get_animation_list().size(), " -> ", out.get_animation_list())
	hero.free()
	quit(0)

## ---------------------------------------------------------------- rig

func _dump_rig() -> void:
	var n := _skel.get_bone_count()
	for i in n:
		_bones.append(_skel.get_bone_name(i))
		_parent.append(_skel.get_bone_parent(i))
		_grest.append(_skel.get_bone_global_rest(i))
		_map_ti.append(-1)
		_map_si.append(-1)
		_offset.append(Basis.IDENTITY)
	for i in n:
		var bn: String = _bones[i]
		if BONES.has(bn):
			_map_ti[i] = -2          # resolved once the source skeleton is known
		if bn == "hips_01":
			_hips_i = i
	_hips_rest = (_grest[_hips_i] as Transform3D).origin
	# sole = the lowest rest point of the toes; the hip height above it sets the size scale
	var sole := minf((_grest[_skel.find_bone("L_toes_06")] as Transform3D).origin.y,
		(_grest[_skel.find_bone("R_toes_011")] as Transform3D).origin.y)
	print("[CMU] hero bones=", n, " hips=", _hips_i, " hip_h=", snappedf(_hips_rest.y - sole, 0.01), " sole=", snappedf(sole, 0.01))

## The bone a mapped hero bone is aimed at, for the T-pose direction comparison: its own child in the
## chain, or its parent for a chain end.
func _dir_target(i: int, child_of: Dictionary) -> int:
	if child_of.has(i):
		return int(child_of[i])
	return int(_parent[i])

## ---------------------------------------------------------------- bvh

class Bvh:
	var names: Array = []
	var parent: Array = []
	var offset: Array = []            # Vector3 per joint
	var chans: Array = []             # Array of Array of String, per joint
	var cols: Array = []              # Array of Array of int, per joint
	var frames: Array = []            # Array of PackedFloat64Array
	var frame_time := 1.0 / 120.0
	var rows := 0

func _parse(path: String) -> Bvh:
	var txt := FileAccess.get_file_as_string(path)
	if txt == "":
		push_error("[CMU] cannot read " + path)
		return null
	var b := Bvh.new()
	var lines := txt.split("\n")
	var stack: Array = []
	var motion := -1
	for li in lines.size():
		var s := String(lines[li]).strip_edges()
		if s == "":
			continue
		if s.begins_with("ROOT") or s.begins_with("JOINT"):
			var nm := s.split(" ", false)[1]
			b.names.append(nm)
			b.parent.append(int(stack.back()) if stack.size() > 0 else -1)
			b.offset.append(Vector3.ZERO)
			b.chans.append([])
			b.cols.append([])
			stack.append(b.names.size() - 1)
		elif s.begins_with("End Site"):
			stack.append(-1)
		elif s.begins_with("OFFSET"):
			var top := int(stack.back())
			if top >= 0:
				var p := s.split(" ", false)
				b.offset[top] = Vector3(float(p[1]), float(p[2]), float(p[3]))
		elif s.begins_with("CHANNELS"):
			var top2 := int(stack.back())
			var p2 := s.split(" ", false)
			var nc := int(p2[1])
			var arr: Array = []
			for k in nc:
				arr.append(String(p2[2 + k]))
			b.chans[top2] = arr
		elif s == "}":
			stack.pop_back()
		elif s.begins_with("MOTION"):
			motion = li
			break
	if motion < 0:
		push_error("[CMU] no MOTION in " + path)
		return null
	# channel column index per joint
	var col := 0
	for i in b.names.size():
		var cs: Array = b.chans[i]
		for c in cs.size():
			(b.cols[i] as Array).append(col)
			col += 1
	var nch := col
	var i2 := motion
	while i2 < lines.size() and not String(lines[i2]).begins_with("Frames:"):
		i2 += 1
	b.rows = int(String(lines[i2]).split(":")[1])
	while i2 < lines.size() and not String(lines[i2]).begins_with("Frame Time"):
		i2 += 1
	b.frame_time = float(String(lines[i2]).split(":")[1])
	i2 += 1
	var nf := 0
	while i2 < lines.size():
		var row := String(lines[i2]).strip_edges()
		i2 += 1
		if row == "":
			continue
		var parts := row.split(" ", false)
		if parts.size() < nch:
			continue
		var f := PackedFloat64Array()
		f.resize(nch)
		for k in nch:
			f[k] = float(parts[k])
		b.frames.append(f)
		nf += 1
	print("[CMU] ", path.get_file(), " joints=", b.names.size(), " channels=", nch, " frames=", nf, " ft=", snappedf(b.frame_time, 0.00001))
	return b

func _axis_rot(axis: String, deg: float) -> Basis:
	match axis:
		"X": return Basis(Vector3.RIGHT, deg_to_rad(deg))
		"Y": return Basis(Vector3.UP, deg_to_rad(deg))
		_: return Basis(Vector3.BACK, deg_to_rad(deg))

## Local rotation of one joint at one frame, composed in the order the channels are listed (the
## cgspeed files list Z, Y, X).
func _local(b: Bvh, ji: int, row: PackedFloat64Array) -> Basis:
	var m := Basis.IDENTITY
	var cs: Array = b.chans[ji]
	var cols: Array = b.cols[ji]
	for k in cs.size():
		var c := String(cs[k])
		if c.ends_with("rotation"):
			m = m * _axis_rot(c.substr(0, 1), row[int(cols[k])])
	return m

func _local_pos(b: Bvh, ji: int, row: PackedFloat64Array) -> Vector3:
	var p: Vector3 = b.offset[ji]
	var cs: Array = b.chans[ji]
	var cols: Array = b.cols[ji]
	for k in cs.size():
		var c := String(cs[k])
		if c.ends_with("position"):
			match c.substr(0, 1):
				"X": p.x = row[int(cols[k])]
				"Y": p.y = row[int(cols[k])]
				"Z": p.z = row[int(cols[k])]
	return p

## World rotation and world position of every joint at one frame.
func _pose(b: Bvh, fi: int, rot: Array, pos: Array) -> void:
	var row: PackedFloat64Array = b.frames[fi]
	for ji in b.names.size():
		var pi := int(b.parent[ji])
		var lm := _local(b, ji, row)
		var lp := _local_pos(b, ji, row)
		if pi < 0:
			rot[ji] = lm
			pos[ji] = lp
		else:
			var pr: Basis = rot[pi]
			rot[ji] = pr * lm
			pos[ji] = (pos[pi] as Vector3) + pr * lp

func _rest_pos(b: Bvh) -> Array:
	var pos: Array = []
	pos.resize(b.names.size())
	for ji in b.names.size():
		var pi := int(b.parent[ji])
		pos[ji] = (b.offset[ji] as Vector3) + (Vector3.ZERO if pi < 0 else pos[pi])
	return pos

## ---------------------------------------------------------------- retarget

func _retarget(path: String, start: int, count: int, loop: bool, clip: String) -> Animation:
	var b := _parse(path)
	var nj := b.names.size()
	var rest := _rest_pos(b)
	# resolve the mapping against this file's joint names
	for i in _bones.size():
		_map_ti[i] = -1
	for i in _bones.size():
		if not BONES.has(_bones[i]):
			continue
		var jn: String = BONES[_bones[i]]
		var ji := b.names.find(jn)
		if ji < 0:
			push_warning("[CMU] %s: joint %s missing" % [path.get_file(), jn])
			continue
		_map_ti[i] = ji
		_map_si[ji] = i
	# size scale from the hip height above the sole, rest pose to rest pose
	var sole_src := minf(rest[b.names.find("LeftToeBase")].y, rest[b.names.find("RightToeBase")].y)
	var hip_src: float = rest[b.names.find("Hips")].y
	var hero_sole := minf((_grest[_skel.find_bone("L_toes_06")] as Transform3D).origin.y,
		(_grest[_skel.find_bone("R_toes_011")] as Transform3D).origin.y)
	_scale = (_hips_rest.y - hero_sole) / maxf(hip_src - sole_src, 0.001)
	# T-pose direction of each source joint and of the hero bone it drives
	var child_of: Dictionary = {}
	for i in _bones.size():
		if _map_ti[i] >= 0 and int(_parent[i]) >= 0 and _map_ti[int(_parent[i])] >= 0:
			child_of[int(_parent[i])] = i
	# world-rotation offset per hero bone: hero rest -> its T-pose, then undo the source's T-pose
	for i in _bones.size():
		var ji: int = int(_map_ti[i])
		if ji < 0:
			_offset[i] = Basis.IDENTITY
			continue
		var ti := _dir_target(i, child_of)
		var t_dir := ((_grest[ti] as Transform3D).origin - (_grest[i] as Transform3D).origin).normalized()
		var spi := int(b.parent[ji])
		var si_child := -1
		for jj in nj:
			if int(b.parent[jj]) == ji and _map_si[jj] >= 0:
				si_child = jj
				break
		var s_dir: Vector3
		if si_child >= 0:
			s_dir = ((rest[si_child] as Vector3) - (rest[ji] as Vector3)).normalized()
		elif spi >= 0:
			s_dir = ((rest[ji] as Vector3) - (rest[spi] as Vector3)).normalized()
		else:
			s_dir = t_dir
		var k := Basis(Quaternion(t_dir, s_dir))
		_offset[i] = k * (_grest[i] as Transform3D).basis
	# sample at FPS and build the clip
	var step := b.frame_time * FPS
	var n_out := int(round(float(count) * step))
	var anim := Animation.new()
	anim.length = float(n_out) / FPS
	anim.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var tracks: Array = []
	for i in _bones.size():
		if _map_ti[i] < 0:
			tracks.append(-1)
			continue
		var tr := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(tr, NodePath("Skeleton3D:" + String(_bones[i])))
		tracks.append(tr)
	var ptr := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(ptr, NodePath("Skeleton3D:" + String(_bones[_hips_i])))
	var srot: Array = []; srot.resize(nj)
	var spos: Array = []; spos.resize(nj)
	var wrot: Array = []; wrot.resize(_bones.size())
	var hips0 := Vector3.ZERO
	var hipsN := Vector3.ZERO
	var hpos: Array = []
	for k in n_out + 1:
		var fi := clampi(start + int(round(float(k) / step)), 0, b.frames.size() - 1)
		_pose(b, fi, srot, spos)
		if k == 0:
			hips0 = spos[b.names.find("Hips")]
		if k == n_out:
			hipsN = spos[b.names.find("Hips")]
		hpos.append(spos[b.names.find("Hips")])
		for i in _bones.size():
			var ji2: int = int(_map_ti[i])
			if ji2 < 0:
				wrot[i] = (_grest[i] as Transform3D).basis
			else:
				## The source's world rotation is applied ON THE RIGHT of the rest frame: the delta
				## lives in the source's world space, so it has to turn the target's T-pose frame,
				## not be turned by it. The other order puts the arm swing on the wrong axis.
				wrot[i] = (srot[ji2] as Basis) * (_offset[i] as Basis)
		for i in _bones.size():
			var tr2 := int(tracks[i])
			if tr2 < 0:
				continue
			var p := int(_parent[i])
			var pw: Basis = (wrot[p] as Basis) if p >= 0 else Basis.IDENTITY
			var q := (pw.inverse() * (wrot[i] as Basis)).get_rotation_quaternion()
			anim.rotation_track_insert_key(tr2, float(k) / FPS, q)
	# hips: the source's own sway and bob, baked in place against the SUPPORT FOOT instead of a
	# straight ramp. Removing a linear ramp leaves the planted foot drifting by however much the real
	# hip travel departs from linear inside a stance - measured at 75-105 mm per stance. Locking the
	# hips to the lower foot instead makes the support foot stand still in the clip's own frame, so
	# the body speed that matches the clip leaves it standing still in the world too.
	var fi_hip := b.names.find("Hips")
	var fi_foot := [b.names.find("LeftFoot"), b.names.find("RightFoot")]
	var hips_first := Vector3.ZERO
	var hips_last := Vector3.ZERO
	var hps: Array = []
	var rel: Array = []
	var hips_y0 := 0.0
	for k in n_out + 1:
		var fi4 := clampi(start + int(round(float(k) / step)), 0, b.frames.size() - 1)
		_pose(b, fi4, srot, spos)
		var hp: Vector3 = spos[fi_hip]
		var lf: Vector3 = spos[fi_foot[0]]
		var rf: Vector3 = spos[fi_foot[1]]
		var sup: Vector3 = lf if lf.y <= rf.y else rf
		if k == 0:
			hips_y0 = hp.y
			hips_first = hp
		if k == n_out:
			hips_last = hp
		rel.append(Vector3(hp.x - sup.x, hp.y - hips_y0, hp.z - sup.z))
		hps.append(hp)
	## The travel the clip carries is taken out linearly. Locking the hips to the support foot instead
	## doubles the motion (measured 0.56 m of slide per stance against 0.10 m here): in-place means the
	## hips stand still and the foot travels backwards, not that the hips follow the foot.
	var drift3 := Vector3(hips_last.x - hips_first.x, 0.0, hips_last.z - hips_first.z)
	for k in n_out + 1:
		var t2 := float(k) / float(maxi(n_out, 1))
		var hp2: Vector3 = hps[k]
		var out := Vector3(
			_hips_rest.x + (hp2.x - hips_first.x - drift3.x * t2) * _scale,
			_hips_rest.y + (hp2.y - hips_first.y) * _scale,
			_hips_rest.z + (hp2.z - hips_first.z - drift3.z * t2) * _scale)
		anim.position_track_insert_key(ptr, float(k) / FPS, out)
	# measurements, printed so the numbers in the game's code come from the clip and not from a guess
	var drift: Vector3 = hips_last - hips_first
	var dur := float(count) * b.frame_time
	var travel := Vector2(drift.x, drift.z).length()
	var speed := travel * _scale / 100.0 / dur
	var fi_feet := [b.names.find("LeftFoot"), b.names.find("RightFoot"), b.names.find("LeftToeBase"), b.names.find("RightToeBase")]
	var lo := INF
	var hi := -INF
	var hip_lo := INF
	var hip_hi := -INF
	for k in n_out + 1:
		var fi3 := clampi(start + int(round(float(k) / step)), 0, b.frames.size() - 1)
		_pose(b, fi3, srot, spos)
		var low := INF
		for fji in fi_feet:
			low = minf(low, (spos[fji] as Vector3).y)
		lo = minf(lo, low)
		hi = maxf(hi, low)
		hip_lo = minf(hip_lo, (spos[fi_hip] as Vector3).y)
		hip_hi = maxf(hip_hi, (spos[fi_hip] as Vector3).y)
	print("[CMU] %s: frames=%d len=%.3fs scale=%.4f cm/u travel=%.2fu (%.2f m) ground_speed=%.3f m/s keys=%d loop=%s" % [
		clip, n_out + 1, anim.length, _scale, travel, travel * _scale / 100.0, speed, anim.track_get_key_count(0), str(loop)])
	print("[CMU] %s: lowest_foot_y=%.2f..%.2f u (%.1f..%.1f cm)  hip_y=%.2f..%.2f u  bob=%.1f cm  src_hip_h=%.2f" % [
		clip, lo, hi, lo * _scale, hi * _scale, hip_lo, hip_hi, (hip_hi - hip_lo) * _scale, hip_src - sole_src])
	return anim
