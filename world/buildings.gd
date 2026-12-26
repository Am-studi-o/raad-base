class_name RaadBuildings
extends RefCounted
## Poly Haven PBR materials and a timber-frame house built from them.
## Poly Haven is CC0 (polyhaven.com); the texture sets live in assets/tex/<id>/ (diff, nor, rough).
## The house keeps the footprint of the slot it replaces, so the street grid, the pockets and the route
## do not move: only the look changes.

const TEX_DIR := "res://assets/tex/"

## Every Poly Haven set was shot for a daylight archviz scene: the cobbles are warm sand, the
## plaster is cream, the tiles are terracotta. Under a black sky and a cold moon that palette is
## the loudest "sunny village" cue left in the frame, and no amount of lighting fixes a warm albedo.
## One cold multiply, in the one place every set is built, puts the whole village on the night side
## of the palette and leaves the warm half of it to the fires.
const NIGHT_TINT := Color(0.50, 0.54, 0.60)

static var _cache := {}


static func pbr(id: String, uv: Vector2) -> StandardMaterial3D:
	var key := id + "|" + str(uv)
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	var diff := TEX_DIR + id + "/diff.jpg"
	if ResourceLoader.exists(diff):
		m.albedo_texture = load(diff)
	var nor := TEX_DIR + id + "/nor.jpg"
	if ResourceLoader.exists(nor):
		m.normal_enabled = true
		m.normal_texture = load(nor)
		m.normal_scale = 1.0
	var rough := TEX_DIR + id + "/rough.jpg"
	if ResourceLoader.exists(rough):
		m.roughness_texture = load(rough)
	m.uv1_scale = Vector3(uv.x, uv.y, 1.0)
	m.uv1_triplanar = false
	m.roughness = 0.72
	m.metallic = 0.0
	m.metallic_specular = 0.5
	m.set_meta("raad_rough", 0.72)
	m.albedo_color = NIGHT_TINT
	_cache[key] = m
	return m


## World-triplanar twin of pbr(): no per-box UV scale, so every box built from the same texture
## shares one material and the whole village can be batched into a handful of MultiMeshes. Texel
## density is in world metres, so a wide wall and a thin post get the same grain.
static func pbr_world(id: String) -> StandardMaterial3D:
	var key := "world|" + id
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	var diff := TEX_DIR + id + "/diff.jpg"
	if ResourceLoader.exists(diff):
		m.albedo_texture = load(diff)
	var nor := TEX_DIR + id + "/nor.jpg"
	if ResourceLoader.exists(nor):
		m.normal_enabled = true
		m.normal_texture = load(nor)
	var rough := TEX_DIR + id + "/rough.jpg"
	if ResourceLoader.exists(rough):
		m.roughness_texture = load(rough)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(0.22, 0.22, 0.22)
	m.roughness = 0.72
	m.metallic = 0.0
	m.metallic_specular = 0.5
	m.albedo_color = NIGHT_TINT
	m.set_meta("raad_rough", 0.72)
	m.set_meta("tex_id", id)
	_cache[key] = m
	return m


