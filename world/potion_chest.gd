extends Node
class_name RaadChest
## The interact button had nothing to act on: neither playable level placed a single interactable, so
## pressing it did nothing anywhere in the game. One chest per level, near the spawn, gives it a real
## job - it opens once and gives back one potion charge (the inventory count the HUD already draws,
## capped at the three pips).

const SCENE := preload("res://interactable objects/chest/chest.tscn")
## The template builds its chest out of blue metal, which in this game's palette reads as an
## untextured placeholder box. Dark wood for the body and the lid; the gold lock it already has.
const WOOD := preload("res://demo_level/gridmap/gridmap_materials/TinyWood01.tres")
## The template's own metal is blue-grey and reads as an untextured box in this palette, so the lid
## gets plain dark iron made here: a wooden chest with an iron-banded lid and the gold lock it has.
const MAX_POTIONS := 3


static func place(parent: Node, player: Node, at: Vector3, yaw: float) -> Node3D:
	var chest: Node3D = SCENE.instantiate()
	chest.name = "PotionChest"
	parent.add_child(chest)
	chest.global_position = at
	var body: Node = chest.get_node_or_null("MeshInstance3D")
	if body is CSGBox3D:
		(body as CSGBox3D).material = WOOD
	var lid: Node = chest.get_node_or_null("CSGBox3D")
	if lid is CSGBox3D:
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color(0.14, 0.13, 0.12)
		iron.metallic = 0.65
		iron.roughness = 0.55
		(lid as CSGBox3D).material = iron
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
