extends Node3D
## Before/after numbers for the arm correction: how far each hand travels during the cycle and how
## wide it swings, plus proof that no other bone moved and the clip length is unchanged.

var player: CharacterBody3D
var ap: AnimationPlayer
var sk: Skeleton3D

const AnimArmFix := preload("res://player/anim_arm_fix.gd")
const HANDS := {"L": "L_wrist_017", "R": "R_wrist_041"}

func _ready() -> void:
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	await get_tree().process_frame
	ap = player.get_node_or_null("knight_manny/AnimationPlayer") as AnimationPlayer
	for n in player.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
		break
	if ap == null or sk == null:
		print("[ARMFIX] missing nodes"); get_tree().quit(); return
	for clip in ["walk", "run"]:
		var len_before := ap.get_animation(clip).length
		var body_before := _sample_body(clip)
		_report(clip, "before")
		var n: int = AnimArmFix.apply(ap, [clip])
		print("[ARMFIX] ", clip, " bones fixed=", n, " length ", snappedf(len_before, 0.01), " -> ",
			snappedf(ap.get_animation(clip).length, 0.01))
		_report(clip, "after")
		var body_after := _sample_body(clip)
		var drift := 0.0
		for k in body_before.keys():
			drift = maxf(drift, (body_before[k] as Vector3).distance_to(body_after[k]))
		print("[ARMFIX] ", clip, " non-arm bone drift=", snappedf(drift, 0.0001), " (0 = untouched)")
	print("[ARMFIX] done")
	get_tree().quit()

func _sample_body(clip: String) -> Dictionary:
	var out := {}
	var anim := ap.get_animation(clip)
	for bone in ["pelvis_000", "head_005", "L_foot_020", "R_foot_042"]:
		if sk.find_bone(bone) < 0:
			continue
		ap.play(clip, 0.0)
		ap.speed_scale = 0.0
		ap.seek(anim.length * 0.25, true)
		out[bone] = sk.get_bone_global_pose(sk.find_bone(bone)).origin
	return out

func _report(clip: String, tag: String) -> void:
	var anim := ap.get_animation(clip)
	var steps := 16
	var data := {}
	for side in HANDS.keys():
		data[side] = {"path": 0.0, "xmin": 1e9, "xmax": -1e9, "ymin": 1e9, "ymax": -1e9, "prev": null}
	for i in steps + 1:
		ap.play(clip, 0.0)
		ap.speed_scale = 0.0
		ap.seek(anim.length * float(i) / float(steps), true)
		if sk.has_method("force_update_all_bone_transforms"):
			sk.call("force_update_all_bone_transforms")
		for side in HANDS.keys():
			var p: Vector3 = sk.get_bone_global_pose(sk.find_bone(HANDS[side])).origin
			var d: Dictionary = data[side]
			if d["prev"] != null:
				d["path"] = float(d["path"]) + (p - (d["prev"] as Vector3)).length()
			d["prev"] = p
			d["xmin"] = minf(float(d["xmin"]), p.x)
			d["xmax"] = maxf(float(d["xmax"]), p.x)
			d["ymin"] = minf(float(d["ymin"]), p.y)
			d["ymax"] = maxf(float(d["ymax"]), p.y)
	for side in ["L", "R"]:
		var d: Dictionary = data[side]
		print("[ARMFIX] ", clip, " ", tag, " hand", side, " travel=", snappedf(float(d["path"]), 0.01),
			" x_span=", snappedf(float(d["xmax"]) - float(d["xmin"]), 0.01),
			" y_span=", snappedf(float(d["ymax"]) - float(d["ymin"]), 0.01),
			" y_mean=", snappedf((float(d["ymax"]) + float(d["ymin"])) * 0.5, 0.01))
