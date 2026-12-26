extends Node3D
## How far does the foot travel under the body per cycle? That number is the speed the clip was
## authored for, and the honest speed for the character to move at while it plays.

var player: CharacterBody3D
var ap: AnimationPlayer
var sk: Skeleton3D

func _ready() -> void:
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	await get_tree().process_frame
	ap = player.get_node_or_null("knight_manny/AnimationPlayer") as AnimationPlayer
	for n in player.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
		break
	for clip in ["walk", "run", "sprint"]:
		_stride(clip)
	print("[STRIDE] done")
	get_tree().quit()

func _stride(clip: String) -> void:
	if not ap.has_animation(clip):
		print("[STRIDE] ", clip, " missing")
		return
	var anim := ap.get_animation(clip)
	var L := anim.length
	ap.play(clip, 0.0)
	ap.speed_scale = 0.0
	var steps := 120
	var lo := {"L": 1e9, "R": 1e9}
	var hi := {"L": -1e9, "R": -1e9}
	var ymin := {"L": 1e9, "R": 1e9}
	var bones := {"L": "L_anke_04", "R": "R_anke_09"}
	for s in ["L", "R"]:
		if sk.find_bone(bones[s]) < 0:
			var names := []
			for i in sk.get_bone_count():
				names.append(sk.get_bone_name(i))
			print("[STRIDE] bones: ", ", ".join(names))
			return
	for i in steps + 1:
		ap.seek(L * float(i) / float(steps), true)
		if sk.has_method("force_update_all_bone_transforms"):
			sk.call("force_update_all_bone_transforms")
		for s in ["L", "R"]:
			var p: Vector3 = sk.get_bone_global_pose(sk.find_bone(bones[s])).origin
			lo[s] = minf(float(lo[s]), p.z)
			hi[s] = maxf(float(hi[s]), p.z)
			ymin[s] = minf(float(ymin[s]), p.y)
	var scale_m := 0.01
	for s in ["L", "R"]:
		var span: float = (float(hi[s]) - float(lo[s])) * scale_m
		print("[STRIDE] ", clip, " foot", s, " fore-aft span=", snappedf(span, 0.001),
			" m  lowest_y=", snappedf(float(ymin[s]) * scale_m, 0.001),
			"  -> implied speed if span = one step: ", snappedf(span * 2.0 / L, 0.01), " m/s")
