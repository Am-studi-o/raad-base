extends StaticBody3D
## The chest the hero can open, with its own activate().
##
## The template's chest calls player.trigger_interact("CHEST"), which awaits
## animation_tree.animation_measured before it clears `busy`. The animation tree has no state for a
## CHEST interact, so that signal never arrives: `busy` stayed true for the rest of the run, and every
## attack, dodge and potion after opening the chest was refused. Measured in the village: opened, then
## busy=true still 3 s later.
##
## This one opens the lid, plays the clack and gives the charge, and never touches the hero's state.

const MAX_POTIONS := 3

var player: Node = null
var given := false


func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 9


func activate(_who: CharacterBody3D) -> void:
	if given:
		print("[CHEST] already emptied")
		return
	given = true
	var ap: AnimationPlayer = get_node_or_null("ChestAnimPlayer")
	if ap != null:
		ap.play("open")
	var snd: AudioStreamPlayer3D = get_node_or_null("AudioStreamPlayer3D")
	if snd != null:
		snd.play()
	if player == null:
		print("[CHEST] no player bound")
		return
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
	print("[CHEST] opened, potion %d -> %d" % [before, cur.count])
