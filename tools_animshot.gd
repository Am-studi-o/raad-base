extends SceneTree
## Render a character with one retargeted clip at a fixed time, so the retarget can be judged by eye
## instead of by numbers. Usage: --clip=Idle --t=0.5 --out=/downloads/mx/x.png

var _frames := 0
var _out := "/downloads/mx/anim.png"
var _clip := "Idle"
var _t := 0.5
var _pick := ""
var _mode := "raw"
var _fix := ""
var _ap: AnimationPlayer


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--clip="):
			_clip = a.substr(7)
		elif a.begins_with("--t="):
			_t = float(a.substr(4))
		elif a.begins_with("--fix="):
			_fix = a.substr(6)
		elif a.begins_with("--mode="):
			_mode = a.substr(7)
		elif a.begins_with("--out="):
			_out = a.substr(6)
	var root := Node3D.new()
	get_root().add_child(root)
	var world := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.09, 0.11, 0.16)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.62, 0.80)
	e.ambient_light_energy = 0.9
	world.environment = e
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 40.0, 0.0)
	sun.light_energy = 2.0
	root.add_child(sun)
	var src := "res://assets/characters/hero_raad.glb"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--model="):
			src = a.substr(8)
	var body: Node3D = load(src).instantiate()
	root.add_child(body)
	var skn: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	skn.name = "Skeleton3D"
	var libp := "res://player/animation_libraries/MeleeLib.res"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lib="):
			libp = a.substr(6)
	var lib: AnimationLibrary = load(libp)
	var ap := AnimationPlayer.new()
	body.add_child(ap)
	_ap = ap
	ap.add_animation_library("", lib)
	var names := lib.get_animation_list()
	var pick := ""
	for nm in names:
		if String(nm).to_lower() == _clip.to_lower():
			pick = String(nm)
	if pick == "":
		print("[SHOT] no clip named %s; first 8=%s" % [_clip, str(names.slice(0, 8))])
		quit(1)
		return
	_pick = pick
	var sk: Skeleton3D = body.find_children("*", "Skeleton3D", true, false)[0]
	var h := 1.9
	var cam := Camera3D.new()
	cam.position = Vector3(0.0, h * 0.55, 3.6)
	cam.look_at(Vector3(0.0, h * 0.52, 0.0), Vector3.UP)
	cam.fov = 40.0
	root.add_child(cam)
	cam.make_current()
	print("[SHOT] clip=%s t=%.2f bones=%d mode=%s" % [pick, _t, sk.get_bone_count(), _mode])
	if _mode == "native":
		var a2: Animation = anim_dup(lib.get_animation(pick), sk)
		if _fix != "":
			_apply_fix(a2, sk)
		var lib2 := AnimationLibrary.new()
		lib2.add_animation("run", a2)
		ap.add_animation_library("n", lib2)
		ap.root_node = ap.get_path_to(body)
		ap.play("n/run")
		ap.seek(_t, true)
		print("[SHOT] native play root=%s pos=%.3f" % [str(ap.root_node), ap.current_animation_position])


func _apply_fix(a: Animation, sk: Skeleton3D) -> void:
	var n := 0
	for ti in a.get_track_count():
		if a.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var np: NodePath = a.track_get_path(ti)
		if np.get_subname_count() == 0:
			continue
		var bn := String(np.get_subname(np.get_subname_count() - 1))
		var bi := sk.find_bone(bn)
		if bi < 0:
			continue
		var r: Quaternion = sk.get_bone_rest(bi).basis.get_rotation_quaternion()
		var ri := r.inverse()
		for k in a.track_get_key_count(ti):
			var q: Quaternion = a.track_get_key_value(ti, k)
			var o: Quaternion
			match _fix:
				"pre": o = r * q
				"inv": o = ri * q
				"post": o = q * r
				"posti": o = q * ri
				"conj": o = r * q * ri
				"conji": o = ri * q * r
				_: o = q
			a.track_set_key_value(ti, k, o)
		n += 1
	print("[SHOT] fix=%s bones_touched=%d" % [_fix, n])


