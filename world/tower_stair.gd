extends StaticBody3D
## The way up the tower. round_tower.glb is a closed 26 m shell with one door at the base and no
## interior floor or stairs, so its battlemented roof - a flat floor the hero can stand on, measured
## from the top - could not be reached at all.
##
## This is the climb: an interactable at the door that puts the hero on the roof. It has its own
## activate() rather than the template's trigger_interact(), which never clears the hero's `busy` flag
## (see potion_chest_body.gd).

var player: Node = null
var target := Vector3.ZERO


func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 9


func activate(_who: CharacterBody3D) -> void:
	if player == null or not is_instance_valid(player):
		## _build() runs before the hero is spawned, so the binding made there is empty; look it up.
		player = get_tree().current_scene.find_child("Player", true, false)
	if player == null:
		print("[STAIR] no player found")
		return
	player.global_position = target
	player.velocity = Vector3.ZERO
	print("[STAIR] hero up at ", target)
