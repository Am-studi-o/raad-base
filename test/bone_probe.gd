extends Node3D
## Diagnostic: how far does each arm-chain bone actually swing in a clip, and does the clip key scale?

const CLIPS := ["walk", "run", "attack_combo", "idle"]
const ARM_HINT := ["arm", "shoulder", "clavicle", "hand", "forearm", "elbow", "wrist"]

func _ready() -> void:
	var player = (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(player)
	await get_tree().process_frame
	var ap: AnimationPlayer = player.get_node_or_null("knight_manny/AnimationPlayer")
	if ap == null:
		print("[PROBE] no AnimationPlayer"); get_tree().quit(); return
	var sk: Skeleton3D = null
	for n in player.find_children("*", "Skeleton3D", true, false):
		sk = n as Skeleton3D
		break
	if sk == null:
		print("[PROBE] no Skeleton3D"); get_tree().quit(); return
	print("[PROBE] skeleton=", sk.name, " bones=", sk.get_bone_count())
	var arm_bones: Array = []
	for i in sk.get_bone_count():
		var bn := sk.get_bone_name(i)
		var low := bn.to_lower()
		var hit := false
		for h in ARM_HINT:
			if low.find(h) >= 0:
				hit = true
		if hit:
			arm_bones.append(bn)
	print("[PROBE] arm bones (", arm_bones.size(), "): ", ", ".join(arm_bones))
	for clip in CLIPS:
		if not ap.has_animation(clip):
			print("[PROBE] ", clip, " MISSING")
			continue
		var anim: Animation = ap.get_animation(clip)
		var scale_tracks := 0
		var pos_tracks := 0
		var rot_tracks := 0
		for t in anim.get_track_count():
			match anim.track_get_type(t):
				Animation.TYPE_SCALE_3D: scale_tracks += 1
				Animation.TYPE_POSITION_3D: pos_tracks += 1
				Animation.TYPE_ROTATION_3D: rot_tracks += 1
		print("[PROBE] clip=", clip, " len=", snappedf(anim.length, 0.01), " tracks=", anim.get_track_count(),
			" rot=", rot_tracks, " pos=", pos_tracks, " scale=", scale_tracks)
		ap.play(clip, 0.0)
		ap.speed_scale = 0.0
		ap.seek(0.0, true)
		var base := {}
		for bn in arm_bones:
			base[bn] = sk.get_bone_pose_rotation(sk.find_bone(bn))
		var mx := {}
		for bn in arm_bones:
			mx[bn] = 0.0
		var steps := 60
		for i in range(1, steps + 1):
			ap.seek(anim.length * float(i) / float(steps), true)
			for bn in arm_bones:
				var q: Quaternion = sk.get_bone_pose_rotation(sk.find_bone(bn))
				var d: float = rad_to_deg((base[bn] as Quaternion).angle_to(q))
				if d > float(mx[bn]):
					mx[bn] = d
		var parts: Array = []
		for bn in arm_bones:
			parts.append("%s=%.1f" % [bn, mx[bn]])
		print("[PROBE] ", clip, " max swing deg: ", ", ".join(parts))
	print("[PROBE] done")
	get_tree().quit()
