extends Node3D
## What material is on the blade once the sword is in the hero's hand, and what colour does it render?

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
	var sword := player.find_child("Sword", true, false)
	if sword != null:
		for n in (sword as Node).find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			for s in mi.mesh.get_surface_count():
				var ov: Material = mi.get_surface_override_material(s)
				var act: Material = mi.get_active_material(s)
				var line := "[BLADE] %s surf=%d override=%s active=%s" % [mi.name, s, ov.get_class() if ov != null else "none", act.get_class() if act != null else "none"]
				if act is StandardMaterial3D:
					var sm := act as StandardMaterial3D
					line += " albedo=%s metallic=%.2f rough=%.2f emission=%s" % [str(sm.albedo_color), sm.metallic, sm.roughness, str(sm.emission_enabled)]
				print(line)
	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	var target := Vector3(0.0, 1.0, 0.0)
	if sword != null and sword is Node3D:
		target = (sword as Node3D).global_position
	cam.global_position = target + Vector3(1.7, 0.5, 1.2)
	cam.look_at(target, Vector3.UP)
	cam.make_current()
	for k in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("/tmp/blade_before.png")
	print("[BLADE] saved /tmp/blade_before.png")
	get_tree().quit()
