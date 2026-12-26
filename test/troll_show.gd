extends Node3D
## Visual proof for round-4 item 4: the troll's own eight clips, one after another, on a lit stage.
## The clip name is printed as it starts so the video and the log line up.

var troll : Node3D = null
var ap : AnimationPlayer = null

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.10, 0.10, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.75, 0.8)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.6
	sun.rotation_degrees = Vector3(-45.0, 30.0, 0.0)
	add_child(sun)
	var floor_body := StaticBody3D.new()
	var fc := CollisionShape3D.new()
	var fs := BoxShape3D.new()
	fs.size = Vector3(40.0, 0.4, 40.0)
	fc.shape = fs
	floor_body.add_child(fc)
	var fm := MeshInstance3D.new()
	var fmesh := BoxMesh.new()
	fmesh.size = fs.size
	fm.mesh = fmesh
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.24, 0.23, 0.22)
	fm.material_override = fmat
	floor_body.add_child(fm)
	floor_body.position = Vector3(0.0, -0.2, 0.0)
	add_child(floor_body)
	troll = (load("res://enemy/troll_enemy.tscn") as PackedScene).instantiate()
	add_child(troll)
	troll.global_position = Vector3(0.0, 0.1, 0.0)
	var cam := Camera3D.new()
	cam.fov = 42.0
	add_child(cam)
	## The troll's own bounding box decides where the camera goes: this model is authored in units far
	## larger than metres, and a fixed camera distance ends up inside its chest.
	var box := AABB()
	var first := true
	for mi in troll.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var b: AABB = m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	print("[SHOW] troll box=", box, " size=", box.size)
	var h := maxf(box.size.y, 1.0)
	var centre := box.position + box.size * 0.5
	cam.global_position = centre + Vector3(h * 0.9, h * 0.25, h * 1.6)
	cam.look_at(centre, Vector3.UP)
	cam.make_current()
	## The touch HUD is an autoload and has no place on a capture stage.
	for n in get_tree().root.get_children():
		if n is CanvasLayer:
			(n as CanvasLayer).visible = false
	await get_tree().process_frame
	ap = troll.get("_ap")
	_run()

func _run() -> void:
	var order := ["idle", "walk", "run", "attack1", "attack2", "take_damage", "idle_break", "death"]
	await get_tree().create_timer(0.5).timeout
	for clip in order:
		print("[SHOW] clip=", clip)
		ap.play(clip, 0.15)
		await get_tree().create_timer(1.2).timeout
	print("[SHOW] done")
	get_tree().quit()
