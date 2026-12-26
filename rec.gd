extends Node
## Recording / probing harness. Local tree only, never shipped.

var mode := ""
var args := {}

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			var k := kv[0]
			args[k] = kv[1] if kv.size() > 1 else "1"
			if k == "probe":
				mode = "probe"
			elif k == "feetview":
				mode = "feetview"
			elif k == "feetprobe":
				mode = "feetprobe"
			elif k == "feetrec":
				mode = "feetrec"
			elif k == "slideprobe":
				mode = "slideprobe"
			elif k == "clipprobe":
				mode = "clipprobe"
			elif k == "soleprobe":
				mode = "soleprobe"
			elif k == "attackrec":
				mode = "attackrec"
			elif k == "portrait":
				mode = "portrait"
			elif k == "catalog":
				mode = "catalog"
			elif k == "proportions":
				mode = "proportions"
			elif k == "plantprobe":
				mode = "plantprobe"
			elif k == "symprobe":
				mode = "symprobe"
			elif k == "measure":
				mode = "measure"
			elif k == "shot":
				mode = "shot"
			elif k == "wallprobe":
				mode = "wallprobe"
			elif k == "rec":
				mode = "rec"
	if mode != "":
		_run()

func _find(n: String) -> Node:
	var s = get_tree().current_scene
	if s == null:
		return null
	return s.find_child(n, true, false)

func _report(tag: String) -> void:
	var p = _find("Player")
	if p == null:
		print("[REC] NO PLAYER; scene=", get_tree().current_scene)
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	print("[REC] %s player=%s rot_y=%.2f cam=%s vp=%s" % [
		tag, str(p.global_position.snapped(Vector3.ONE * 0.01)), p.rotation.y,
		cam.name if cam != null else "none", str(get_viewport().get_visible_rect().size)])

func _run() -> void:
	await get_tree().create_timer(float(args.get("boot", "7.0"))).timeout
	if args.get("animprobe", "") != "":
		var ps: PackedScene = load(String(args.get("animprobe")))
		var inst2: Node = ps.instantiate()
		var ap2: AnimationPlayer = null
		for c2 in inst2.find_children("*", "AnimationPlayer", true, false):
			ap2 = c2
			break
		var n2 := 0
		if ap2 != null:
			for ln2 in ap2.get_animation_library_list():
				n2 += ap2.get_animation_library(ln2).get_animation_list().size()
			print("[ANIM] clips=", n2, " libs=", ap2.get_animation_library_list())
			var names2 := []
			for ln3 in ap2.get_animation_library_list():
				for an3 in ap2.get_animation_library(ln3).get_animation_list():
					names2.append(String(an3))
			print("[ANIM] sample=", names2.slice(0, 8))
		else:
			print("[ANIM] no AnimationPlayer")
		print("[ANIM] mem=", OS.get_static_memory_usage())
		inst2.queue_free()
		get_tree().quit()
		return
	if mode == "probe":
		_report("boot")
		get_tree().quit()
		return
	if mode == "wallprobe":
		await _wallprobe()
		return
	if mode == "feetprobe":
		await _feetprobe()
		return
	if mode == "feetview":
		await _feetview()
	if mode == "feetrec":
		await _feetrec()
		return
	if mode == "slideprobe":
		await _slideprobe()
		return
	if mode == "clipprobe":
		await _clipprobe()
		return
	if mode == "soleprobe":
		await _soleprobe()
		return
	if mode == "attackrec":
		await _attackrec()
		return
	if mode == "catalog":
		await _catalog()
		return
	if mode == "portrait":
		await _portrait()
		return
	if mode == "proportions":
		await _proportions()
		return
	if mode == "plantprobe":
		await _plantprobe()
		return
	if mode == "symprobe":
		await _symprobe()
		return
	if mode == "measure":
		await _measure()
		return
	if mode == "shot":
		await _shot()
		return
	await _rec()

# ---------------------------------------------------------------- wall probe

func _mat_info(m: Material) -> String:
	if m == null:
		return "NONE"
	var s := "%s(id=%d)" % [m.get_class(), m.get_instance_id()]
	if m is BaseMaterial3D:
		var b := m as BaseMaterial3D
		s += " albedo=%s tex=%s uv1=%s tri=%s amb_off=%s" % [
			str(b.albedo_color),
			b.albedo_texture.resource_path if b.albedo_texture != null else "none",
			str(b.uv1_scale), str(b.uv1_triplanar), str(b.disable_ambient_light)]
	return s

func _ruin_nodes() -> Array:
	var out: Array = []
	var stack: Array = [get_tree().current_scene]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		var mi := nd as MeshInstance3D
		if mi != null and String(mi.name).begins_with("GateRuin"):
			out.append(mi)
	return out

func _sample(img: Image, cam: Camera3D, p: Vector3) -> String:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var sp: Vector2 = cam.unproject_position(p)
	if sp.x < 0 or sp.y < 0 or sp.x >= vp.x or sp.y >= vp.y:
		return "offscreen"
	return "%s px=%s" % [str(sp.snapped(Vector2.ONE * 0.1)), str(img.get_pixel(int(sp.x), int(sp.y)))]

