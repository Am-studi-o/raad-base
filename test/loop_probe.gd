extends Node3D
## Is the walk clip continuous at its loop point, and does any bone jump between frames?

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
	for clip in ["walk", "run"]:
		_probe(clip)
	print("[LOOP] done")
	get_tree().quit()

func _pose_at(t: float) -> Dictionary:
	ap.seek(t, true)
	if sk.has_method("force_update_all_bone_transforms"):
		sk.call("force_update_all_bone_transforms")
	var out := {}
	for i in sk.get_bone_count():
		out[sk.get_bone_name(i)] = sk.get_bone_pose_rotation(i)
	return out

func _probe(clip: String) -> void:
	var anim := ap.get_animation(clip)
	var L := anim.length
	ap.play(clip, 0.0)
	ap.speed_scale = 0.0
	## Loop seam: first frame vs last frame.
	var a := _pose_at(0.0)
	var b := _pose_at(L - 0.0001)
	var worst := ""
	var worst_deg := 0.0
	for k in a.keys():
		var d: float = rad_to_deg((a[k] as Quaternion).angle_to(b[k] as Quaternion))
		if d > worst_deg:
			worst_deg = d
			worst = k
	print("[LOOP] ", clip, " len=", snappedf(L, 0.01), " seam worst=", worst, " ", snappedf(worst_deg, 1.0), " deg")
	## Per-frame velocity: the largest single-step change against the median, at 60 fps.
	var fps := 60.0
	var steps := int(L * fps)
	var prev := _pose_at(0.0)
	var spikes := {}
	for i in range(1, steps + 1):
		var cur := _pose_at(L * float(i) / float(steps))
		for k in cur.keys():
			var d: float = rad_to_deg((prev[k] as Quaternion).angle_to(cur[k] as Quaternion))
			if not spikes.has(k):
				spikes[k] = []
			(spikes[k] as Array).append(d)
		prev = cur
	var top := []
	for k in spikes.keys():
		var arr: Array = spikes[k]
		arr.sort()
		var med: float = float(arr[arr.size() / 2])
		var mx: float = float(arr[arr.size() - 1])
		top.append([mx / maxf(med, 0.0001), k, mx, med])
	top.sort_custom(func(x, y): return float(x[0]) > float(y[0]))
	for i in mini(4, top.size()):
		print("[LOOP] ", clip, " spike ", top[i][1], " max=", snappedf(float(top[i][2]), 2.0),
			" deg/frame median=", snappedf(float(top[i][3]), 2.0), " ratio=", snappedf(float(top[i][0]), 1.0))
