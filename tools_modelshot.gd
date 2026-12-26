extends SceneTree
## Render one asset on its own, lit like the night level, so a model can be judged before it
## goes anywhere near the game.  godot --path . -s tools_modelshot.gd -- <gltf> <out.png>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var src := args[0] if args.size() > 0 else "res://assets/enemies/cave_troll/scene.gltf"
	var out := args[1] if args.size() > 1 else "/downloads/mx/model_shot.png"
	var root := Node3D.new()
	get_root().add_child(root)

	var ps := load(src)
	if ps == null:
		print("[SHOT] cannot load ", src)
		quit(1)
		return
	var m := (ps as PackedScene).instantiate()
	root.add_child(m)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.04, 0.05, 0.08)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.22, 0.26, 0.34)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)

	var key := DirectionalLight3D.new()
	key.light_color = Color(0.72, 0.80, 1.0)
	key.light_energy = 1.35
	key.rotation_degrees = Vector3(-38, 34, 0)
	root.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.55, 0.62, 0.85)
	rim.light_energy = 0.7
	rim.rotation_degrees = Vector3(-18, -150, 0)
	root.add_child(rim)

	## Frame the model from its own bounds: three-quarter front, slightly below eye level, which is
	## how the troll reads at its worst (looking down at Raad).
	var aabb := AABB()
	var first := true
	for n in m.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		aabb = b if first else aabb.merge(b)
		first = false
	print("[SHOT] aabb=", aabb)
	var centre := aabb.get_center()
	var size: float = maxf(aabb.size.y, maxf(aabb.size.x, aabb.size.z))
	var cam := Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	cam.global_position = centre + Vector3(size * 0.95, size * 0.12, size * 1.35)
	cam.look_at(centre + Vector3(0, size * 0.02, 0), Vector3.UP)
	cam.current = true

	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size * 8.0, size * 8.0)
	floor_mesh.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.20, 0.20, 0.22)
	fm.roughness = 1.0
	floor_mesh.material_override = fm
	root.add_child(floor_mesh)
	floor_mesh.global_position = Vector3(centre.x, aabb.position.y, centre.z)

	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	img.save_png(out)
	print("[SHOT] wrote ", out, " ", img.get_width(), "x", img.get_height())
	quit(0)