func _wallprobe() -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	print("[WP] cam=", cam.name, " pos=", cam.global_position.snapped(Vector3.ONE * 0.01))
	var env := get_tree().current_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if env != null and env.environment != null:
		print("[WP] ambient src=", env.environment.ambient_light_source, " col=", env.environment.ambient_light_color, " energy=", env.environment.ambient_light_energy)
	var ruins := _ruin_nodes()
	print("[WP] ruins=", ruins.size())
	for mi in ruins:
		print("[WP] BEFORE %s %s mat=%s" % [mi.name, _sample(img, cam, (mi as Node3D).global_position + Vector3(0, 0, -0.6)), _mat_info(mi.material_override)])
	for mi2 in [ruins[0], get_tree().current_scene.find_child("GatePier", true, false)]:
		if mi2 == null:
			continue
		var mm: Mesh = (mi2 as MeshInstance3D).mesh
		var arr: Array = mm.surface_get_arrays(0)
		var uv = arr[Mesh.ARRAY_TEX_UV] if arr.size() > Mesh.ARRAY_TEX_UV else null
		var vtx = arr[Mesh.ARRAY_VERTEX]
		var nrm = arr[Mesh.ARRAY_NORMAL]
		print("[WP] MESH %s cls=%s size=%s verts=%d uv=%s norm=%s" % [
			mi2.name, mm.get_class(), str((mi2 as MeshInstance3D).mesh.get_aabb().size.snapped(Vector3.ONE*0.01)),
			(vtx as PackedVector3Array).size() if vtx != null else -1,
			("none" if uv == null else "%d %s" % [(uv as PackedVector2Array).size(), str((uv as PackedVector2Array).slice(0,3))]),
			("none" if nrm == null else str((nrm as PackedVector3Array).slice(0,2)))])
	var st0 := (ruins[0] as MeshInstance3D).material_override as StandardMaterial3D
	if st0 != null:
		print("[WP] FULL ao_en=", st0.ao_enabled, " ao_tex=", st0.ao_texture.resource_path if st0.ao_texture != null else "none", " ao_ch=", st0.ao_texture_channel, " ao_light_affect=", st0.ao_light_affect)
		print("[WP] FULL detail_en=", st0.detail_enabled, " det_albedo=", st0.detail_albedo, " det_mask=", st0.detail_mask.resource_path if st0.detail_mask != null else "none", " blend=", st0.detail_blend_mode)
		print("[WP] FULL normal_en=", st0.normal_enabled, " nor=", st0.normal_texture.resource_path if st0.normal_texture != null else "none", " scale=", st0.normal_scale, " vcol_albedo=", st0.vertex_color_use_as_albedo, " vcol_srgb=", st0.vertex_color_is_srgb)
		print("[WP] FULL emission_en=", st0.emission_enabled, " emis=", st0.emission, " spec=", st0.metallic_specular, " shade=", st0.shading_mode, " cull=", st0.cull_mode, " transp=", st0.transparency, " billboard=", st0.billboard_mode)
		print("[WP] FULL albedo_tex_filter=", st0.texture_filter, " alpha_scissor=", st0.alpha_scissor_threshold, " depth_draw=", st0.depth_draw_mode, " rim=", st0.rim_enabled, " clearcoat=", st0.clearcoat_enabled, " backlight=", st0.backlight_enabled)
	var pier := get_tree().current_scene.find_child("GatePier", true, false) as MeshInstance3D
	if pier != null:
		print("[WP] PIER   %s mat=%s" % [_sample(img, cam, pier.global_position + Vector3(0, 0, -2.5)), _mat_info(pier.material_override)])
	if args.get("move", "") != "":
		var mi3 := ruins[0] as MeshInstance3D
		mi3.global_position = cam.global_position + Vector3(0, -0.5, 0) - cam.global_transform.basis.z * 4.0
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img3: Image = get_viewport().get_texture().get_image()
		var sp4: Vector2 = cam.unproject_position(mi3.global_position)
		print("[WP] MOVED %s -> %s px=%s" % [mi3.name, str(mi3.global_position.snapped(Vector3.ONE*0.01)), str(img3.get_pixel(int(sp4.x), int(sp4.y)))])
		img3.save_png("/tmp/wall_moved.png")
	if args.get("noshadow", "") != "":
		var mo := get_tree().current_scene.get_node_or_null("Moon") as DirectionalLight3D
		if mo != null:
			mo.shadow_enabled = false
			print("[WP] shadows off")
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var imgn: Image = get_viewport().get_texture().get_image()
		imgn.save_png("/tmp/wall_noshadow.png")
		for mi6 in ruins:
			print("[WP] NOSHADOW %s %s" % [mi6.name, _sample(imgn, cam, (mi6 as Node3D).global_position + Vector3(0, 0, -0.6))])
	if args.get("shift", "") != "":
		var dz := float(args["shift"])
		var dx := float(args.get("dx", "0.0"))
		var dy := float(args.get("lift", "0.0"))
		for mi5 in ruins:
			(mi5 as Node3D).global_position += Vector3(dx, dy, dz)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var imgs: Image = get_viewport().get_texture().get_image()
		imgs.save_png("/tmp/wall_shift.png")
		for mi5 in ruins:
			print("[WP] SHIFT dx=%s dz=%s %s %s" % [str(dx), str(dz), mi5.name, _sample(imgs, cam, (mi5 as Node3D).global_position + Vector3(0, 0, -0.6))])
	if args.get("lamp", "") != "":
		var l := OmniLight3D.new()
		l.light_energy = float(args.get("lamp", "1.0"))
		l.omni_range = 26.0
		l.light_color = Color(0.62, 0.70, 1.0)
		l.light_specular = 0.2
		var mid: Vector3 = (ruins[0] as Node3D).global_position
		l.global_position = mid + Vector3(0, 1.4, -3.2)
		get_tree().current_scene.add_child(l)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var imgl: Image = get_viewport().get_texture().get_image()
		imgl.save_png("/tmp/wall_lamp.png")
		for mi4 in ruins:
			print("[WP] LAMP %s %s" % [mi4.name, _sample(imgl, cam, (mi4 as Node3D).global_position + Vector3(0, 0, -0.6))])
	if args.get("paint", "") != "":
		var pm := StandardMaterial3D.new()
		pm.cull_mode = BaseMaterial3D.CULL_DISABLED
		if args.get("paint", "") == "white":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.albedo_color = Color(1, 1, 1)
			pm.roughness = 1.0
		elif args.get("paint", "") == "notex":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.albedo_color = Color(0.5, 0.54, 0.55)
			pm.roughness = 1.0
		elif args.get("paint", "") == "tex":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.albedo_color = Color(0.5, 0.54, 0.55)
			pm.roughness = 1.0
			var st := (ruins[0] as MeshInstance3D).material_override as StandardMaterial3D
			if st != null:
				pm.albedo_texture = st.albedo_texture
				pm.uv1_scale = st.uv1_scale
				pm.uv1_triplanar = st.uv1_triplanar
				print("[WP] tex copied=", st.albedo_texture.resource_path if st.albedo_texture != null else "none", " tri=", st.uv1_triplanar, " scale=", st.uv1_scale)
		elif args.get("paint", "") == "texnotri":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.albedo_color = Color(0.5, 0.54, 0.55)
			pm.roughness = 1.0
			var st2 := (ruins[0] as MeshInstance3D).material_override as StandardMaterial3D
			if st2 != null:
				pm.albedo_texture = st2.albedo_texture
				pm.uv1_scale = st2.uv1_scale
				pm.uv1_triplanar = false
		elif args.get("paint", "") == "othertex":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.albedo_color = Color(0.5, 0.54, 0.55)
			pm.roughness = 1.0
			pm.albedo_texture = load("res://assets/tex/cobblestone_05/diff.jpg")
		elif args.get("paint", "") == "whiteboth":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.albedo_color = Color(1, 1, 1)
			pm.roughness = 1.0
			var pr := get_tree().current_scene.find_child("GatePier", true, false) as MeshInstance3D
			if pr != null:
				pr.material_override = pm
		elif args.get("paint", "") == "bright":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.roughness = 1.0
			var st3 := (ruins[0] as MeshInstance3D).material_override as StandardMaterial3D
			if st3 != null:
				pm.albedo_texture = st3.albedo_texture
				pm.uv1_scale = st3.uv1_scale
				pm.uv1_triplanar = true
				pm.normal_texture = st3.normal_texture
				pm.normal_enabled = true
			pm.albedo_color = Color(1.0, 1.0, 1.0)
		elif args.get("paint", "") == "flat":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			var st4 := (ruins[0] as MeshInstance3D).material_override as StandardMaterial3D
			if st4 != null:
				pm.albedo_texture = st4.albedo_texture
				pm.uv1_scale = st4.uv1_scale
				pm.uv1_triplanar = true
			pm.albedo_color = Color(0.34, 0.34, 0.36)
		elif args.get("paint", "") == "emis":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			pm.roughness = 1.0
			var st5 := (ruins[0] as MeshInstance3D).material_override as StandardMaterial3D
			if st5 != null:
				pm.albedo_texture = st5.albedo_texture
				pm.uv1_scale = st5.uv1_scale
				pm.uv1_triplanar = true
				pm.normal_texture = st5.normal_texture
				pm.normal_enabled = true
				pm.emission_texture = st5.albedo_texture
				pm.emission_uv1_scale = st5.uv1_scale
				pm.emission_uv1_triplanar = true
			pm.albedo_color = Color(0.5, 0.54, 0.55)
			pm.emission_enabled = true
			pm.emission = Color(float(args.get("er","0.55")), float(args.get("eg","0.62")), float(args.get("eb","0.85")))
			pm.emission_energy_multiplier = 1.0
		elif args.get("paint", "") == "grey":
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pm.albedo_color = Color(0.5, 0.5, 0.5)
		else:
			pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			pm.albedo_color = Color(1, 0, 0)
		for mi in ruins:
			(mi as MeshInstance3D).material_override = pm
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img2: Image = get_viewport().get_texture().get_image()
		img2.save_png("/tmp/wall_paint.png")
		for mi in ruins:
			print("[WP] PAINT  %s %s" % [mi.name, _sample(img2, cam, (mi as Node3D).global_position + Vector3(0, 0, -0.6))])
		print("[WP] PAINT pier %s" % [_sample(img2, cam, pier.global_position + Vector3(0, 0, -2.5))])
	get_tree().quit()

# ---------------------------------------------------------------- recording

func _rec() -> void:
	var p = _find("Player")
	if p == null:
		get_tree().quit()
		return
	if args.has("at"):
		var parts: PackedStringArray = args["at"].split(",")
		if parts.size() >= 2:
			(p as Node3D).global_position = Vector3(float(parts[0]), (p as Node3D).global_position.y, float(parts[1]))
	if args.has("yaw"):
		p.rotation.y = float(args["yaw"])
	await get_tree().create_timer(1.0).timeout
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null:
		var n: Node = cam
		while n != null and not (n is CharacterBody3D):
			n.set_process(false)
			n.set_physics_process(false)
			n = n.get_parent()
	var tgt: Vector3 = Vector3(float(args.get("tx", "-29.5")), 0.0, float(args.get("tz", "0.0")))
	var strength := float(args.get("strength", "1.0"))
	if args.get("sprint", "0") == "1":
		var ev2 := InputEventAction.new()
		ev2.action = "dodge_dash"
		ev2.pressed = true
		Input.parse_input_event(ev2)
	Input.action_press("move_up", strength)
	var walk := float(args.get("walk", "8.0"))
	var t := 0.0
	while t < walk:
		await get_tree().process_frame
		if args.get("tgt", "") == "enemy":
			var en := _find("Enemies")
			if en != null:
				for e in en.get_children():
					if e is CharacterBody3D:
						tgt = (e as Node3D).global_position
						break
		var d: Vector3 = tgt - (p as Node3D).global_position
		d.y = 0.0
		d = d.normalized()
		if cam != null:
			cam.global_position = (p as Node3D).global_position - d * 4.6 + Vector3(0, 2.55, 0)
			cam.look_at((p as Node3D).global_position + d * 8.0 + Vector3(0, 1.35, 0), Vector3.UP)
		t += get_process_delta_time()
	if args.get("sprint", "0") == "1":
		var at = p.get("animation_tree")
		if at != null:
			var pb = at.get("parameters/MovementStates/playback")
			if pb != null:
				print("[SPRINT] state=", pb.get_current_node(), " ts=", at.get("parameters/MovementStates/SPRINT_tree/Sprint/TS/scale"), " bs=", at.get("parameters/MovementStates/SPRINT_tree/Sprint/BS/current_animation"))
	Input.action_release("dodge_dash")
	Input.action_release("move_up")

	await get_tree().create_timer(1.0).timeout
	get_tree().quit()


