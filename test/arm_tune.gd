extends Node3D
## Measures where the hands actually sit while the walk plays, so an arm correction is chosen from
## numbers (hand height, hand distance from the body's centre line) instead of by taste.

var player: CharacterBody3D
var ap: AnimationPlayer
var sk: Skeleton3D

const L_ARM := "L_arm_015"
const R_ARM := "R_arm_039"
const L_HAND := "L_wrist_017"
const R_HAND := "R_wrist_041"

func _ready() -> void:
	player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	await get_tree().process_frame
	ap = player.get_node_or_null("knight_manny/AnimationPlayer") as AnimationPlayer
	for n in player.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
		break
	if ap == null or sk == null:
		print("[TUNE] missing nodes"); get_tree().quit(); return
	## Rest pose reference.
	ap.stop()
	sk.reset_bone_poses()
	_dump("rest", {})
	## Baseline: the walk as authored, sampled at four phases.
	for axis in ["x", "z"]:
		for deg in [-30.0, -20.0, -10.0, 10.0, 20.0, 30.0]:
			var off := {}
			var v := Vector3.RIGHT if axis == "x" else Vector3.BACK
			off[L_ARM] = Quaternion(v, deg_to_rad(deg))
			off[R_ARM] = Quaternion(v, deg_to_rad(deg))
			_dump("walk+%s%+d" % [axis, int(deg)], off)
	print("[TUNE] done")
	get_tree().quit()

func _dump(tag: String, offsets: Dictionary) -> void:
	var anim: Animation = ap.get_animation("walk")
	var ys := []
	var xs := []
	for i in 4:
		var t := anim.length * float(i) / 4.0
		ap.play("walk", 0.0)
		ap.speed_scale = 0.0
		ap.seek(t, true)
		for bn in offsets.keys():
			var bi := sk.find_bone(bn)
			var base: Quaternion = sk.get_bone_pose_rotation(bi)
			sk.set_bone_pose_rotation(bi, (offsets[bn] as Quaternion) * base)
		if sk.has_method("force_update_all_bone_transforms"):
			sk.call("force_update_all_bone_transforms")
		var lh: Vector3 = sk.get_bone_global_pose(sk.find_bone(L_HAND)).origin
		var rh: Vector3 = sk.get_bone_global_pose(sk.find_bone(R_HAND)).origin
		ys.append(snappedf((lh.y + rh.y) * 0.5, 0.001))
		xs.append(snappedf((absf(lh.x) + absf(rh.x)) * 0.5, 0.001))
	print("[TUNE] ", tag, " hand_y=", ys, " hand_|x|=", xs)
