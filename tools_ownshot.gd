extends SceneTree
## Render hero_strong with a clip that ships inside its own GLB, played by its own AnimationPlayer.

var _f := 0
var _clip := "attack_combo"
var _t := 0.5
var _out := "/downloads/mx/own.png"
var _ap: AnimationPlayer
var _body: Node3D


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--clip="):
			_clip = a.substr(7)
		elif a.begins_with("--t="):
			_t = float(a.substr(4))
		elif a.begins_with("--out="):
			_out = a.substr(6)
	var root := Node3D.new()
	get_root().add_child(root)
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.09, 0.11, 0.16)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.62, 0.80)
	e.ambient_light_energy = 0.9
	we.environment = e
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38.0, 40.0, 0.0)
	sun.light_energy = 2.0
	root.add_child(sun)
	_body = load("res://assets/catalog/strong/hero_strong.glb").instantiate()
	root.add_child(_body)
	var aabb := AABB()
	var first := true
	for mi in _body.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).get_aabb()
		aabb = b if first else aabb.merge(b)
		first = false
	print("[O] aabb=%s size=%s" % [str(aabb), str(aabb.size)])
	var c := aabb.get_center()
	var d := maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)) * 1.7
	var cam := Camera3D.new()
	cam.position = c + Vector3(0.0, 0.1 * d, d)
	cam.look_at(c, Vector3.UP)
	cam.fov = 40.0
	root.add_child(cam)
	cam.make_current()
	_ap = _body.find_children("*", "AnimationPlayer", true, false)[0]
	print("[O] clips=%s" % str(_ap.get_animation_list()))
	_ap.play(_clip)
	_ap.seek(_t, true)


func _process(_d: float) -> bool:
	_f += 1
	if _f >= 2 and _f <= 11:
		_ap.play(_clip)
		_ap.seek(_t, true)
	if _f == 12:
		var img := get_root().get_texture().get_image()
		var err := img.save_png(_out)
		print("[O] saved %s err=%d clip=%s t=%.2f" % [_out, err, _clip, _t])
		return true
	return false