func _feetprobe() -> void:
	var p = _find("Player")
	if p == null:
		print("[FEET] no player"); get_tree().quit(); return
	var sk: Skeleton3D = p.find_child("*", true, false) as Skeleton3D
	if sk == null:
		for c in p.find_children("*", "Skeleton3D", true, false):
			sk = c
			break
	print("[FEET] skeleton=", sk.name if sk != null else "none")
	var li := -1
	var ri := -1
	if sk != null:
		for b in sk.get_bone_count():
			var nm := sk.get_bone_name(b)
			if nm == "LeftFoot": li = b
			if nm == "RightFoot": ri = b
		print("[FEET] bones=", sk.get_bone_count(), " L=", li, " R=", ri)
	var cs: CollisionShape3D = null
	for c in p.find_children("*", "CollisionShape3D", true, false):
		cs = c
		break
	if cs != null:
		var sh = cs.shape
		print("[FEET] capsule shape=", sh.get_class(), " pos=", cs.position, " global=", cs.global_position)
		if sh is CapsuleShape3D:
			var cap := sh as CapsuleShape3D
			print("[FEET] capsule radius=%.3f height=%.3f -> bottom_y=%.3f" % [cap.radius, cap.height, cs.global_position.y - cap.height * 0.5])
		elif sh is CylinderShape3D:
			var cy := sh as CylinderShape3D
			print("[FEET] cylinder radius=%.3f height=%.3f -> bottom_y=%.3f" % [cy.radius, cy.height, cs.global_position.y - cy.height * 0.5])
		elif sh is BoxShape3D:
			var bx := sh as BoxShape3D
			print("[FEET] box size=", bx.size, " -> bottom_y=%.3f" % (cs.global_position.y - bx.size.y * 0.5))
	var lowest := 999.0
	var lowest_name := ""
	for mi in p.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var aabb: AABB = m.get_aabb()
		var wmin: float = (m.global_transform * aabb).position.y
		var wmin2: float = wmin
		if wmin2 < lowest:
			lowest = wmin2
			lowest_name = String(m.name)
	print("[FEET] AABB min y=%.3f on %s (player y=%.3f)" % [lowest, lowest_name, (p as Node3D).global_position.y])
	if sk != null:
		print("[FEET] skeleton global y=%.3f" % sk.global_position.y)
	if args.has("feetoff"):
		var km := p.get_node_or_null("knight_manny") as Node3D
		if km != null:
			km.position.y += float(args["feetoff"])
			print("[FEET] offset applied %.3f -> knight_manny.y=%.3f" % [float(args["feetoff"]), km.position.y])
	var strength := float(args.get("strength", "0.85"))
	Input.action_press("move_up", strength)
	var minL := 999.0
	var minR := 999.0
	var maxL := -999.0
	var minPy := 999.0
	var maxPy := -999.0
	var t := 0.0
	var last := -1.0
	while t < float(args.get("walk", "4.0")):
		await get_tree().process_frame
		t += get_process_delta_time()
		var py: float = (p as Node3D).global_position.y
		minPy = minf(minPy, py); maxPy = maxf(maxPy, py)
		var ly := 999.0
		var ry := 999.0
		if sk != null and li >= 0:
			ly = (sk.global_transform * sk.get_bone_global_pose(li)).origin.y
			minL = minf(minL, ly); maxL = maxf(maxL, ly)
		if sk != null and ri >= 0:
			ry = (sk.global_transform * sk.get_bone_global_pose(ri)).origin.y
			minR = minf(minR, ry)
		if t - last >= 0.25:
			last = t
			print("[FEET] t=%.2f player_y=%.3f Lfoot_y=%.3f Rfoot_y=%.3f" % [t, py, ly, ry])
	Input.action_release("move_up")

	print("[FEET] SUMMARY player_y min=%.3f max=%.3f | Lfoot min=%.3f max=%.3f | Rfoot min=%.3f" % [minPy, maxPy, minL, maxL, minR])
	get_tree().quit()


func _feetview() -> void:
	var p = _find("Player") as Node3D
	var cam: Camera3D = get_viewport().get_camera_3d()
	## a bright marker exactly on the ground under the hero, plus a vertical ruler of 10 cm steps
	var mk := StandardMaterial3D.new()
	mk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mk.albedo_color = Color(1, 0, 0)
	for i in 3:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.2, 0.004, 0.10)
		b.mesh = bm
		b.material_override = mk
		b.position = p.global_position + Vector3(0, 0.002 + i * 0.05, -0.55 + i * 0.02)
		get_tree().current_scene.add_child(b)
	if args.has("feetoff"):
		var km2 := p.get_node_or_null("knight_manny") as Node3D
		if km2 != null:
			km2.position.y += float(args["feetoff"])
	var c := Camera3D.new()
	c.fov = 45.0
	get_tree().current_scene.add_child(c)
	c.global_position = p.global_position + Vector3(1.6, 0.45, -1.4)
	c.look_at(p.global_position + Vector3(0, 0.35, 0), Vector3.UP)
	c.make_current()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("/tmp/feetview.png")
	print("[FEET] saved feetview player_y=%.3f" % p.global_position.y)
	get_tree().quit()


func _feetrec() -> void:
	var p = _find("Player") as Node3D
	if p == null:
		get_tree().quit(); return
	if args.has("at"):
		var parts: PackedStringArray = args["at"].split(",")
		if parts.size() >= 2:
			p.global_position = Vector3(float(parts[0]), p.global_position.y, float(parts[1]))
	var oldcam: Camera3D = get_viewport().get_camera_3d()
	if oldcam != null:
		var nn: Node = oldcam
		while nn != null and not (nn is CharacterBody3D):
			nn.set_process(false)
			nn.set_physics_process(false)
			nn = nn.get_parent()
	for cl in get_tree().root.get_children():
		if cl is CanvasLayer:
			(cl as CanvasLayer).visible = false
		if cl is CanvasItem and cl != get_tree().current_scene:
			(cl as CanvasItem).visible = false
	var sc := get_tree().current_scene
	if sc != null:
		for n in sc.find_children("*", "CanvasLayer", true, false):
			(n as CanvasLayer).visible = false
		for n in sc.find_children("*", "Control", true, false):
			var nm := String(n.name).to_lower()
			if nm.contains("hud") or nm.contains("touch") or nm.contains("button") or nm.contains("joystick") or nm.contains("pad") or nm.contains("bar"):
				(n as Control).visible = false
	var mk := StandardMaterial3D.new()
	mk.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mk.albedo_color = Color(1, 0, 0)
	var bars: Array = []
	for i in 3:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.4, 0.02, 0.05)
		b.mesh = bm
		b.material_override = mk
		b.position = Vector3(0, 0.01, -0.45 + i * 0.45)
		get_tree().current_scene.add_child(b)
		bars.append(b)
	var c := Camera3D.new()
	c.fov = 40.0
	get_tree().current_scene.add_child(c)
	c.make_current()
	await get_tree().create_timer(0.6).timeout
	Input.action_press("move_up", 1.0)
	var walk := float(args.get("walk", "7.0"))
	var frames := int(args.get("frames", "0"))
	var t := 0.0
	var fi := 0
	var side := Vector3(1.0, 0.0, 0.35).normalized()
	while (fi < frames) if frames > 0 else (t < walk):
		await get_tree().process_frame
		for i in 3:
			(bars[i] as Node3D).global_position = Vector3(
				p.global_position.x - 0.6, 0.01, p.global_position.z - 0.45 + i * 0.45)
		c.global_position = p.global_position + side * 3.1 + Vector3(0, 0.62, 0)
		c.look_at(p.global_position + Vector3(0, 0.34, 0), Vector3.UP)
		c.make_current()
		t += get_process_delta_time()
		fi += 1
	Input.action_release("move_up")

	await get_tree().create_timer(0.3).timeout
	get_tree().quit()


func _slideprobe() -> void:
	var p = _find("Player") as CharacterBody3D
	if p == null:
		print("[SLIDE] no player"); get_tree().quit(); return
	var at: AnimationTree = p.get_node_or_null("AnimationTree")
	if at == null:
		for c in p.find_children("*", "AnimationTree", true, false):
			at = c
			break
	var rm_sum := 0.0
	var v_sum := 0.0
	var n := 0
	var start: Vector3 = p.global_position
	Input.action_press("move_up", 1.0)
	var t := 0.0
	var dist := 0.0
	var prev := start
	while t < 3.0:
		await get_tree().process_frame
		var cur: Vector3 = p.global_position
		var d := Vector2(cur.x - prev.x, cur.z - prev.z).length()
		dist += d
		prev = cur
		if at != null and n > 20:
			var rm: Vector3 = at.get_root_motion_position()
			rm_sum += Vector2(rm.x, rm.z).length() / maxf(get_process_delta_time(), 0.001)
			v_sum += Vector2(p.velocity.x, p.velocity.z).length()
		n += 1
		t += get_process_delta_time()
	Input.action_release("move_up")

	var blend: Vector2 = at.get("parameters/MovementStates/SLASH_tree/MoveStrafe/blend_position")
	var ss: float = 1.0
	var body := dist / t
	var b := clampf(blend.length(), 0.0, 1.0)
	var clip := lerpf(1.24, 4.96, clampf((b - 0.3) / 0.7, 0.0, 1.0))
	print("[SLIDE] rootmotion_speed=%.3f velocity_speed=%.3f samples=%d" % [rm_sum / maxf(float(n - 21), 1.0), v_sum / maxf(float(n - 21), 1.0), n])
	print("[SLIDE] t=%.2f dist=%.3f body_speed=%.3f blend=%s speed_scale=%.3f clip_speed=%.3f foot_speed=%.3f ratio=%.3f" % [
		t, dist, body, str(blend), ss, clip, clip * ss, body / maxf(clip * ss, 0.001)])
	get_tree().quit()


func _clipprobe() -> void:
	var p = _find("Player") as CharacterBody3D
	if p == null:
		print("[CLIP] no player"); get_tree().quit(); return
	var sk: Skeleton3D = null
	for c in p.find_children("*", "Skeleton3D", true, false):
		sk = c
		break
	if sk == null:
		print("[CLIP] no skeleton"); get_tree().quit(); return
	var fi := sk.find_bone("LeftFoot")
	var at: AnimationTree = null
	for c in p.find_children("*", "AnimationTree", true, false):
		at = c
		break
	var b: Vector2 = at.get("parameters/MovementStates/SLASH_tree/MoveStrafe/blend_position")
	print("[CLIP] skeleton=", sk.name, " foot_bone=", fi, " blend=", b)
	Input.action_press("move_up", 1.0)
	var t := 0.0
	var n := 0
	var prev := 0.0
	var rising := false
	var peaks: Array = []
	var last_peak := -1.0
	var zmin := 99.0
	var zmax := -99.0
	while n < 400:
		await get_tree().process_frame
		n += 1
		var z: float = sk.get_bone_pose_position(fi).z
		zmin = minf(zmin, z); zmax = maxf(zmax, z)
		if z > prev + 0.0005:
			rising = true
		elif z < prev - 0.0005 and rising:
			rising = false
			if t - last_peak > 0.15:
				peaks.append(t - last_peak)
				last_peak = t
		prev = z
		t += get_process_delta_time()
	Input.action_release("move_up")

	var avg := 0.0
	var cnt := 0
	for v in peaks:
		avg += float(v); cnt += 1
	avg = avg / maxf(float(cnt), 1.0)
	print("[CLIP] frames=%d t=%.2f peaks=%d period=%.4f z_range=%.4f..%.4f" % [n, t, cnt, avg, zmin, zmax])
	get_tree().quit()


