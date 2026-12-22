extends SceneTree

# Prints the node tree of the imported hero glb so the player scene can be wired to it by real
# paths and indices instead of guessed ones. Temporary CI scaffolding.

func _init() -> void:
	var ps := load("res://assets/characters/knight_manny.glb") as PackedScene
	if ps == null:
		print("[INSPECT] cannot load hero glb")
		quit(1)
		return
	var root := ps.instantiate()
	_dump(root, 0)
	print("[INSPECT] done")
	root.free()
	quit()

func _dump(n: Node, depth: int) -> void:
	var pad := ""
	for i in depth:
		pad += "  "
	var extra := ""
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		var names := []
		for i in mini(4, sk.get_bone_count()):
			names.append(sk.get_bone_name(i))
		extra = " bones=%d first=%s" % [sk.get_bone_count(), str(names)]
	print("[INSPECT] %s%s (%s)%s" % [pad, n.name, n.get_class(), extra])
	for c in n.get_children():
		_dump(c, depth + 1)
