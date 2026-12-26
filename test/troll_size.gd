extends Node3D
## How tall is the troll in metres once troll_enemy.gd has applied its scale?

func _ready() -> void:
	var t = (load("res://enemy/troll_enemy.tscn") as PackedScene).instantiate()
	add_child(t)
	await get_tree().process_frame
	await get_tree().process_frame
	var box := AABB()
	var first := true
	for n in t.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	print("[TSIZE] troll box size=", box.size, " height=", snappedf(box.size.y, 0.01), " m  pos=", t.global_position)
	var hb := (load("res://player/player_charbody3d.tscn") as PackedScene).instantiate()
	add_child(hb)
	await get_tree().process_frame
	var pbox := AABB()
	var pf := true
	for n in hb.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.skin == null:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		pbox = b if pf else pbox.merge(b)
		pf = false
	print("[TSIZE] hero height=", snappedf(pbox.size.y, 0.01), " m  ratio troll/hero=", snappedf(box.size.y / maxf(pbox.size.y, 0.01), 2.0))
	print("[TSIZE] done")
	get_tree().quit()
