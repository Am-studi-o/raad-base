extends Node3D
## One clean frame of the sword in the hero's hand, seen broadside so its real proportions show.

var player: CharacterBody3D

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.14, 0.14, 0.16)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.85, 0.85, 0.9)
	e.ambient_light_energy = 1.2
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.4
	sun.rotation_degrees = Vector3(-40.0, 30.0, 0.0)
	add_child(sun)
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)
	await get_tree().process_frame
	await get_tree().process_frame
	var hb := player.get_node_or_null("HeroBind")
	if hb != null:
		hb.set("_solo_clip", "idle")
		hb.set("_hero_clip", "idle")
	var sword := player.find_child("Sword", true, false)
	var target := Vector3(0.0, 1.0, 0.0)
	if sword != null and sword is Node3D:
		target = (sword as Node3D).global_position
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	## Two views: from the hero's right side (blade broadside) and from the front.
	for i in 2:
		if i == 0:
			cam.global_position = target + Vector3(1.9, 0.55, 0.9)
		else:
			cam.global_position = target + Vector3(0.4, 0.9, 2.1)
		cam.look_at(target, Vector3.UP)
		cam.make_current()
		for k in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "/tmp/sword_%d.png" % i
		img.save_png(path)
		print("[SWORD] ", path, " cam=", cam.global_position)
	print("[SWORD] done")
	get_tree().quit()