func anim_dup(src: Animation, sk: Skeleton3D) -> Animation:
	var a: Animation = src.duplicate(true)
	var skrel := String(_ap.get_parent().get_path_to(sk))
	for ti in a.get_track_count():
		var np: NodePath = a.track_get_path(ti)
		if np.get_subname_count() == 0:
			continue
		var bn := String(np.get_subname(np.get_subname_count() - 1))
		a.track_set_path(ti, NodePath("%s:%s" % [skrel, bn]))
	return a


func _process(_d: float) -> bool:
	_frames += 1
	if _frames == 3 and _pick != "" and not OS.get_cmdline_user_args().has("--noanim") and _mode != "native":
		var sk3: Skeleton3D = _ap.get_parent().find_children("*", "Skeleton3D", true, false)[0]
		var anim: Animation = _ap.get_animation(_pick)
		var hit := 0
		for ti in anim.get_track_count():
			var np: NodePath = anim.track_get_path(ti)
			var bn := ""
			if np.get_subname_count() > 0:
				bn = String(np.get_subname(np.get_subname_count() - 1))
			var bi2: int = sk3.find_bone(bn)
			if bi2 < 0:
				continue
			if anim.track_get_type(ti) == Animation.TYPE_ROTATION_3D:
				var q: Quaternion = anim.rotation_track_interpolate(ti, _t)
				var rq: Quaternion = sk3.get_bone_rest(bi2).basis.get_rotation_quaternion()
				match _mode:
					"pre":
						q = rq * q
					"inv":
						q = rq.inverse() * q
					"conj":
						q = rq * q * rq.inverse()
					"conji":
						q = rq.inverse() * q * rq
				sk3.set_bone_pose_rotation(bi2, q)
				hit += 1
			elif anim.track_get_type(ti) == Animation.TYPE_POSITION_3D:
				sk3.set_bone_pose_position(bi2, anim.position_track_interpolate(ti, _t))
		print("[SHOT] posed %s at %.2f bones_hit=%d" % [_pick, _t, hit])
		var all_sk := _ap.get_parent().find_children("*", "Skeleton3D", true, false)
		print("[SHOT] skeletons=%d" % all_sk.size())
		for m in _ap.get_parent().find_children("*", "MeshInstance3D", true, false):
			print("[SHOT] mesh=%s skel_path=%s" % [String(m.name), str((m as MeshInstance3D).skeleton)])
		print("[SHOT] rot_after=%s rest=%s" % [str(sk3.get_bone_pose_rotation(sk3.find_bone("LeftUpperArm"))), str(sk3.get_bone_rest(sk3.find_bone("LeftUpperArm")).basis.get_rotation_quaternion())])
	if _mode == "native" and _frames >= 2 and _frames <= 11:
		_ap.play("n/run")
		_ap.seek(_t, true)
	if _frames == 9 and _mode == "native":
		_ap.seek(_t, true)
		var sk9: Skeleton3D = _ap.get_parent().find_children("*", "Skeleton3D", true, false)[0]
		sk9.force_update_all_bone_transforms()
		print("[SHOT] native seek=%.3f anim=%s" % [_ap.current_animation_position, _ap.current_animation])
	if _frames == 11:
		var skf: Skeleton3D = _ap.get_parent().find_children("*", "Skeleton3D", true, false)[0]
		var bi3 := skf.find_bone("LeftUpperArm")
		print("[SHOT] at11 pose=%s rest=%s players=%d" % [str(skf.get_bone_pose_rotation(bi3)), str(skf.get_bone_rest(bi3).basis.get_rotation_quaternion()), _ap.get_parent().find_children("*", "AnimationPlayer", true, false).size()])
	if _frames == 12:
		var img := get_root().get_texture().get_image()
		var err := img.save_png(_out)
		print("[SHOT] saved %s err=%d size=%dx%d" % [_out, err, img.get_width(), img.get_height()])
		return true
	return false