func _sole_height(mi: MeshInstance3D) -> float:
	var sk: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if sk == null:
		for c in mi.get_parent().find_children("*", "Skeleton3D", true, false):
			sk = c
			break
	if sk == null:
		return -999.0
	var skin: Skin = mi.skin
	if skin == null:
		return -998.0
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var stride := bones.size() / verts.size()
	var mats: Array = []
	for i in skin.get_bind_count():
		var bn := skin.get_bind_bone(i)
		var bind: Transform3D = skin.get_bind_pose(i)
		var g: Transform3D = sk.get_bone_global_pose(bn) if bn >= 0 else Transform3D()
		mats.append(mi.global_transform * (sk.global_transform * g * bind))
	var lowest := 1e9
	for v in range(verts.size()):
		var p: Vector3 = Vector3.ZERO
		var base: int = v * stride
		for k in range(stride):
			var w: float = weights[base + k]
			if w <= 0.0:
				continue
			var bi: int = bones[base + k]
			if bi < 0 or bi >= mats.size():
				continue
			p += (mats[bi] as Transform3D) * verts[v] * w
		if p.y < lowest:
			lowest = p.y
	return lowest

func _soleprobe() -> void:
	var p = _find("Player") as CharacterBody3D
	if p == null:
		print("[SOLE] no player"); get_tree().quit(); return
	var mi: MeshInstance3D = null
	for c in p.find_children("*", "MeshInstance3D", true, false):
		var m := c as MeshInstance3D
		if m.mesh != null and m.skin != null:
			mi = m
			break
	if mi == null:
		print("[SOLE] no skinned mesh"); get_tree().quit(); return
	print("[SOLE] mesh=", mi.name, " player_y=%.4f" % p.global_position.y)
	var idle := await _sole_height(mi)
	print("[SOLE] IDLE lowest_vertex_y=%.4f (above ground = %.4f)" % [idle, idle])
	var skd: Skeleton3D = null
	for c in mi.get_parent().find_children("*", "Skeleton3D", true, false):
		skd = c
		break
	if skd != null:
		print("[SOLE] skel=", skd.name, " foot52_global_y=%.4f" % skd.get_bone_global_pose(52).origin.y)
		var t0 := 0.0
		var vals := ""
		while t0 < 1.2:
			await get_tree().process_frame
			vals += "%.3f " % skd.get_bone_global_pose(52).origin.y
			t0 += get_process_delta_time()
		print("[SOLE] foot52 over time: ", vals.substr(0, 160))
	Input.action_press("move_up", 1.0)
	var lo := 1e9
	var hi := -1e9
	var n := 0
	while n < 40:
		await get_tree().process_frame
		n += 1
		var h := await _sole_height(mi)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	Input.action_release("move_up")

	print("[SOLE] WALK lowest=%.4f highest=%.4f over %d samples" % [lo, hi, n])
	get_tree().quit()


func _attackrec() -> void:
	var p = _find("Player") as Node3D
	if p == null:
		get_tree().quit(); return
	var oldcam: Camera3D = get_viewport().get_camera_3d()
	if oldcam != null:
		var nn: Node = oldcam
		while nn != null and not (nn is CharacterBody3D):
			nn.set_process(false)
			nn.set_physics_process(false)
			nn = nn.get_parent()
	for cl in get_tree().root.get_children():
		if cl is CanvasLayer:
			(cl as CanvasLayer).visible = false
	var c := Camera3D.new()
	c.fov = 40.0
	get_tree().current_scene.add_child(c)
	c.make_current()
	var side := Vector3(1.0, 0.0, 0.55).normalized()
	await get_tree().create_timer(0.5).timeout
	var frames := int(args.get("frames", "60"))
	for i in frames:
		await get_tree().process_frame
		c.global_position = p.global_position + side * 4.3 + Vector3(0, 1.15, 0)
		c.look_at(p.global_position + Vector3(0, 0.75, 0), Vector3.UP)
		c.make_current()
		if i == 2 or i == 30:
			if p.has_method("attack"):
				p.attack()
	get_tree().quit()


## Head-to-body and shoulder-width-to-head, the two numbers the art director judged the hero on.
## Front portrait for the art director: camera in front of the hero, HUD off, hero idle and standing.
func _portrait() -> void:
	await get_tree().create_timer(1.6).timeout
	var p = _find("Player")
	if p == null:
		print("[PORTRAIT] no player"); get_tree().quit(); return
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in get_tree().root.find_children("*", "Control", true, false):
		(n as Control).visible = false
	if args.get("move", "0") == "1":
		Input.action_press("move_up")
		await get_tree().create_timer(float(args.get("msec", "1.1"))).timeout
		var pv = (p as CharacterBody3D).velocity if p is CharacterBody3D else Vector3.ZERO
		print("[MOVE] vel=", pv, " pos=", (p as Node3D).global_position)
		if "--apforce" in " ".join(OS.get_cmdline_user_args()):
			var f := ""
			for a in OS.get_cmdline_user_args():
				if a.begins_with("--apforce="):
					f = a.split("=")[1]
			var apf = p.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if apf != null:
				var tr = p.find_child("AnimStateTree", true, false)
				if tr != null:
					tr.active = false
				apf.play(f)
				apf.seek(0.6, true)
				print("[FORCE] play=", f, " len=", apf.current_animation_length, " clips=", apf.get_animation_list().size(), " has=", apf.has_animation(f), " cur=", apf.current_animation, " libs=", apf.get_animation_library_list(), " sample=", apf.get_animation_list().slice(313,317))
		var apx = p.find_child("AnimationPlayer", true, false)
		if apx != null:
			print("[MOVE] ap_current=", (apx as AnimationPlayer).current_animation, " pos=", (apx as AnimationPlayer).current_animation_position)
		var at = get_tree().root.find_child("AnimStateTree", true, false)
		if at != null:
			print("[MOVE] tree_active=", (at as AnimationTree).active, " anim=", (at as AnimationTree).get("parameters/MovementStates/current"))
	var cam := Camera3D.new()
	cam.fov = float(args.get("fov", "34"))
	var fwd: Vector3 = -(p as Node3D).global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	## yaw offset for a three-quarter view
	var yaw := float(args.get("yaw", "0"))
	if yaw != 0.0:
		fwd = fwd.rotated(Vector3.UP, deg_to_rad(yaw))
	var centre: Vector3 = (p as Node3D).global_position + Vector3(0.0, float(args.get("cy", "0.90")), 0.0)
	cam.global_position = centre + fwd * float(args.get("dist", "6.0"))
	if args.get("key", "0") == "1":
		var k := OmniLight3D.new()
		k.omni_range = 8.0
		k.light_energy = 3.2
		k.light_color = Color(1.0, 0.96, 0.90)
		k.position = centre + fwd * 2.2 + Vector3(0.0, 1.1, 0.0)
		get_tree().root.add_child(k)
		var f2 := OmniLight3D.new()
		f2.omni_range = 7.0
		f2.light_energy = 1.1
		f2.light_color = Color(0.70, 0.78, 1.0)
		f2.position = centre + fwd * 1.6 - Vector3(1.6, 0.0, 0.0) + Vector3(0.0, 0.6, 0.0)
		get_tree().root.add_child(f2)
	get_tree().root.add_child(cam)
	cam.look_at(centre, Vector3.UP)
	cam.make_current()
	for i in 8:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var nm: String = args.get("out", "/tmp/portrait.png")
	print("[PORTRAIT] saved err=", img.save_png(nm), " ", nm)
	get_tree().quit()


