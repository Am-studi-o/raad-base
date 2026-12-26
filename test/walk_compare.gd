extends Node3D
## Numbered walk comparison: the same hero, the same stage, the same camera, the same playback rate for
## every candidate, so the only difference on screen is the walk itself.

var player : CharacterBody3D = null
var ap : AnimationPlayer = null
var label : Label = null

## Every forward locomotion clip that exists in the hero's library, numbered by state. There are three
## walks and four runs; five of each would mean retargeting new clips from the Mixamo mirror.
const CANDIDATES := [
	["W1", "walk"],
	["W2", "MeleeLib/HeavyWalking"],
	["W3", "MeleeLib/LightWalking"],
	["R1", "run"],
	["R2", "MeleeLib/HeavyRunning"],
	["R3", "MeleeLib/LightRunning"],
	["R4", "sprint"],
]

## A capture stage shows the character, never the game's own overlay: every CanvasLayer and every
## Control that is not part of this stage's own label gets switched off.
func _hide_hud() -> void:
	var mine := label
	for n in get_tree().root.find_children("*", "CanvasLayer", true, false):
		var cl := n as CanvasLayer
		if mine == null or not cl.is_ancestor_of(mine):
			cl.visible = false
	for n in get_tree().root.find_children("*", "Control", true, false):
		var c := n as Control
		if mine == null or (c != mine and not c.is_ancestor_of(mine)):
			c.visible = false

func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.10, 0.10, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.8, 0.8, 0.85)
	e.ambient_light_energy = 1.0
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.5
	sun.rotation_degrees = Vector3(-45.0, 35.0, 0.0)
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
	fmat.albedo_color = Color(0.26, 0.25, 0.24)
	fm.material_override = fmat
	floor_body.add_child(fm)
	floor_body.position = Vector3(0.0, -0.2, 0.0)
	add_child(floor_body)

	var cam := Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	cam.make_current()
	cam.global_position = Vector3(3.15, 1.05, 0.0)
	cam.look_at(Vector3(0.0, 0.95, 0.0), Vector3.UP)

	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	player.global_position = Vector3(0.0, 0.2, 0.0)
	player.rotation.y = 0.0
	var hb := player.get_node_or_null("HeroBind")
	if hb != null:
		hb.set("_solo_clip", "")
		hb.set("_hero_clip", "")

	## The HUD is not a CanvasLayer: it is a plain Control under the player, so sweep Controls too.
	_hide_hud()
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := ColorRect.new()
	panel.color = Color(0, 0, 0, 0.55)
	panel.position = Vector2(0, 0)
	panel.size = Vector2(1280, 120)
	layer.add_child(panel)
	label = Label.new()
	label.add_theme_font_size_override("font_size", 64)
	label.add_theme_color_override("font_color", Color(1, 1, 1))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(0, 14)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 34)
	label.size = Vector2(1280, 100)
	layer.add_child(label)

	await get_tree().process_frame
	## The HUD is built by the player's own _ready, which runs after this node, so the sweep has to
	## happen again once that has happened.
	_hide_hud()
	await get_tree().process_frame
	ap = player.get_node_or_null("knight_manny/AnimationPlayer") as AnimationPlayer
	_run()

func _run() -> void:
	label.text = "3 walks / 4 runs - all at 1x, same camera, same ground"
	await get_tree().create_timer(1.4).timeout
	for c in CANDIDATES:
		var num := String(c[0])
		var clip := String(c[1])
		var clen := snappedf(ap.get_animation(clip).length, 0.01)
		label.text = "%s   (%s)   1x   %.2f s" % [num, "walk" if num.begins_with("W") else "run", clen]
		print("[WALK] ", num, " clip=", clip, " len=", snappedf(ap.get_animation(clip).length, 0.01))
		ap.play(clip, 0.0)
		ap.speed_scale = 1.0
		await get_tree().create_timer(2.2).timeout
	print("[WALK] done")
	get_tree().quit()
