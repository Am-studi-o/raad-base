extends Node3D
## Side-by-side proof for the arm correction: each locomotion clip is shown as authored and then with
## the correction applied, same camera, same ground, labelled.

const AnimArmFix := preload("res://player/anim_arm_fix.gd")

var player: CharacterBody3D
var ap: AnimationPlayer
var label: Label
var layer: CanvasLayer

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.10, 0.10, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.82, 0.82, 0.88)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.5
	sun.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.light_energy = 0.7
	fill.rotation_degrees = Vector3(-25.0, -110.0, 0.0)
	add_child(fill)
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
	fmat.albedo_color = Color(0.26, 0.25, 0.24)
	fm.material_override = fmat
	floor_body.add_child(fm)
	floor_body.position = Vector3(0.0, -0.2, 0.0)
	add_child(floor_body)
	var cam := Camera3D.new()
	cam.fov = 32.0
	add_child(cam)
	cam.global_position = Vector3(2.70, 1.30, 3.20)
	cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)
	player.rotation.y = 0.0
	var hb := player.get_node_or_null("HeroBind")
	if hb != null:
		hb.set("_solo_clip", "")
		hb.set("_hero_clip", "")
	layer = CanvasLayer.new()
	add_child(layer)
	label = Label.new()
	label.position = Vector2(0, 14)
	label.size = Vector2(1280, 90)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 38)
	layer.add_child(label)
	await get_tree().process_frame
	_hide_hud()
	await get_tree().process_frame
	_hide_hud()
	ap = player.get_node_or_null("knight_manny/AnimationPlayer") as AnimationPlayer
	cam.make_current()
	await get_tree().process_frame
	await _run()
	print("[ARMFIXVID] done")
	get_tree().quit()

func _hide_hud() -> void:
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if cl != layer:
			cl.visible = false
	for n in get_tree().root.find_children("*", "Control", true, false):
		var c := n as Control
		if c != label:
			c.visible = false

func _run() -> void:
	for clip in ["walk", "run"]:
		var len_s := ap.get_animation(clip).length
		label.text = "CURRENT %s  (as authored)" % clip.to_upper()
		print("[ARMFIXVID] current ", clip)
		ap.play(clip, 0.0)
		ap.speed_scale = 1.0
		await get_tree().create_timer(len_s * 2.0).timeout
		var n: int = AnimArmFix.apply(ap, [clip])
		label.text = "FIXED %s  (arm swing damped, arms down)" % clip.to_upper()
		print("[ARMFIXVID] fixed ", clip, " bones=", n)
		ap.play(clip, 0.0)
		ap.speed_scale = 1.0
		await get_tree().create_timer(len_s * 2.0).timeout
