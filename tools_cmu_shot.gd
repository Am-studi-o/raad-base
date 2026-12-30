extends SceneTree
## Render the hero with one clip at one instant, from the front, the side and three quarters, so a
## retarget can be judged by eye. Renders through the player scene, so the bind, the ground pin and
## the foot IK are the ones the game runs.
##
##   xvfb-run -a godot --path . --rendering-driver opengl3 --script tools_cmu_shot.gd -- \
##       --clip=walk --t=0.25 --out=/downloads/cmu/walk --cmu=1

const PLAYER_SCENE := preload("res://player/player_charbody3d.tscn")

var _out := "/downloads/cmu/shot"
var _clip := "walk"
var _t := 0.25
var _frames := 0
var _player: Node3D
var _bind: Node
var _cam: Camera3D
## The hero body in this scene faces +X, so the front camera sits on +X.
var _views := [
	["front", Vector3(4.3, 1.0, 0.0)],
	["side", Vector3(0.0, 1.0, 4.3)],
	["34", Vector3(3.1, 1.3, 3.1)],
]
var _vi := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a.begins_with("--clip="):
			_clip = a.substr(7)
		elif a.begins_with("--t="):
			_t = float(a.substr(4))
	get_root().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_root().content_scale_factor = 1.0
	var root := Node3D.new()
	get_root().add_child(root)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.10, 0.12, 0.16)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.68, 0.82)
	e.ambient_light_energy = 1.1
	we.environment = e
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sun.light_energy = 2.2
	root.add_child(sun)
	# floor + a 1 m grid so a floating foot is measurable against something
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(24.0, 24.0)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.30, 0.31, 0.33)
	floor_mi.material_override = fm
	root.add_child(floor_mi)
	for i in range(-6, 7):
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(12.0, 0.004, 0.02)
		b.mesh = bm
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.55, 0.57, 0.60)
		b.material_override = mm
		b.position = Vector3(0.0, 0.002, float(i))
		root.add_child(b)
		var b2 := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(0.02, 0.004, 12.0)
		b2.mesh = bm2
		b2.material_override = mm
		b2.position = Vector3(float(i), 0.002, 0.0)
		root.add_child(b2)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(24.0, 1.0, 24.0)
	cs.shape = bx
	body.add_child(cs)
	body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(body)
	_player = PLAYER_SCENE.instantiate()
	_player.position = Vector3(0.0, 0.05, 0.0)
	root.add_child(_player)
	_cam = Camera3D.new()
	_cam.fov = 30.0
	root.add_child(_cam)
	_cam.make_current()
	# the game's own camera and HUD are not part of this shot
	for n in get_root().find_children("*", "CanvasLayer", true, false):
		n.queue_free()
	for c in root.find_children("*", "Camera3D", true, false):
		if c != _cam:
			(c as Camera3D).current = false
			(c as Camera3D).set_process(false)
	_bind = _player.get_node_or_null("HeroBind")
	if _bind != null:
		_bind.set("_hero_clip", _clip)
		_bind.set("_hero_at", _t)
		print("[SHOT] clip=", _clip, " t=", _t, " out=", _out)

func _process(_d: float) -> bool:
	_frames += 1
	if _frames < 40:
		return false
	# hold the pose, walk the camera around it
	if _bind != null:
		_bind.set("_hero_clip", _clip)
		_bind.set("_hero_at", _t)
	if _vi >= _views.size():
		return true
	var v: Array = _views[_vi]
	var hero3: Node3D = _player.get_node_or_null("knight_manny")
	if hero3 != null:
		var box := AABB()
		var first := true
		for mi in hero3.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m.mesh == null or not m.visible:
				continue
			var b2: AABB = m.global_transform * m.get_aabb()
			box = b2 if first else box.merge(b2)
			first = false
		if box.size.y > 0.1:
			## centre on the body, not on the sword: its tip stretches the box to 3 m wide
			var ctr := Vector3(0.0, box.position.y + box.size.y * 0.5, 0.0)
			var dist := box.size.y / (2.0 * tan(deg_to_rad(_cam.fov * 0.5))) * 1.30
			_cam.position = ctr + (v[1] as Vector3).normalized() * dist
			_cam.look_at(ctr, Vector3.UP)
	if _frames % 8 != 0:
		return false
	var img := get_root().get_texture().get_image()
	var path := "%s_%s.png" % [_out, String(v[0])]
	var err := img.save_png(path)
	print("[SHOT] saved ", path, " err=", err, " ", img.get_width(), "x", img.get_height())
	_vi += 1
	return false
