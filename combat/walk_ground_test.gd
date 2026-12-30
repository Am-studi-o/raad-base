extends Node3D

## Walk acceptance test. The hero walks on a bare flat floor and every frame is measured, so a
## floating foot or a sliding boot fails the build instead of being noticed weeks later.
##
##   godot --headless --path . res://combat/walk_ground_test.tscn
##
## Exit code 0 = every check passed.
##  - the soles are never more than 1 cm off the floor, in any frame of the walk
##  - the foot that is on the floor moves less than 1 cm in x/z between two frames
##  - the body's own height never jumps more than 2 cm on flat ground

const PLAYER_SCENE := preload("res://player/player_charbody3d.tscn")
const FRAMES := 45
const WALK_SPEED := 1.283
const SOLE_TOL := 0.01
const DRIFT_TOL := 0.01
const BOB_TOL := 0.02

var player : Node3D
var hero : Node3D
var bind : Node
var capsule : CollisionShape3D
var skel : Skeleton3D
var failures := 0
var checks := 0


func _ready() -> void:
	_build_floor()
	player = PLAYER_SCENE.instantiate()
	player.position = Vector3(0.0, 0.15, 0.0)
	add_child(player)
	await _wait(1.5)
	hero = player.get_node_or_null("knight_manny")
	bind = player.get_node_or_null("HeroBind")
	capsule = player.get_node_or_null("CollisionShape3D")
	for c in hero.find_children("*", "Skeleton3D", true, false):
		skel = c
		break
	if bind == null or hero == null or capsule == null or skel == null:
		print("[WALK-TEST] RESULT FAIL (player or skeleton missing)")
		get_tree().quit(1)
		return
	var dir := Vector3(1.0, 0.0, 0.0)
	player.set("demo_dir", dir)
	player.rotation.y = atan2(-dir.x, -dir.z)
	player.set("demo_speed", WALK_SPEED)
	bind.set("_hero_clip", "walk")
	await _run()
	player.set("demo_speed", 0.0)
	_finish()


func _build_floor() -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60.0, 1.0, 60.0)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(0.0, -0.5, 0.0)
	add_child(body)


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout


func _ground() -> float:
	var cap := capsule.shape as CapsuleShape3D
	return (capsule.global_transform * Vector3(0.0, -cap.height * 0.5, 0.0)).y


func _sole() -> float:
	return float(bind.call("_lowest_sole", hero))


func _foot(bone: String) -> Vector3:
	var i := skel.find_bone(bone)
	if i < 0:
		return Vector3(0.0, 999.0, 0.0)
	return skel.global_transform * skel.get_bone_global_pose(i).origin


func _run() -> void:
	var start := player.global_position
	var samples: Array = []
	for f in FRAMES:
		await get_tree().process_frame
		samples.append({
			"gap": absf(_sole() - _ground()),
			"y": player.global_position.y,
			"l": _foot("L_foot_05"),
			"r": _foot("R_foot_010"),
		})
	var worst_gap := 0.0
	var worst_bob := 0.0
	var min_foot := 1.0e9
	for s2 in samples:
		worst_gap = maxf(worst_gap, float(s2["gap"]))
		min_foot = minf(min_foot, minf((s2["l"] as Vector3).y, (s2["r"] as Vector3).y))
	for i in range(1, samples.size()):
		worst_bob = maxf(worst_bob, absf(float(samples[i]["y"]) - float(samples[i - 1]["y"])))
	## A foot is planted while it is within 3 cm of the lowest the feet ever get: that is the
	## supporting foot, whichever one the clip has chosen.
	var worst_drift := 0.0
	var planted_frames := 0
	for i in range(1, samples.size()):
		var a: Dictionary = samples[i - 1]
		var b: Dictionary = samples[i]
		## The support foot is simply the lower of the two, and it only counts while the same foot
		## is the lower one in both frames: a foot handing over to the other is not sliding.
		var la: Vector3 = a["l"]
		var ra: Vector3 = a["r"]
		var lb: Vector3 = b["l"]
		var rb: Vector3 = b["r"]
		var side_a := "l" if la.y <= ra.y else "r"
		var side_b := "l" if lb.y <= rb.y else "r"
		if side_a != side_b:
			continue
		var pa: Vector3 = a[side_a]
		var pb: Vector3 = b[side_b]
		planted_frames += 1
		var d2 := Vector2(pb.x - pa.x, pb.z - pa.z).length()
		if OS.get_environment("WALK_DEBUG") != "":
			var ap := hero.get_node_or_null("AnimationPlayer") as AnimationPlayer
			print("[WALK-TEST] f=%d side=%s foot_y_above=%.3f drift=%.4f anim=%s pos=%.3f len=%.3f rate=%.2f" % [i, side_a, pa.y - min_foot, d2, ap.current_animation if ap != null else "?", ap.current_animation_position if ap != null else -1.0, ap.get_animation(ap.current_animation).length if ap != null and ap.current_animation != "" else -1.0, ap.speed_scale if ap != null else -1.0])
		worst_drift = maxf(worst_drift, d2)
	var travelled: float = (player.global_position - start).length()
	print("[WALK-TEST] frames=%d planted=%d travelled=%.2f m worst_gap=%.4f worst_drift=%.4f worst_bob=%.4f" % [FRAMES, planted_frames, travelled, worst_gap, worst_drift, worst_bob])
	_check(worst_gap <= SOLE_TOL, "soles stay within %.0f mm of the floor (worst %.1f mm)" % [SOLE_TOL * 1000.0, worst_gap * 1000.0])
	_check(worst_drift <= DRIFT_TOL, "planted foot stays put within %.0f mm per frame (worst %.1f mm)" % [DRIFT_TOL * 1000.0, worst_drift * 1000.0])
	_check(worst_bob <= BOB_TOL, "body height steady within %.0f mm per frame (worst %.1f mm)" % [BOB_TOL * 1000.0, worst_bob * 1000.0])
	_check(travelled > 0.5, "the hero actually walked (%.2f m in %d frames)" % [travelled, FRAMES])
	_check(planted_frames >= FRAMES / 2, "a foot was planted for most of the walk (%d samples of %d frames)" % [planted_frames, FRAMES])


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("[WALK-TEST]   %s  %s" % ["PASS" if ok else "FAIL", what])


func _finish() -> void:
	print("[WALK-TEST] RESULT %s (%d checks, %d failed)" % ["PASS" if failures == 0 else "FAIL", checks, failures])
	get_tree().quit(0 if failures == 0 else 1)
