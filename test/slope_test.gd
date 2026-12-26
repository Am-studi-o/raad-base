extends Node3D
## A minimal stage for the ground-contact test: a flat floor, one inclined slab, the hero, and a camera
## of its own. No village geometry, so nothing can get between the camera and the feet.
## The input is the game's own action, pressed for real; only the starting state is set up.

const PLAYER_SCENE := preload("res://player/player_charbody3d.tscn")

var player : CharacterBody3D = null
var cam : Camera3D = null
var cap := ""
var shot := 0

func _arg(flag: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == flag:
			return "1"
		if a.begins_with(flag + "="):
			return a.substr(flag.length() + 1)
	return ""

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.09, 0.10, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.7, 0.75)
	e.ambient_light_energy = 0.8
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.4
	sun.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	add_child(sun)

	var floor_body := StaticBody3D.new()
	var fc := CollisionShape3D.new()
	var fs := BoxShape3D.new()
	fs.size = Vector3(60.0, 0.4, 60.0)
	fc.shape = fs
	floor_body.add_child(fc)
	var fm := MeshInstance3D.new()
	var fmesh := BoxMesh.new()
	fmesh.size = fs.size
	fm.mesh = fmesh
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.22, 0.22, 0.24)
	fm.material_override = fmat
	floor_body.add_child(fm)
	floor_body.position = Vector3(0.0, -0.2, 0.0)
	add_child(floor_body)

	var deg := float(_arg("--deg")) if _arg("--deg") != "" else 12.0
	var ramp := StaticBody3D.new()
	ramp.name = "Ramp"
	var rc := CollisionShape3D.new()
	var rs := BoxShape3D.new()
	rs.size = Vector3(4.0, 0.4, 14.0)
	rc.shape = rs
	ramp.add_child(rc)
	var rm := MeshInstance3D.new()
	var rmesh := BoxMesh.new()
	rmesh.size = rs.size
	rm.mesh = rmesh
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.45, 0.42, 0.38)
	rm.material_override = rmat
	ramp.add_child(rm)
	ramp.rotation_degrees = Vector3(deg, 0.0, 0.0)
	ramp.position = Vector3(0.0, 0.0, -12.0)
	add_child(ramp)

	## The camera exists first: the player reads get_viewport().get_camera_3d() in _ready and uses it
	## for camera-relative movement, so a camera added afterwards leaves him standing still.
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.position = Vector3(8.0, 1.8, 2.0)
	add_child(cam)
	cam.make_current()

	player = PLAYER_SCENE.instantiate()
	add_child(player)
	player.global_position = Vector3(0.0, 1.0, 5.0)
	player.rotation.y = 0.0
	## hero_bind defaults to a solo clip (attack_combo) when it is not told otherwise, which freezes the
	## body in that pose. This stage is about locomotion, so the solo clip is cleared.
	var hb := player.get_node_or_null("HeroBind")
	if hb != null:
		hb.set("_solo_clip", "")
		hb.set("_hero_clip", "")
		print("[SLOPE] cleared solo clip on HeroBind")

	cap = _arg("--autocap")
	if cap != "":
		DirAccess.make_dir_recursive_absolute(cap)
	_run(deg)

func _run(deg: float) -> void:
	await get_tree().create_timer(1.0).timeout
	var up_secs := float(_arg("--up")) if _arg("--up") != "" else 6.0
	var down_secs := float(_arg("--down")) if _arg("--down") != "" else 6.0
	var t := 0.0
	var phase := 0
	Input.action_press("move_up", 1.0)
	print("[SLOPE] up for ", up_secs, " s at deg=", deg)
	while t < up_secs + down_secs:
		await get_tree().process_frame
		t += get_process_delta_time()
		if phase == 0 and t >= up_secs:
			phase = 1
			Input.action_release("move_up")
			Input.action_press("move_down", 1.0)
			print("[SLOPE] reverse to move_down at ", "%.2f" % t)
		if int(t * 2.0) != int((t - get_process_delta_time()) * 2.0):
			print("[SLOPE] t=%.1f input=%s vel=%s state=%s pos=%s" % [t, str(Input.get_vector("move_left","move_right","move_up","move_down")), str(player.velocity.snapped(Vector3.ONE*0.01)), str(player.get("current_state")), str(player.global_position.snapped(Vector3.ONE*0.01))])
		## Side camera, always outside the ramp: 8 m to the side, 2.6 m up, looking at the hero's hips.
		cam.global_position = player.global_position + Vector3(7.5, 1.9, 0.0)
		cam.look_at(player.global_position + Vector3(0.0, 1.05, 0.0), Vector3.UP)
		if cap != "":
			get_viewport().get_texture().get_image().save_png("%s/f_%04d.png" % [cap, shot])
			shot += 1
	Input.action_release("move_down")
	print("[SLOPE] frames=", shot, " final player=", player.global_position)
	get_tree().quit()
