extends Node3D
func _ready() -> void:
	var ps := load("res://rt_test.glb")
	if ps == null:
		print("[RT] load failed"); get_tree().quit(); return
	var n := (ps as PackedScene).instantiate()
	add_child(n)
	await get_tree().process_frame
	var ap: AnimationPlayer = null
	var sk: Skeleton3D = null
	for c in n.find_children("*", "AnimationPlayer", true, false):
		ap = c as AnimationPlayer
		break
	for c in n.find_children("*", "Skeleton3D", true, false):
		sk = c as Skeleton3D
		break
	if sk != null:
		print("[RT] bones=", sk.get_bone_count())
	if ap != null:
		var names := ap.get_animation_list()
		print("[RT] clips=", names.size(), " first=", names.slice(0, 8))
	print("[RT] done")
	get_tree().quit()
