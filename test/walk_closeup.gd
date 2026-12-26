extends Node3D
## Close-up stills of the hero's upper body while a clip plays, so arm swing and skin deformation can
## be judged from the pixels instead of from numbers.

var player: CharacterBody3D
var ap: AnimationPlayer
var cam: Camera3D

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.13, 0.13, 0.15)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.85, 0.9)
	e.ambient_light_energy = 1.1
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.6
	sun.rotation_degrees = Vector3(-40.0, 40.0, 0.0)
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.6
	fill.rotation_degrees = Vector3(-20.0, -120.0, 0.0)
	add_child(fill)
	var floor_body := StaticBody3D.new()
	var fc := CollisionShape3D.new()
	var fs := BoxShape3D.new()
	fs.size = Vector3(20.0, 0.4, 20.0)
	fc.shape = fs
	floor_body.add_child(fc)
	floor_body.position = Vector3(0.0, -0.2, 0.0)
	add_child(floor_body)
	cam = Camera3D.new()
	cam.fov = 30.0
	add_child(cam)
	cam.make_current()
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)
	player.rotation.y = 0.0
	var hb := player.get_node_or_null("HeroBind")
	if hb != null:
		hb.set("_solo_clip", "")
		hb.set("_hero_clip", "")
	await get_tree().process_frame
	_hide_hud()
	await get_tree().process_frame
	ap = player.get_node_or_null("knight_manny/AnimationPlayer") as AnimationPlayer
	await _shoot("walk")
	await _shoot("run")
	await _shoot("attack_combo")
	print("[CLOSEUP] done")
	get_tree().quit()

func _hide_hud() -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		(n as CanvasLayer).visible = false
	for n in get_tree().root.find_children("*", "Control", true, false):
		(n as Control).visible = false

func _shoot(clip: String) -> void:
	if ap == null or not ap.has_animation(clip):
		print("[CLOSEUP] missing ", clip)
		return
	var len_s := ap.get_animation(clip).length
	for view in ["front", "side"]:
		if view == "front":
			cam.global_position = Vector3(0.35, 1.50, 1.90)
		else:
			cam.global_position = Vector3(1.90, 1.50, 0.35)
		cam.look_at(Vector3(0.0, 1.50, 0.0), Vector3.UP)
		for i in 6:
			var t := len_s * float(i) / 6.0
			ap.play(clip, 0.0)
			ap.speed_scale = 0.0
			ap.seek(t, true)
			await get_tree().process_frame
			## The player scene ships its own camera and it becomes current on ready; this stage's
			## close-up camera has to claim the viewport again for every shot.
			cam.make_current()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var path := "/tmp/close_%s_%s_%d.png" % [clip, view, i]
			img.save_png(path)
			print("[CLOSEUP] ", path, " t=", snappedf(t, 0.01))
