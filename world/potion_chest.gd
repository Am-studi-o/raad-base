extends Node
class_name RaadChest
## The interact button had nothing to act on: neither playable level placed a single interactable, so
## pressing it did nothing anywhere in the game. One chest per level, near the spawn, gives it a real
## job - it opens once and gives back one potion charge (the inventory count the HUD already draws,
## capped at the three pips).

const SCENE := preload("res://interactable objects/chest/chest.tscn")
## Its own activate(): the template's hangs the hero's `busy` flag forever (see that file).
const BODY := preload("res://world/potion_chest_body.gd")
## The template builds its chest out of blue metal, which in this game's palette reads as an
## untextured placeholder box. Dark wood for the body and the lid; the gold lock it already has.
const WOOD := preload("res://demo_level/gridmap/gridmap_materials/TinyWood01.tres")
## The template's own metal is blue-grey and reads as an untextured box in this palette, so the lid
## gets plain dark iron made in place(): a wooden chest with an iron-banded lid and the gold lock it
## already carries.
const MAX_POTIONS := 3


static func place(parent: Node, player: Node, at: Vector3, yaw: float) -> Node3D:
	var chest: Node3D = SCENE.instantiate()
	chest.name = "PotionChest"
	chest.set_script(BODY)
	chest.set("player", player)
	parent.add_child(chest)
	chest.global_position = at
	chest.rotation.y = yaw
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
	print("[CHEST] placed at ", at)
	return chest
