extends Node3D
var p
var spots = [
	[Vector3(-6.0, 0.2, 30.0), 0.0],
	[Vector3(-10.0, 0.2, 28.0), 0.0],
	[Vector3(-6.0, 0.2, 20.0), PI],
	[Vector3(-20.0, 0.2, 24.0), -PI/2],
]
func _ready():
	var w = load("res://demo_level/world_castle.tscn").instantiate()
	add_child(w)
	await get_tree().process_frame
	await get_tree().process_frame
	p = w.get_node_or_null("PlayerCharacterBodySoulsBase")
	print("spots:", spots.size())
	for e in w.get_node("Enemies").get_children():
		if e is CharacterBody3D:
			print("ENEMY ", e.name, " ", e.global_position)
	for i in spots.size():
		await get_tree().create_timer(4.0).timeout
		if p:
			p.global_position = spots[i][0]
			p.rotation.y = spots[i][1]
			print("SPOT ", i, " player at ", p.global_position, " cam ", p.get_node("FollowCam/Camera3D").global_position if p.get_node_or_null("FollowCam/Camera3D") else "nocam")
			for e in w.get_node("Enemies").get_children():
				if e is CharacterBody3D and e.global_position.distance_to(p.global_position) < 8:
					print("  near enemy ", e.name, " at ", e.global_position)
