extends SceneTree
func _init():
	await process_frame
	var ps := load("res://enemy/troll_enemy.tscn") as PackedScene
	var strong := load("res://enemy/stats_path_strong.tres")
	if strong == null:
		print("[HP500] stats missing")
		quit(0); return
	var t = ps.instantiate()
	t.stats = strong
	root.add_child(t)
	await process_frame
	var hp0 = t.health
	print("[HP500] start hp=", hp0, " max=", strong.max_health)
	var info := EquipmentResource.new()
	info.object_type = "SLASH"
	info.power = 20
	var hits := 0
	while t.health > 0 and hits < 40:
		## The creature's own 0.4 s hurt lock is what stops a second hit in the same window, so the
		## test waits it out between hits instead of firing them back to back.
		await create_timer(0.45).timeout
		t.hit(null, info)
		hits += 1
		if hits <= 3 or hits >= 24:
			print("[HP500] hit ", hits, " hp=", t.health)
	print("[HP500] dead=", t.get("dead"), " hits=", hits, " final_hp=", t.health)
	quit(0)
