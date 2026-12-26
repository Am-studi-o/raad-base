extends Node3D
## Hero comparison rig: one camera, one light, one exposure for every candidate model.

func _arg(flag: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == flag:
			return "1"
		if a.begins_with(flag + "="):
			return a.substr(flag.length() + 1)
	return ""

func _ready() -> void:
	var path := _arg("--model")
	if path == "":
		get_tree().quit(); return
	if not ResourceLoader.exists(path):
		print("[HERO] MISSING ", path); get_tree().quit(); return
	var ps: PackedScene = load(path)
	if ps == null:
		print("[HERO] LOAD FAIL ", path); get_tree().quit(); return
	var m: Node3D = ps.instantiate()
	add_child(m)
	await get_tree().process_frame
	var box := _aabb(m)
	print("[HERO] ", path, " aabb=", box.position, " size=", box.size)
	if box.size.y > 0.01:
		m.position -= Vector3(box.position.x + box.size.x * 0.5, box.position.y, box.position.z + box.size.z * 0.5)
	var h := box.size.y
	if h < 0.01:
		h = 1.8
		print("[HERO] empty aabb, using default height")
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.025, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.31, 0.48)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.80
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.35
	env.adjustment_saturation = 0.72
	env.glow_enabled = true
	env.glow_intensity = 0.30
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.90
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.60, 0.68, 0.92)
	moon.light_energy = 1.25
	moon.rotation = Vector3(deg_to_rad(-12.0), deg_to_rad(-40.0), 0.0)
	moon.shadow_enabled = true
	add_child(moon)
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.55, 0.22)
	fill.light_energy = 3.6
	fill.omni_range = 9.0
	fill.position = Vector3(1.6, 1.1, -1.4)
	add_child(fill)
	for cl in get_tree().root.get_children():
		if cl is CanvasLayer:
			(cl as CanvasLayer).visible = false
		if cl is CanvasItem:
			(cl as CanvasItem).visible = false
	var anim := _arg("--anim")
	if anim != "":
		var ap: AnimationPlayer = null
		for n in m.find_children("*", "AnimationPlayer", true, false):
			ap = n as AnimationPlayer
			break
		if ap != null:
			var names: PackedStringArray = ap.get_animation_list()
			print("[HERO] clips=", names)
			if ap.has_animation(anim):
				ap.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
				ap.play(anim)
				print("[HERO] playing ", anim, " len=", ap.get_animation(anim).length)
			else:
				print("[HERO] no clip ", anim)
	var cam := Camera3D.new()
	cam.fov = 38.0
	add_child(cam)
	cam.position = Vector3(-h * 0.75, h * 0.60, h * 1.45)
	cam.look_at(Vector3(0, h * 0.52, 0), Vector3.UP)
	cam.current = true
	if anim != "":
		await get_tree().create_timer(float(_arg("--secs")) if _arg("--secs") != "" else 5.5).timeout
		print("[HERO] done anim")
		get_tree().quit()
		return
	for i in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var out := _arg("--out")
	if out == "":
		out = "/tmp/hero.png"
	img.save_png(out)
	print("[HERO] saved ", out, " size=", img.get_size())
	get_tree().quit()

func _aabb(n: Node) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [n]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for c in cur.get_children():
			stack.append(c)
		var mi := cur as MeshInstance3D
		if mi != null and mi.mesh != null:
			var b: AABB = mi.global_transform * mi.get_aabb()
			if first:
				out = b
				first = false
			else:
				out = out.merge(b)
	return out
