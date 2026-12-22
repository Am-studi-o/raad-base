extends Node3D

@export var material: Material

func _ready() -> void:
	_apply(self)

func _apply(n: Node) -> void:
	if n is MeshInstance3D and material != null:
		(n as MeshInstance3D).material_override = material
	for c in n.get_children():
		_apply(c)