## Catalog render: one GLB from disk, same frame and light as the hero portraits, big number overlay.
func _catalog() -> void:
	await get_tree().create_timer(1.6).timeout
	var p = _find("Player")
	if p == null:
		print("[CAT] no player"); get_tree().quit(); return
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in get_tree().root.find_children("*", "Control", true, false):
		(n as Control).visible = false
	var path: String = args.get("cat", "")
	if path == "":
		print("[CAT] no --cat"); get_tree().quit(); return
	var inst: Node = null
	if path.begins_with("res://"):
		var ps := load(path)
		if ps == null:
			print("[CAT] resload fail ", path); get_tree().quit(); return
		inst = ps.instantiate()
	else:
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		var err := doc.append_from_file(path, st)
		if err != OK:
			print("[CAT] loadfail ", err, " ", path); get_tree().quit(); return
		inst = doc.generate_scene(st)
	var holder := Node3D.new()
	get_tree().root.add_child(holder)
	holder.add_child(inst)
	for m in p.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).visible = false
	var clip := ""
	var sk0: Skeleton3D = null
	for skx in inst.find_children("*", "Skeleton3D", true, false):
		sk0 = skx; break
	if sk0 != null:
		var nfix := 0
		for mfix in inst.find_children("*", "MeshInstance3D", true, false):
			var mif := mfix as MeshInstance3D
			if mif.skin != null:
				mif.skeleton = mif.get_path_to(sk0)
				nfix += 1
		print("[CAT] skelfix meshes=", nfix, " skel=", sk0.name)
	var ap: AnimationPlayer = null
	for a in inst.find_children("*", "AnimationPlayer", true, false):
		ap = a; break
	if ap != null and ap.get_animation_list().size() > 0 and args.get("noanim", "0") != "1":
		var best := String(args.get("clip", ""))
		if best == "":
			for nm in ap.get_animation_list():
				if String(nm).to_lower().contains("idle"):
					best = String(nm); break
		if best == "":
			best = String(ap.get_animation_list()[0])
		ap.play(best)
		ap.seek(float(args.get("at", "0.45")), true)
		clip = best
	holder.rotation_degrees = Vector3(float(args.get("rx", "0")), float(args.get("ry", "0")), 0.0)
	for i in 4:
		await get_tree().process_frame
	var box := AABB()
	var first := true
	var skel: Skeleton3D = null
	for sk in inst.find_children("*", "Skeleton3D", true, false):
		skel = sk; break
	if skel != null and skel.get_bone_count() > 0:
		var bmin := Vector3(1e9, 1e9, 1e9)
		var bmax := Vector3(-1e9, -1e9, -1e9)
		for bi in skel.get_bone_count():
			var wp: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
			bmin = bmin.min(wp); bmax = bmax.max(wp)
		box = AABB(bmin, bmax - bmin).grow(float(args.get("pad", "0.16")))
		print("[CAT] bonebox=", box)
		for m3 in inst.find_children("*", "MeshInstance3D", true, false):
			var mi3 := m3 as MeshInstance3D
			if mi3.skin != null and mi3.skin.get_bind_count() > 0:
				var kk := mi3.skin.get_bind_pose(0).basis.get_scale()
				print("[CAT] skin binds=", mi3.skin.get_bind_count(), " k0=", kk, " meshaabb=", mi3.get_aabb().size)
				break
		first = false
	if first:
		for m in inst.find_children("*", "MeshInstance3D", true, false):
			var mm := m as MeshInstance3D
			if mm.mesh == null: continue
			var b: AABB = mm.global_transform * mm.get_aabb()
			if first: box = b; first = false
			else: box = box.merge(b)
	if first:
		print("[CAT] nomesh ", path); get_tree().quit(); return
	var target := float(args.get("h", "2.0"))
	var s := target / maxf(box.size.y, 0.001)
	holder.scale = Vector3.ONE * s
	holder.position = Vector3(
		(p as Node3D).global_position.x - (box.position.x + box.size.x * 0.5) * s,
		(p as Node3D).global_position.y - box.position.y * s,
		(p as Node3D).global_position.z - (box.position.z + box.size.z * 0.5) * s)
	print("[CAT] box=", box, " holderpos=", holder.position, " ppos=", (p as Node3D).global_position, " nchild=", inst.get_child_count())
	for mm2 in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := mm2 as MeshInstance3D
		var sks = mi.get_node_or_null(mi.skeleton) if mi.skeleton != NodePath() else null
		print("[CAT] mesh ", mi.name, " gtscale=", mi.global_transform.basis.get_scale(), " skel=", sks, " skelscale=", (sks as Node3D).global_transform.basis.get_scale() if sks else Vector3.ZERO, " aabb=", mi.get_aabb())
		var act: Material = mi.get_active_material(0)
		var info := "none"
		if act is StandardMaterial3D:
			var st6 := act as StandardMaterial3D
			info = "albedo=%s rough=%.2f metal=%.2f" % [st6.albedo_texture, st6.roughness, st6.metallic]
		print("[CAT] mat ", mi.name, " -> ", act, " ", info, " override=", mi.material_override)
	if args.get("matimage", "0") == "1":
		for mmy in inst.find_children("*", "MeshInstance3D", true, false):
			var miy := mmy as MeshInstance3D
			var old2: Material = miy.get_active_material(0)
			if old2 is StandardMaterial3D:
				var t2: Texture2D = (old2 as StandardMaterial3D).albedo_texture
				if t2 != null:
					var im2: Image = t2.get_image()
					if im2 != null and im2.get_width() > 0:
						var nm2 := StandardMaterial3D.new()
						nm2.albedo_texture = ImageTexture.create_from_image(im2)
						miy.material_override = nm2
						print("[CAT] matimage ", miy.name, " im=", im2.get_size(), " fmt=", im2.get_format())
	if args.get("matfresh", "0") == "1":
		for mmx in inst.find_children("*", "MeshInstance3D", true, false):
			var mix := mmx as MeshInstance3D
			var old: Material = mix.get_active_material(0)
			if old is StandardMaterial3D and (old as StandardMaterial3D).albedo_texture != null:
				var nm := StandardMaterial3D.new()
				nm.albedo_texture = (old as StandardMaterial3D).albedo_texture
				mix.material_override = nm
				print("[CAT] matfresh ", mix.name, " tex=", nm.albedo_texture.get_size())
	if args.get("uvprobe", "0") == "1":
		for mmu in inst.find_children("*", "MeshInstance3D", true, false):
			var miu := mmu as MeshInstance3D
			if miu.mesh == null:
				continue
			for si in miu.mesh.get_surface_count():
				var arr := miu.mesh.surface_get_arrays(si)
				var uvs = arr[Mesh.ARRAY_TEX_UV]
				var uvs2 = arr[Mesh.ARRAY_TEX_UV2]
				var vs = arr[Mesh.ARRAY_VERTEX]
				var n1 := -1
				var n2 := -1
				var firstuv := "none"
				if uvs != null:
					n1 = uvs.size()
					if n1 > 0:
						firstuv = str(uvs[0])
				if uvs2 != null:
					n2 = uvs2.size()
				print("[CAT] uvprobe ", miu.name, " s", si, " verts=", vs.size() if vs != null else -1, " uv=", n1, " uv2=", n2, " uv0=", firstuv)
	if args.get("matfix", "0") == "1":
		for mmf in inst.find_children("*", "MeshInstance3D", true, false):
			var mif := mmf as MeshInstance3D
			var matf: Material = mif.get_active_material(0)
			if matf is StandardMaterial3D:
				var stf := matf as StandardMaterial3D
				if stf.albedo_texture != null:
					var alb: String = stf.albedo_texture.resource_path
					var orm: String = alb.replace("_basecolor.jpg", "_orm.jpg").replace("_basecolor.png", "_orm.jpg")
					if orm != alb and ResourceLoader.exists(orm):
						var t: Texture2D = load(orm)
						stf.metallic_texture = t
						stf.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
						stf.roughness_texture = t
						stf.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
						stf.ao_enabled = true
						stf.ao_texture = t
						stf.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
						stf.metallic = 1.0
						stf.roughness = 1.0
						var im: Image = stf.albedo_texture.get_image()
						var px := Color(0,0,0)
						if im != null and im.get_width() > 0:
							px = im.get_pixel(im.get_width()/2, im.get_height()/2)
						print("[CAT] matfix ", mif.name, " orm=", orm.get_file(), " tex=", stf.albedo_texture, " size=", stf.albedo_texture.get_size(), " px=", px)
						if args.get("srgb", "0") == "1":
							stf.albedo_texture_force_srgb = true
						if args.get("matred", "0") == "1":
							stf.albedo_color = Color(1, 0, 0)
	if String(args.get("weaponsocket", "")) != "" and skel != null:
		var wn2: String = String(args.get("weaponsocket", ""))
		if skel.find_bone(wn2) >= 0:
			var ba := BoneAttachment3D.new()
			ba.bone_name = wn2
			skel.add_child(ba)
			for mmw in inst.find_children("*", "MeshInstance3D", true, false):
				var sp := mmw as MeshInstance3D
				if String(sp.name).begins_with("Spear"):
					sp.reparent(ba, false)
					sp.transform = Transform3D(Basis().scaled(Vector3.ONE * float(args.get("weaponscale", "1.0"))), Vector3.ZERO)
					print("[CAT] socket ", sp.name, " -> ", wn2, " len=", sp.get_aabb().size.y * float(args.get("weaponscale", "1.0")))
	if args.get("srgbonly", "0") == "1":
		for mms in inst.find_children("*", "MeshInstance3D", true, false):
			var mis := mms as MeshInstance3D
			var mat: Material = mis.get_active_material(0)
			if mat is StandardMaterial3D:
				var stx := mat as StandardMaterial3D
				if stx.albedo_texture != null:
					stx.albedo_texture_force_srgb = true
					print("[CAT] srgbonly ", mis.name, " tex=", stx.albedo_texture.resource_path)
	var cam := Camera3D.new()
	cam.fov = float(args.get("fov", "34"))
	var fwd: Vector3 = -(p as Node3D).global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var yaw := float(args.get("yaw", "0"))
	if yaw != 0.0:
		fwd = fwd.rotated(Vector3.UP, deg_to_rad(yaw))
	var centre: Vector3 = (p as Node3D).global_position + Vector3(0.0, float(args.get("cy", "1.00")), 0.0)
	cam.global_position = centre + fwd * float(args.get("dist", "4.6"))
	if args.get("key", "1") == "1":
		var k := OmniLight3D.new()
		k.omni_range = 9.0
		k.light_energy = float(args.get("ken", "1.6"))
		k.light_color = Color(1.0, 0.96, 0.90)
		k.position = centre + fwd * 2.6 + Vector3(0.0, 1.4, 0.0)
		get_tree().root.add_child(k)
		var f2 := OmniLight3D.new()
		f2.omni_range = 8.0
		f2.light_energy = float(args.get("fen", "0.7"))
		f2.light_color = Color(0.70, 0.78, 1.0)
		f2.position = centre + fwd * 1.6 - Vector3(1.6, 0.0, 0.0) + Vector3(0.0, 0.6, 0.0)
		get_tree().root.add_child(f2)
	get_tree().root.add_child(cam)
	cam.look_at(centre, Vector3.UP)
	cam.make_current()
	print("[CAT] camp=", cam.global_position, " centre=", centre, " dist=", cam.global_position.distance_to(centre), " fov=", cam.fov, " aspect=", get_viewport().get_visible_rect().size, " keep=", cam.keep_aspect, " modelcenter=", holder.position + box.get_center() * s, " modelsize=", box.size * s)
	var layer := CanvasLayer.new()
	layer.layer = 120
	get_tree().root.add_child(layer)
	var lab := Label.new()
	lab.text = String(args.get("num", ""))
	lab.add_theme_font_size_override("font_size", int(args.get("fs", "150")))
	lab.add_theme_color_override("font_color", Color(1, 1, 1))
	lab.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.06))
	lab.add_theme_constant_override("outline_size", 16)
	layer.add_child(lab)
	lab.position = Vector2(float(args.get("nx", "20")), float(args.get("ny", "16")))
	for i in 8:
		await get_tree().process_frame
	var seq: String = String(args.get("seq", ""))
	if seq != "" and ap != null:
		var out_pat: String = String(args.get("out", "/tmp/cat_%d.png"))
		var ts: PackedStringArray = seq.split(",")
		var idx := 0
		ap.play(clip)
		for st2 in ts:
			ap.seek(float(st2), true)
			for i2 in 3:
				await get_tree().process_frame
			var im2 := get_viewport().get_texture().get_image()
			var f2: String = out_pat.replace("%d", str(idx))
			im2.save_png(f2)
			print("[SEQ] ", idx, " t=", st2, " -> ", f2)
			idx += 1
		get_tree().quit()
		return
	var img := get_viewport().get_texture().get_image()
	var nm: String = args.get("out", "/tmp/cat.png")
	print("[CAT] clip=", clip, " h=", snappedf(box.size.y, 0.01), " s=", snappedf(s, 0.001), " saved=", img.save_png(nm), " ", nm)
	get_tree().quit()