## Merge every box marked with a tex_id into one MultiMesh per texture. The timber-frame village was
## ~800 single-box MeshInstance3D nodes, which is 800 draw calls before the shadow pass; this brings
## it to five.
static func batch(root: Node3D) -> int:
	var groups: Dictionary = {}
	var victims: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or not mi.has_meta("batch_tex"):
			continue
		var size: Vector3 = mi.get_meta("batch_size")
		var xf := mi.global_transform
		xf.basis = xf.basis.scaled(size)
		var id := String(mi.get_meta("batch_tex"))
		if not groups.has(id):
			groups[id] = []
		(groups[id] as Array).append(xf)
		victims.append(mi)
	for v in victims:
		## queue_free() already detaches the node at the end of the frame; removing it here as well
		## called remove_child() while the level was still adding children, which Godot rejects with
		## "Parent node is busy adding/removing children".
		v.queue_free()
	for id in groups.keys():
		var arr: Array = groups[id]
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = bm
		mm.instance_count = arr.size()
		for i in arr.size():
			mm.set_instance_transform(i, arr[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Batch_%s" % id
		mmi.multimesh = mm
		mmi.material_override = pbr_world(id)
		root.add_child(mmi)
	return groups.size()


## Measured, not assumed: merging the kit houses into per-material chunk meshes dropped draw calls
## by about a hundred but pushed submitted triangles up by 25% (a merged chunk cannot be culled per
## house, so the whole chunk is drawn every frame). The shadow budget in world/village_level.gd is
## what actually pays: 1151 draws / 884k triangles before, 562 / 385k after. The merge is kept here
## unused, as the record of the measurement, so nobody repeats it.
## Batch mode. A castle is a hundred boxes in one material, and a hundred MeshInstance3D nodes is a
## hundred draw calls in the colour pass and another hundred in the shadow pass. When a builder sets
## _collect_mat, box() records the transform instead of making a node, and the builder flushes the
## whole thing as one MultiMesh. Callers that use the returned node are untouched: the interception
## only happens for the one material the builder nominated.
static var _collect_mat: Material = null
static var _collect: Array = []

static func box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, yaw := 0.0, tilt := Vector3.ZERO) -> MeshInstance3D:
	if _collect_mat != null and mat == _collect_mat:
		_collect.append([size, pos, yaw, tilt])
		return null
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = Vector3(tilt.x, yaw, tilt.z)
	if mat != null and mat.has_meta("tex_id"):
		mi.set_meta("batch_tex", String(mat.get_meta("tex_id")))
		mi.set_meta("batch_size", size)
	parent.add_child(mi)
	return mi


## A two-storey timber-frame house: stone plinth, plastered walls, oak frame, reed roof.
## Returns the node; the caller measures it and adds the collider.
static func house(width: float, depth: float, seed_value: int) -> Node3D:
	var root := Node3D.new()
	root.name = "House"
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var storeys := 2 if (seed_value % 3) != 0 else 1
	var wall_h := 2.9 if storeys == 1 else 5.4
	var w := width
	var d := depth

	var stone := pbr_world("old_stone_wall")
	var plaster := pbr_world("plastered_stone_wall")
	var oak := pbr_world("wood_planks_dirt")
	var reed := pbr_world("reed_roof_03")
	var dark := pbr_world("wood_planks_dirt")

	# stone plinth
	box(root, Vector3(w + 0.4, 0.55, d + 0.4), Vector3(0, 0.27, 0), stone)
	# walls
	box(root, Vector3(w, wall_h, d), Vector3(0, 0.55 + wall_h * 0.5, 0), plaster)
	# jettied upper floor: a slightly wider band under the roof line
	if storeys == 2:
		box(root, Vector3(w + 0.35, 0.22, d + 0.35), Vector3(0, 0.55 + 2.7, 0), oak)

	# corner posts and mid posts
	var post_h := wall_h
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(root, Vector3(0.2, post_h, 0.2), Vector3(sx * (w * 0.5 - 0.1), 0.55 + post_h * 0.5, sz * (d * 0.5 - 0.1)), oak)
	for sx in [-1.0, 1.0]:
		box(root, Vector3(0.18, post_h, 0.18), Vector3(sx * (w * 0.5 - 0.1), 0.55 + post_h * 0.5, 0), oak)
	for sz in [-1.0, 1.0]:
		box(root, Vector3(0.18, post_h, 0.18), Vector3(0, 0.55 + post_h * 0.5, sz * (d * 0.5 - 0.1)), oak)

	# horizontal beams on every face, at the floor line of each storey
	var levels := [0.6, 0.55 + wall_h - 0.12]
	if storeys == 2:
		levels.append(0.55 + 2.75)
	for y in levels:
		box(root, Vector3(w + 0.06, 0.16, d + 0.06), Vector3(0, float(y), 0), oak)

	# diagonal braces on the two long faces
	for sz in [-1.0, 1.0]:
		for sx in [-1.0, 1.0]:
			var brace := box(root, Vector3(0.14, 1.5, 0.1), Vector3(sx * w * 0.22, 0.55 + wall_h * 0.55, sz * (d * 0.5 + 0.01)), oak)
			brace.rotation = Vector3(0.0, 0.0, sx * 0.7)

	# door and windows on the long face
	box(root, Vector3(1.0, 1.9, 0.12), Vector3(-w * 0.22, 0.55 + 0.95, -d * 0.5 - 0.02), dark)
	for sx in [-1.0, 1.0]:
		box(root, Vector3(0.75, 0.85, 0.1), Vector3(sx * w * 0.26, 0.55 + wall_h * 0.55, -d * 0.5 - 0.02), dark)
		box(root, Vector3(0.1, 0.85, 0.75), Vector3(w * 0.5 + 0.02, 0.55 + wall_h * 0.55, sx * d * 0.22), dark)

	# roof: two reed slabs meeting at a ridge, with an overhang
	var rise := 1.5
	var half_span := d * 0.5 + 0.55
	var slope := atan2(rise, half_span)
	var slab_len := sqrt(rise * rise + half_span * half_span)
	for sz in [-1.0, 1.0]:
		var slab := box(root, Vector3(w + 0.9, 0.16, slab_len), Vector3(0, 0.55 + wall_h + rise * 0.5, sz * half_span * 0.5), reed)
		slab.rotation = Vector3(sz * slope, 0.0, 0.0)
	# gable triangles, faked with a stepped wall so there is no hole under the roof
	var gable_h := rise
	for sx in [-1.0, 1.0]:
		var steps := 4
		for i in steps:
			var f := float(i) / float(steps)
			var hh := gable_h * (1.0 - f) / float(steps)
			box(root, Vector3(0.16, maxf(hh, 0.12), d * (1.0 - f)), Vector3(sx * (w * 0.5 - 0.08), 0.55 + wall_h + gable_h * f + hh * 0.5, 0), plaster)

	return root
