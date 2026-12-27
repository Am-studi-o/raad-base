extends Node
class_name RaadChest
## The interact button had nothing to act on: neither playable level placed a single interactable, so
## pressing it did nothing anywhere in the game. One chest per level, near the spawn, gives it a real
## job - it opens once and gives back one potion charge (the inventory count the HUD already draws,
## capped at the three pips).

const SCENE := preload("res://interactable objects/chest/chest.tscn")
const MAX_POTIONS := 3


static func place(parent: Node, player: Node, at: Vector3, yaw: float) -> Node3D:
	var chest: Node3D = SCENE.instantiate()
	chest.name = "PotionChest"
	parent.add_child(chest)
	chest.global_position = at
	chest.rotation.y = yaw
	## One charge, once. `activate()` emits this signal on every press, so without the guard the chest
	## is an infinite potion fountain.
	var given := [false]
	chest.interactable_activated.connect(func() -> void:
		if given[0]:
			print("[CHEST] already emptied")
			return
		given[0] = true
		var inv = player.get("inventory_system")
		if inv == null:
			print("[CHEST] no inventory on the player")
			return
		var arr: Array = inv.get("inventory")
		if arr.is_empty():
			print("[CHEST] inventory empty")
			return
		var cur = arr[0]
		var before := int(cur.count)
		cur.count = mini(MAX_POTIONS, before + 1)
		inv.emit_signal("inventory_updated", arr)
		print("[CHEST] opened, potion %d -> %d" % [before, cur.count]))
	print("[CHEST] placed at ", at)
	return chest