func _proportions() -> void:
	await get_tree().create_timer(1.2).timeout
	var p = _find("Player")
	if p == null:
		print("[PROP] no player"); get_tree().quit(); return
	var sk: Skeleton3D = null
	for c in p.find_children("*", "Skeleton3D", true, false):
		sk = c; break
	if sk == null:
		print("[PROP] no skeleton"); get_tree().quit(); return
	var top := -1e9
	var bottom := 1e9
	for n in p.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null: continue
		var box: AABB = m.global_transform * m.get_aabb()
		top = maxf(top, box.position.y + box.size.y)
		bottom = minf(bottom, box.position.y)
	var names := []
	for i in sk.get_bone_count():
		var bn := sk.get_bone_name(i)
		var low := bn.to_lower()
		if low.contains("head") or low.contains("neck") or low.contains("arm") or low.contains("shoulder") or low.contains("clavicle"):
			names.append(bn)
	print("[PROP] bones=", names)
	var hb := sk.find_bone("Head")
	var neck := sk.find_bone("Neck")
	var la := sk.find_bone("LeftUpperArm")
	var ra := sk.find_bone("RightUpperArm")
	if la < 0: la = sk.find_bone("LeftShoulder")
	if ra < 0: ra = sk.find_bone("RightShoulder")
	var base := sk.global_transform
	var head_y := (base * sk.get_bone_global_pose(hb).origin).y if hb >= 0 else 0.0
	var neck_y := (base * sk.get_bone_global_pose(neck).origin).y if neck >= 0 else head_y
	var lw := (base * sk.get_bone_global_pose(la).origin) if la >= 0 else Vector3.ZERO
	var rw := (base * sk.get_bone_global_pose(ra).origin) if ra >= 0 else Vector3.ZERO
	var H := top - bottom
	var head_h := top - neck_y
	var shoulder := lw.distance_to(rw)
	## Geometry, not bones: every model shares knight_manny's skeleton, so the bones read the same for all
	## five. The model's own head width and shoulder width are what the art director judged.
	var head_hw := 0.0
	var sh_hw := 0.0
	var top_v := -1e9
	for n in p.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null: continue
		var xf := m.global_transform
		for si in m.mesh.get_surface_count():
			var arr = m.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v in verts:
				var w: Vector3 = xf * v
				top_v = maxf(top_v, w.y)
				if w.y > neck_y:
					head_hw = maxf(head_hw, absf(w.x))
				elif w.y > neck_y - 0.14 and w.y < neck_y - 0.02:
					sh_hw = maxf(sh_hw, absf(w.x))
	print("[PROP] geo top=%.3f head_w=%.3f shoulder_w=%.3f shoulder_per_head=%.2f" % [top_v, head_hw * 2.0, sh_hw * 2.0, (sh_hw * 2.0) / maxf(head_hw * 2.0, 0.001)])
	print("[PROP] height=%.3f top=%.3f bottom=%.3f neck_y=%.3f head_h=%.3f body_per_head=%.2f shoulder=%.3f shoulder_per_head=%.2f" % [H, top, bottom, neck_y, head_h, H / maxf(head_h, 0.001), shoulder, shoulder / maxf(head_h, 0.001)])
	get_tree().quit()


