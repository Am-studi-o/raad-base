extends SceneTree
## Round-4 item 4: the troll's own eight clips, played in the game's own creature, with the pose read
## from its skeleton. "The clip exists" is not proof that it plays; each check reads the playing clip,
## the clip time before and after, and a bone's world position, which only moves if the skeleton is
## actually being driven.

func _bone_probe(t) -> Vector3:
	var sk : Skeleton3D = null
	for n in t.find_children("*", "Skeleton3D", true, false):
		sk = n
		break
	if sk == null:
		return Vector3.ZERO
	var b := sk.find_bone("Hips")
	if b < 0:
		b = sk.find_bone("mixamorig_Hips")
	if b < 0:
		for i in sk.get_bone_count():
			var nm := String(sk.get_bone_name(i)).to_lower()
			if nm.contains("hip") or nm.contains("pelvis"):
				b = i
				break
	if b < 0:
		b = mini(1, sk.get_bone_count() - 1)
	## The bone in the skeleton's own space: world space would also move when the creature falls, and
	## that would look like the clip moving the pose.
	return sk.get_bone_global_pose(b).origin

func _init() -> void:
	await process_frame
	var ps := load("res://enemy/troll_enemy.tscn") as PackedScene
	var t = ps.instantiate()
	root.add_child(t)
	await process_frame
	var ap : AnimationPlayer = t.get("_ap")
	if ap == null:
		print("[ANIM] no AnimationPlayer")
		quit(0); return
	var clips : Array = ap.get_animation_list()
	print("[ANIM] clips=", clips)
	for n in t.find_children("*", "Skeleton3D", true, false):
		var sk2 := n as Skeleton3D
		var names : Array = []
		for i in mini(6, sk2.get_bone_count()):
			names.append(sk2.get_bone_name(i))
		print("[ANIM] bones=", sk2.get_bone_count(), " first=", names)
		break
	var fails := 0
	for c in clips:
		var name := String(c)
		if name == "RESET":
			continue
		var before_pose := _bone_probe(t)
		ap.play(name, 0.0)
		await process_frame
		var t0 := ap.current_animation_position
		var p0 := _bone_probe(t)
		await create_timer(0.25).timeout
		var t1 := ap.current_animation_position
		var p1 := _bone_probe(t)
		var moved := p0.distance_to(p1)
		var playing := ap.current_animation == name
		var advancing := t1 > t0
		if not playing or not advancing:
			fails += 1
		print("[ANIM] %-12s playing=%s clip_t %.2f->%.2f pose_moved=%.3f %s" % [
			name, str(playing), t0, t1, moved, ("OK" if (playing and advancing) else "FAIL")])
	## hit response and death
	var info := EquipmentResource.new()
	info.object_type = "SLASH"
	info.power = 20
	await create_timer(0.5).timeout
	t.hit(null, info)
	await create_timer(0.1).timeout
	print("[ANIM] after hit: clip=", ap.current_animation, " hp=", t.health)
	while t.health > 0:
		await create_timer(0.45).timeout
		t.hit(null, info)
	await create_timer(0.2).timeout
	print("[ANIM] after death: clip=", ap.current_animation, " dead=", t.get("dead"))
	print("[ANIM] RESULT ", ("PASS" if fails == 0 else "FAIL"), " fails=", fails)
	quit(0)
