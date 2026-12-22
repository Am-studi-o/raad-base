extends Node
## Temporary diagnostic: lists every mesh under the player's equipment mounts with the values its
## materials end up with at runtime, so a dark blob can be traced to a node and a material by name
## instead of by guesswork. Prints to the log and, on the web build, to window.__equip.

func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var lines := PackedStringArray()
	for node in get_parent().find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var path := String(mi.get_path())
		if not (path.contains("WeaponSystem") or path.contains("GadgetSystem") or path.contains("ItemSystem")):
			continue
		var p := mi.global_position
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i)
			if m is BaseMaterial3D:
				var b := m as BaseMaterial3D
				lines.append("%s | surf %d | mat %s | albedo %s | metallic %.2f | rough %.2f | albedo_tex %s | override %s | pos %.2f %.2f %.2f" % [
					path, i, b.resource_name, str(b.albedo_color), b.metallic, b.roughness,
					str(b.albedo_texture != null), str(mi.get_surface_override_material(i) != null), p.x, p.y, p.z])
			else:
				lines.append("%s | surf %d | material none" % [path, i])
	var text := "\n".join(lines)
	print("[EQUIP]\n" + text)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__equip = %s" % JSON.stringify(text), true)