func _plantprobe() -> void:
	var p = _find("Player") as CharacterBody3D
	if p == null:
		print("[PLANT] no player"); get_tree().quit(); return
	var sk: Skeleton3D = null
	for c in p.find_children("*", "Skeleton3D", true, false):
		sk = c
		break
	if sk == null:
		print("[PLANT] no skeleton"); get_tree().quit(); return
	## Walk in the middle of the map: the spawn faces a wall and the body hits the boundary clamp in
	## under a second, after which the animation keeps cycling in place and every foot reading is junk.
	var mid := Vector3((RaadSpec.MAP_MIN.x + RaadSpec.MAP_MAX.x) * 0.5, p.global_position.y,
		(RaadSpec.MAP_MIN.y + RaadSpec.MAP_MAX.y) * 0.5)
	p.rotation.y += PI
	await get_tree().physics_frame
	print("[PLANT] turned to y=", p.rotation.y)
	var li := sk.find_bone("LeftFoot")
	var ri := sk.find_bone("RightFoot")
	Input.action_press("move_up", float(args.get("throttle", "1.0")))
	if args.get("sprint", "0") == "1":
		## Input.action_press only flips the action state for polling; the player reads the press from
		## _input, so the sprint trigger needs a real action event.
		var ev := InputEventAction.new()
		ev.action = "dodge_dash"
		ev.pressed = true
		Input.parse_input_event(ev)
		print("[PLANT] sprint held")
	if args.get("sprint", "0") == "1":
		## let the sprint state settle before sampling: the transition takes ~0.5 s and the first frames
		## of a sample taken across it are walk frames, which dilutes every number
		for _i in 45:
			await get_tree().process_frame
	var n := 0
	var recs: Array = []
	while n < 150:
		await get_tree().process_frame
		n += 1
		var lw: Vector3 = sk.global_transform * sk.get_bone_global_pose(li).origin
		var rw: Vector3 = sk.global_transform * sk.get_bone_global_pose(ri).origin
		var bl := sk.get_node_or_null("FootProbe0") as Node3D
		var br := sk.get_node_or_null("FootProbe1") as Node3D
		if bl != null:
			lw = bl.global_position
		if br != null:
			rw = br.global_position
		var fl = p.get("_foot_locked")
		var l0: bool = fl[0] if fl != null else false
		var l1: bool = fl[1] if fl != null else false
		recs.append([lw, rw, p.global_position, l0, l1])
		if args.get("sprint", "0") == "1" and n % 10 == 0:
			var ap := p.get_node_or_null("knight_manny/AnimationPlayer") as AnimationPlayer
			var at2 = p.get("animation_tree")
			print("[TS] loco=", at2.get("parameters/MovementStates/SLASH_tree/MoveStrafe/TS/scale"))
			var li2 := sk.find_bone("LeftFoot")
			var lf: Vector3 = sk.get_bone_global_pose(li2).origin
			print("[SPRINT] f=", n, " state=", at2.get("parameters/MovementStates/playback").get_current_node(), " lfY=", snappedf(lf.y, 0.001), " lfZ=", snappedf(lf.z, 0.001))

	Input.action_release("move_up")
	p.call("_report_lockh")

	## lowest 25% of each foot's height = its contact phase; drift inside that phase = skating
	for side in 2:
		var ys: Array = []
		for r in recs:
			ys.append((r[side] as Vector3).y)
		var sorted_ys := ys.duplicate()
		sorted_ys.sort()
		var thr: float = sorted_ys[int(sorted_ys.size() * 0.25)]
		var runs: Array = []
		var cur: Array = []
		for i in recs.size():
			if (recs[i][side] as Vector3).y <= thr:
				cur.append(i)
			elif cur.size() > 0:
				runs.append(cur); cur = []
		if cur.size() > 0:
			runs.append(cur)
		var out := ""
		for run in runs:
			if run.size() < 3:
				continue
			var a: Vector3 = recs[run[0]][side]
			var b: Vector3 = recs[run[run.size() - 1]][side]
			var drift := Vector2(b.x - a.x, b.z - a.z).length()
			var bodyd: float = (recs[run[run.size() - 1]][2] as Vector3).distance_to(recs[run[0]][2])
			var slips: Array = []
			var bspd: Array = []
			var rels: Array = []
			for i in range(run[0] + 1, run[run.size() - 1] + 1):
				var f0: Vector3 = recs[i - 1][side]
				var f1: Vector3 = recs[i][side]
				var fv := Vector2(f1.x - f0.x, f1.z - f0.z) * 60.0
				var p0: Vector3 = recs[i - 1][2]
				var p1: Vector3 = recs[i][2]
				var bv := Vector2(p1.x - p0.x, p1.z - p0.z) * 60.0
				slips.append(fv.length())
				bspd.append(bv.length())
				rels.append((fv - bv).length())
			slips.sort()
			bspd.sort()
			rels.sort()
			var med_slip: float = slips[int(slips.size() / 2.0)]
			var med_b: float = bspd[int(bspd.size() / 2.0)]
			var pct: float = 100.0 * med_slip / max(0.001, med_b)
			var med_rel: float = rels[int(rels.size() / 2.0)]
			var lo: int = run[0]
			for i in run:
				if (recs[i][side] as Vector3).y < (recs[lo][side] as Vector3).y:
					lo = i
			var lo_rel: float = 0.0
			if lo > 0 and lo < recs.size() - 1:
				var fa: Vector3 = recs[lo - 1][side]
				var fb: Vector3 = recs[lo + 1][side]
				var pa: Vector3 = recs[lo - 1][2]
				var pb: Vector3 = recs[lo + 1][2]
				lo_rel = ((Vector2(fb.x - fa.x, fb.z - fa.z) - Vector2(pb.x - pa.x, pb.z - pa.z)) * 30.0).length()
			var prof := ""
			for rv in rels:
				prof += "%.1f " % rv
			var fv_low := Vector2.ZERO
			var bv_low := Vector2.ZERO
			if lo > 0 and lo < recs.size() - 1:
				var fa: Vector3 = recs[lo - 1][side]
				var fb: Vector3 = recs[lo + 1][side]
				var pa: Vector3 = recs[lo - 1][2]
				var pb: Vector3 = recs[lo + 1][2]
				fv_low = Vector2(fb.x - fa.x, fb.z - fa.z) * 30.0
				bv_low = Vector2(pb.x - pa.x, pb.z - pa.z) * 30.0
			out += "run(%d) maxrel=%.2f fv=(%.2f,%.2f) bv=(%.2f,%.2f) | " % [run.size(), rels[rels.size() - 1], fv_low.x, fv_low.y, bv_low.x, bv_low.y]
		print("[PLANT] %s contact_thr=%.3f %s" % ["LEFT" if side == 0 else "RIGHT", thr, out])
		## planted fraction: a foot that is really on the ground reads ~0 world speed. Report the share of
		## the cycle each foot spends under 2 % of the body speed, plus the minimum it ever reaches.
		var spd: Array = []
		var bmean := 0.0
		var bn := 0
		for i in range(1, recs.size()):
			var a3: Vector3 = recs[i - 1][side]
			var b3: Vector3 = recs[i][side]
			spd.append(Vector2(b3.x - a3.x, b3.z - a3.z).length() * 60.0)
			var pa3: Vector3 = recs[i - 1][2]
			var pb3: Vector3 = recs[i][2]
			bmean += Vector2(pb3.x - pa3.x, pb3.z - pa3.z).length() * 60.0
			bn += 1
		bmean /= float(max(1, bn))
		var lim: float = maxf(0.08, 0.02 * bmean)
		var planted := 0
		var mn2 := 999.0
		for v in spd:
			var f: float = v
			if f < mn2:
				mn2 = f
			if f < lim:
				planted += 1
		## steady-state speed: the last 60 samples, after the acceleration ramp, so the number the parent
		## reads is the speed the hero actually holds rather than a mean diluted by the ramp.
		var tail := 0.0
		var tn := 0
		for i in range(max(1, recs.size() - 60), recs.size()):
			var pa5: Vector3 = recs[i - 1][2]
			var pb5: Vector3 = recs[i][2]
			tail += Vector2(pb5.x - pa5.x, pb5.z - pa5.z).length() * 60.0
			tn += 1
		tail /= float(max(1, tn))
		print("[PLANT2] %s body=%.2f m/s tail=%.2f m/s lim=%.2f min=%.2f planted=%.0f%%" % ["LEFT" if side == 0 else "RIGHT", bmean, tail, lim, mn2, 100.0 * planted / max(1, spd.size())])
		## lock duty: how much of the cycle the IK held the foot, and how still the foot was in each
		## state. A lock that is on but the foot still slides shows up as lockplant < lockduty.
		var lockn := 0
		var lockplant := 0
		var freen := 0
		var freeplant := 0
		for i in range(1, recs.size()):
			var a4: Vector3 = recs[i - 1][side]
			var b4: Vector3 = recs[i][side]
			var v4: float = Vector2(b4.x - a4.x, b4.z - a4.z).length() * 60.0
			var lk: bool = recs[i][3 + side]
			if lk:
				lockn += 1
				if v4 < lim:
					lockplant += 1
			else:
				freen += 1
				if v4 < lim:
					freeplant += 1
		print("[LOCKDUTY] %s locked=%d/%d still_in_lock=%.0f%% | free=%d still_free=%.0f%%" % [
			"LEFT" if side == 0 else "RIGHT", lockn, lockn + freen,
			100.0 * lockplant / max(1, lockn), freen, 100.0 * freeplant / max(1, freen)])
	get_tree().quit()


# ---------------------------------------------------------------- clip symmetry probe
func _sym_profile(pts: Array) -> String:
	var ys: Array = []
	for v in pts:
		ys.append((v as Vector3).y)
	var sorted_ys := ys.duplicate()
	sorted_ys.sort()
	var thr: float = sorted_ys[int(sorted_ys.size() * 0.25)]
	var spd: Array = []
	for i in range(1, pts.size()):
		if (pts[i] as Vector3).y > thr:
			continue
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		spd.append(Vector2(b.x - a.x, b.z - a.z).length() * 60.0)
	if spd.is_empty():
		return "none"
	spd.sort()
	var med: float = spd[int(spd.size() / 2.0)]
	return "%.2f" % med

func _symprobe() -> void:
	var p = _find("Player")
	if p == null:
		print("[SYM] no player"); get_tree().quit(); return
	var sk: Skeleton3D = null
	for c in p.find_children("*", "Skeleton3D", true, false):
		sk = c
		break
	var ap: AnimationPlayer = null
	for c in p.find_children("*", "AnimationPlayer", true, false):
		ap = c
		break
	if sk == null or ap == null:
		print("[SYM] missing sk=", sk, " ap=", ap); get_tree().quit(); return
	var li := sk.find_bone("LeftFoot")
	var ri := sk.find_bone("RightFoot")
	var cands: Array = []
	for nm in ap.get_animation_list():
		var ln := String(nm).to_lower()
		if ln.contains("walk") or ln.contains("run") or ln.contains("sprint") or ln.contains("jog"):
			cands.append(nm)
	print("[SYM] candidates=", cands.size())
	var tree: AnimationTree = p.get("animation_tree")
	if tree != null:
		tree.active = false
	for nm in cands:
		ap.play(nm)
		var L: Array = []
		var R: Array = []
		for i in 90:
			await get_tree().process_frame
			L.append(sk.get_bone_global_pose(li).origin)
			R.append(sk.get_bone_global_pose(ri).origin)
		var sl := _sym_profile(L)
		var sr := _sym_profile(R)
		var ratio := 0.0
		if sl != "none" and sr != "none":
			ratio = float(sl) / maxf(0.001, float(sr))
		print("[SYM] %s L=%s R=%s ratio=%.2f" % [nm, sl, sr, ratio])
	get_tree().quit()


# ---------------------------------------------------------------- measurement frame (art director)
func _measure() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		cam.set_process(false)
		cam.set_physics_process(false)
		cam.global_position = Vector3(10.34, 2.09, 1.86)
		cam.rotation_degrees = Vector3(-5.73, -104.32, 0)
		cam.fov = 72.0
	print("[MEASURE] cam=", cam.global_position if cam != null else "none", " vp=", get_viewport().get_visible_rect().size)
	for i in 8:
		await get_tree().process_frame
	## The reviewer's canvas has no HUD in it (their HUD lives in the page, not the canvas). Ours is drawn
	## inside the canvas, so it has to be hidden or it lands in the measured regions.
	var hidden := 0
	for n in get_tree().root.get_children():
		if n is CanvasLayer:
			(n as CanvasLayer).visible = false
			hidden += 1
	print("[MEASURE] canvas layers hidden=", hidden)
	var space := get_viewport().world_3d.direct_space_state
	for pt in [Vector2(340, 270), Vector2(320, 260), Vector2(360, 285), Vector2(340, 245)]:
		var o: Vector3 = cam.project_ray_origin(pt)
		var d: Vector3 = cam.project_ray_normal(pt)
		var q := PhysicsRayQueryParameters3D.create(o, o + d * 60.0)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			print("[MAT] ", pt, " no hit")
		else:
			var col = hit["collider"]
			var nm := ""
			var mat := ""
			if col is Node:
				nm = (col as Node).name
				var mi := col as MeshInstance3D
				if mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
					var m = mi.get_active_material(0)
					if m != null:
						mat = m.resource_path
			print("[MAT] ", pt, " node=", nm, " mat=", mat, " pos=", hit["position"])
			if col is Node:
				var par := (col as Node).get_parent()
				for sib in par.get_children():
					var sm := sib as MeshInstance3D
					if sm != null and sm.mesh != null and sm.mesh.get_surface_count() > 0:
						var mm = sm.get_active_material(0)
						print("[MAT]   sib=", sm.name, " mat=", mm.resource_path if mm != null else "none")
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png("/tmp/meas_godot.png")
	print("[MEASURE] saved err=", err, " size=", img.get_size())
	get_tree().quit()


# ---------------------------------------------------------------- plain frame from the game camera
func _shot() -> void:
	for i in 10:
		await get_tree().process_frame
	if args.get("hidemm", "0") == "1":
		var nm := 0
		for n in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
			(n as MultiMeshInstance3D).visible = false
			nm += 1
		print("[SHOT] multimesh hidden=", nm)
	if args.get("gatelig", "0") == "1":
		var gl := OmniLight3D.new()
		gl.position = Vector3(72.0, 8.0, RaadSpec.street_bow(72.0) + 12.0)
		gl.omni_range = 24.0
		gl.light_energy = 2.0
		gl.light_color = Color(0.60, 0.68, 0.95)
		get_tree().root.get_node("/root/VillageLevel").add_child(gl)
		print("[LIG] added")
	if args.get("redstone", "0") == "1":
		var nred := 0
		for mi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			var sm := m.material_override as StandardMaterial3D
			if sm == null:
				continue
			if sm.albedo_texture != null and String(sm.albedo_texture.resource_path).contains("old_stone_wall"):
				sm.albedo_color = Color(1, 0, 0)
				sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				nred += 1
		for mm in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
			var m2 := mm as MultiMeshInstance3D
			var sm2 := m2.material_override as StandardMaterial3D
			if sm2 != null and sm2.albedo_texture != null and String(sm2.albedo_texture.resource_path).contains("old_stone_wall"):
				sm2.albedo_color = Color(1, 0, 0)
				nred += 1
		print("[RED] materials tinted=", nred)
	if args.get("tint", "0") == "1":
		var gz2 := get_tree().root.get_node_or_null("/root/VillageLevel/Village/@Node3D@21")
		if gz2 != null:
			for mi in gz2.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				for si in m.mesh.get_surface_count():
					var som := m.get_surface_override_material(si) as ShaderMaterial
					if som == null:
						print("[TINT] s", si, " no shader override")
						continue
					var cp := som.duplicate() as ShaderMaterial
					var t: Vector3 = cp.get_shader_parameter("tint")
					cp.set_shader_parameter("tint", t * float(args.get("tf", "0.6")))
					m.set_surface_override_material(si, cp)
					print("[TINT] s", si, " ", t, " -> ", t * float(args.get("tf", "0.6")))
	if args.get("gaz", "0") == "1":
		var gz := get_tree().root.get_node_or_null("/root/VillageLevel/Village/@Node3D@21")
		if gz != null:
			for mi in gz.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				var info := ""
				for si in m.mesh.get_surface_count():
					info += " s%d=%s" % [si, m.mesh.surface_get_material(si)]
				print("[GAZ] ", m.get_path(), " ovr=", m.material_override, info)
				var am := m.get_active_material(0) as StandardMaterial3D
				if am != null:
					print("[GAZ]  active0=", am.albedo_color, " emis=", am.emission_enabled, " emis_c=", am.emission, " tex=", am.albedo_texture, " shade=", am.shading_mode, " rough=", am.roughness)
				var som := m.get_surface_override_material(0) as ShaderMaterial
				if som != null:
					var vals := {}
					if som.shader != null:
						for u in som.shader.get_shader_uniform_list():
							var un: String = str(u.get("name", ""))
							vals[un] = "x"
					print("[GAZ]  shaderpath=", som.shader.resource_path if som.shader != null else "none")
					print("[GAZ]  uniforms=", vals)
	if args.get("villist", "0") == "1":
		var vil := get_tree().root.get_node_or_null("/root/VillageLevel/Village")
		if vil != null:
			for c in vil.get_children():
				var box := AABB()
				var first := true
				for mi in c.find_children("*", "MeshInstance3D", true, false):
					var m2 := mi as MeshInstance3D
					if m2.mesh == null: continue
					var b2: AABB = m2.global_transform * m2.get_aabb()
					box = b2 if first else box.merge(b2)
					first = false
				print("[VIL] ", c.name, " meshes=", c.find_children("*", "MeshInstance3D", true, false).size(), " box=", box)
	var hn: String = args.get("hidenode", "")
	if hn != "":
		var nd := get_tree().root.get_node_or_null(hn)
		if nd != null:
			(nd as Node3D).visible = false
			print("[SHOT] hidden ", hn)
		else:
			print("[SHOT] no node ", hn)
	if args.get("skyoff", "0") == "1":
		for w in get_tree().root.find_children("*", "WorldEnvironment", true, false):
			var we := w as WorldEnvironment
			if we.environment != null:
				var e: Environment = we.environment
				e.background_mode = Environment.BG_COLOR
				e.background_color = Color(0, 0, 0)
				e.sky = null
				print("[SHOT] sky off")
	if args.get("hidehouse", "0") == "1":
		var nh := 0
		for n in get_tree().root.find_children("House*", "Node3D", true, false):
			(n as Node3D).visible = false
			nh += 1
		print("[SHOT] houses hidden=", nh)
	if args.get("hidebd", "0") == "1":
		var bd := get_tree().root.find_child("SkyBackdrop", true, false)
		if bd != null:
			(bd as Node3D).visible = false
			print("[SHOT] backdrop hidden")
	await get_tree().process_frame
	for _i in 6:
		await get_tree().process_frame
	var hp2 := Vector3(29.09, 5.35, 12.13)
	var near := []
	for n in get_tree().current_scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var box: AABB = mi.global_transform * mi.get_aabb()
		if box.grow(1.0).has_point(hp2):
			var m = mi.get_active_material(0)
			var alb := "n/a"
			if m is StandardMaterial3D:
				alb = str((m as StandardMaterial3D).albedo_color)
			near.append([mi.name, alb, box.size])
	for e in near:
		print("[NEAR] ", e[0], " albedo=", e[1], " size=", e[2])
	for n in get_tree().current_scene.find_children("Gazebo*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for si in mi.mesh.get_surface_count():
			var m = mi.mesh.surface_get_material(si)
			print("[GZ] surf=", si, " class=", m.get_class() if m != null else "null",
				" albedo=", (m as StandardMaterial3D).albedo_color if m is StandardMaterial3D else "n/a",
				" tex=", ((m as StandardMaterial3D).albedo_texture.resource_path if (m is StandardMaterial3D and (m as StandardMaterial3D).albedo_texture != null) else "none"))
	var cam := get_viewport().get_camera_3d()
	var space := get_viewport().world_3d.direct_space_state
	for pt in [Vector2(340, 270), Vector2(320, 250), Vector2(355, 285)]:
		var o: Vector3 = cam.project_ray_origin(pt)
		var d: Vector3 = cam.project_ray_normal(pt)
		var q := PhysicsRayQueryParameters3D.create(o, o + d * 80.0)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			print("[ROOF] ", pt, " no hit")
			continue
		var col = hit["collider"]
		print("[ROOF] ", pt, " node=", (col as Node).name, " pos=", hit["position"])
		var hp: Vector3 = hit["position"]
		var stack: Array = [get_tree().current_scene]
		while not stack.is_empty():
			var nd: Node = stack.pop_back()
			for c in nd.get_children():
				stack.append(c)
			var mi2 := nd as MeshInstance3D
			if mi2 != null and mi2.mesh != null:
				var aabb := mi2.get_aabb()
				var local := mi2.to_local(hp)
				if aabb.has_point(local):
					var mm2 = mi2.get_active_material(0)
					print("[ROOF] inside mesh=", mi2.name, " mat=", mm2.resource_path if mm2 != null else "builtin",
						" albedo=", (mm2.albedo_color if mm2 is StandardMaterial3D else "n/a"))
		var par: Node = (col as Node).get_parent()
		for sib in par.get_children():
			var mi := sib as MeshInstance3D
			if mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				for si in mi.mesh.get_surface_count():
					var m = mi.get_active_material(si)
					print("[ROOF]   mesh=", mi.name, " surf=", si, " mat=", m.resource_path if m != null else "builtin")
	var img := get_viewport().get_texture().get_image()
	print("[SHOT] saved err=", img.save_png("/tmp/shot.png"), " size=", img.get_size())
	_pick(88.0, 250.0)
	_pick(86.0, 320.0)

## Which visual mesh actually owns a screen pixel. Projects every MeshInstance3D's AABB and prints the
## candidates that cover the point, nearest first, with their material albedo - so the piece is found by
## geometry instead of by guessing material names.
func _pick(px:float, py:float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		print("[PICK] no camera"); return
	var cands: Array = []
	for n in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var m := n as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree():
			continue
		var ab: AABB = m.global_transform * m.get_aabb()
		var mn := Vector2(1e9, 1e9)
		var mx := Vector2(-1e9, -1e9)
		var any_front := false
		for i in 8:
			var corner := ab.get_endpoint(i)
			if cam.is_position_behind(corner):
				continue
			any_front = true
			var sp := cam.unproject_position(corner)
			mn = Vector2(minf(mn.x, sp.x), minf(mn.y, sp.y))
			mx = Vector2(maxf(mx.x, sp.x), maxf(mx.y, sp.y))
		if not any_front:
			continue
		if px < mn.x or px > mx.x or py < mn.y or py > mx.y:
			continue
		cands.append([cam.global_position.distance_to(ab.get_center()), m])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	print("[PICK] (%.0f,%.0f) %d candidates" % [px, py, cands.size()])
	for i in min(8, cands.size()):
		var m: MeshInstance3D = cands[i][1]
		var alb := ""
		for si in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(si)
			if mat is StandardMaterial3D:
				alb += " s%d=%s" % [si, (mat as StandardMaterial3D).albedo_color]
			else:
				alb += " s%d=%s" % [si, mat]
		var ov := m.material_override as StandardMaterial3D
		var ova := "" 
		if ov != null:
			ova = " albedo=" + str(ov.albedo_color) + " tex=" + str(ov.albedo_texture.resource_path if ov.albedo_texture != null else "none")
		print("[PICK]   d=%.1f %s path=%s ovr=%s%s%s" % [cands[i][0], m.name, str(m.get_path()), str(m.material_override), ova, alb])
	get_tree().quit()
