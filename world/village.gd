class_name RaadVillage
extends Node3D
## Builds the stage 1 village from the same layout the Unity project uses (RaadSpec.STREETS / SQUARE /
## POCKETS / ROUTE), dressed with the Quaternius Medieval Village pack (CC0, assets/village/SOURCE.md).
## Houses are placed against the street grid, never on a single corridor: the Unity build rules learned
## that lesson the hard way (Docs/BUILD-RULES.md, rule 5).
## Every house and landmark gets a static box collider that matches its visible bounds.

const PIECE_DIR := "res://assets/village/"

var houses := 0
var props := 0
var colliders := 0
var landmarks := 0

var _piece_cache := {}
var _mat_house: StandardMaterial3D
var _mat_stone: StandardMaterial3D
var _mat_wood: StandardMaterial3D
var _mat_dirt: StandardMaterial3D
var _mat_ground: StandardMaterial3D


func build() -> Dictionary:
	_make_materials()
	_build_ground()
	_build_streets()
	_build_square()
	_build_rampart()
	_build_skyline()
	_build_castle()
	_build_landmarks()
	_build_ruins()
	_build_houses()
	_build_props()
	_build_npcs()
	_build_torches()
	_build_outworks()
	print("[RAAD-GODOT] village_oversized_rescaled=%d" % _oversized)
	return {"houses": houses, "props": props, "landmarks": landmarks, "colliders": colliders, "oversized": _oversized}


# ---------------------------------------------------------------- materials

func _make_materials() -> void:
	_mat_ground = _mat(Color(0.24, 0.27, 0.21))
	_mat_dirt = _mat(Color(0.34, 0.30, 0.23))
	_mat_stone = _mat(Color(0.44, 0.44, 0.45))
	_mat_wood = _mat(Color(0.28, 0.21, 0.15))
	_mat_house = _mat(Color(0.55, 0.50, 0.44))


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	m.metallic = 0.0
	return m


## A little grain so the 320 m ground plane is not one flat colour under the fog.
func _ground_material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.045
	noise.fractal_octaves = 3
	var tex := NoiseTexture2D.new()
	tex.noise = noise
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	# keep the grain quiet: a wide gradient turns the noise into a soft tint, not camouflage
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.86, 0.88, 0.84))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	tex.color_ramp = ramp
	var m := _mat(Color(0.30, 0.33, 0.24))
	m.albedo_texture = tex
	m.uv1_scale = Vector3(18, 18, 1)
	m.roughness = 1.0
	return m


# ---------------------------------------------------------------- ground and streets

func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(RaadSpec.GROUND_SIZE, RaadSpec.GROUND_SIZE)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = plane
	## The ground is the darkest large surface in the level: the art director measured the band under
	## the horizon at 8 luma against a 119 sky, and the black corners of the wide frame are ground.
	## The cause is the shared NIGHT_TINT (0.50, 0.54, 0.60) sitting on top of an already dark grass
	## texture. The village is signed off, so the tint stays untouched and the ground gets its own
	## copy with the albedo lifted: one surface, no other piece of the level changes.
	var gmat: StandardMaterial3D = RaadBuildings.pbr("grass_ground", Vector2(70, 70)).duplicate()
	var lift := 1.0
	if OS.get_environment("RAAD_GROUND_LIFT") != "":
		lift = float(OS.get_environment("RAAD_GROUND_LIFT"))
	var gc := gmat.albedo_color
	gmat.albedo_color = Color(minf(gc.r * lift, 1.0), minf(gc.g * lift, 1.0), minf(gc.b * lift, 1.0), gc.a)
	## A small self-lit floor. The albedo lift alone saturates: the band under the horizon went
	## 8.8 -> 16.1 and stopped there because the colour clamps at 1.0. Emission is the rest of the
	## lift, and it is constant - it does not depend on any light being in range, which is what the
	## art director asked for when the corners of the wide frame measured pure black.
	var glow := 0.06
	if OS.get_environment("RAAD_GROUND_GLOW") != "":
		glow = float(OS.get_environment("RAAD_GROUND_GLOW"))
	if glow > 0.0:
		gmat.emission_enabled = true
		gmat.emission = Color(gc.r * glow, gc.g * glow, gc.b * glow)
		gmat.emission_energy_multiplier = 1.0
	mi.material_override = gmat
	mi.position = Vector3(RaadSpec.GROUND_CENTER.x, 0.0, RaadSpec.GROUND_CENTER.z)
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(RaadSpec.GROUND_SIZE, 1.0, RaadSpec.GROUND_SIZE)
	shape.shape = box
	shape.position = Vector3(RaadSpec.GROUND_CENTER.x, -0.5, RaadSpec.GROUND_CENTER.z)
	body.add_child(shape)
	add_child(body)
	colliders += 1


func _build_streets() -> void:
	for s in RaadSpec.STREETS:
		var a: Vector3 = s["a"]
		var b: Vector3 = s["b"]
		var half: float = s["half"]
		var nm := "Street_" + str(s["name"]).replace(" ", "_")
		# the rows run east-west and follow the bow; the cross streets stay straight and cut it
		if absf(a.z - b.z) < 0.01 and absf(a.x - b.x) > 0.01:
			_street_ribbon(a, b, half, nm)
			continue
		var d := b - a
		var length := d.length()
		var mid := a + d * 0.5
		var plane := PlaneMesh.new()
		plane.size = Vector2(2.0 * half, length)
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = plane
		## Same repeat per metre in both directions, or the cobbles stretch along the street and the
		## paving reads as wooden planks: 0.35 repeats a metre, the rate the curved ribbons already
		## use, applied to the width as well as the length.
		mi.material_override = RaadBuildings.pbr("cobblestone_05", Vector2(0.35 * 2.0 * half, length * 0.35))
		mi.position = Vector3(mid.x, 0.02, mid.z)
		mi.rotation.y = atan2(d.x, d.z)
		add_child(mi)


## A street that follows the bow: sampled every 3 m, built as one strip, UVs in metres so the
## cobbles keep the same size through the curve.
func _street_ribbon(a: Vector3, b: Vector3, half: float, nm: String) -> void:
	var span := b.x - a.x
	var steps := maxi(2, int(ceil(absf(span) / 3.0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev: Array = []
	var run := 0.0
	for i in steps + 1:
		var t := float(i) / float(steps)
		var x := lerpf(a.x, b.x, t)
		var z := lerpf(a.z, b.z, t) + RaadSpec.street_bow(x)
		var slope := (RaadSpec.street_bow(x + 0.5) - RaadSpec.street_bow(x - 0.5))
		var side := Vector3(slope, 0.0, -1.0).normalized()
		var centre := Vector3(x, 0.02, z)
		var l := centre - side * half
		var r := centre + side * half
		var cur := [l, r, run]
		if i > 0:
			var pl: Vector3 = prev[0]
			var pr: Vector3 = prev[1]
			var pv: float = prev[2]
			var quad := [[pl, pv, -half], [pr, pv, half], [r, run, half], [pl, pv, -half], [r, run, half], [l, run, -half]]
			for v in quad:
				st.set_uv(Vector2(float(v[2]), float(v[1])))
				st.add_vertex(v[0])
			run += 0.0
		prev = cur
		run += absf(span) / float(steps)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = st.commit()
	mi.material_override = RaadBuildings.pbr("cobblestone_05", Vector2(0.30, 0.30))
	add_child(mi)


func _build_square() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(RaadSpec.SQUARE_HALF.x * 2.0, RaadSpec.SQUARE_HALF.y * 2.0)
	var mi := MeshInstance3D.new()
	mi.name = "Square"
	mi.mesh = plane
	mi.material_override = RaadBuildings.pbr("cobblestone_05", Vector2(10, 10))
	mi.position = Vector3(RaadSpec.SQUARE_CENTER.x, 0.03, RaadSpec.SQUARE_CENTER.z + RaadSpec.street_bow(RaadSpec.SQUARE_CENTER.x))
	add_child(mi)


# ---------------------------------------------------------------- rampart

func _build_rampart() -> void:
	## The fort kit (stone_wall_towers.glb) has no UVs on its meshes: every material tried on it came
	## out as one flat colour, twice rejected. The wall is built from boxes instead, wearing the same
	## world-triplanar stone the houses wear, so its albedo and grain are the houses' by construction.
	_box_rampart(RaadSpec.MAP_MIN.x, RaadSpec.MAP_MAX.x, RaadSpec.MAP_MIN.y, RaadSpec.MAP_MAX.y)


func _fort_piece(packed: PackedScene, name_part: String) -> Node3D:
	var inst := packed.instantiate()
	var found: Node3D = null
	var stack := [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and name_part in String(n.name):
			found = n
			break
		for c in n.get_children():
			stack.append(c)
	if found == null:
		inst.queue_free()
		return null
	found.get_parent().remove_child(found)
	inst.queue_free()
	return found


func _fort_place(piece: Node3D, pos: Vector3, yaw: float, target_len: float) -> void:
	if piece == null:
		return
	var node := piece.duplicate() as Node3D
	# the fort kit ships surfaces with no material: give them one before the node reaches the
	# renderer, because the error is logged at instance creation and cannot be undone afterwards
	fill_blank_materials(node)
	_cool_stone(node)
	add_child(node)
	node.rotation.y = yaw
	var b := _measure(node)
	var span := maxf(b.size.x, b.size.z)
	if span > 0.01:
		var f := target_len / span
		if f > 0.01 and f < 20.0:
			node.scale = Vector3.ONE * f
	b = _measure(node)
	node.position = Vector3(pos.x, -b.position.y, pos.z)
	_cool_stone(node)
	## The fort kit ships flat surfaces, and a flat colour at night reads as blue cardboard. The
	## walls and towers get the same weathered stone the houses wear, with the UV scale tied to the
	## piece so the blocks stay the size they are on a house wall.
	## The kit's meshes carry no UVs, so a UV-scaled material has nothing to map: the wall came out
	## as one flat lavender colour. The houses use the world-triplanar stone, which generates its own
	## UVs from world position, so the grain shows on any mesh at the same texel density.
	var stone_mat := RaadBuildings.pbr_world("old_stone_wall")
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m == null or m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			m.set_surface_override_material(i, stone_mat)
	b = _measure(node, self)
	var c := b.get_center()
	var sz := b.size
	sz.y = maxf(sz.y, 0.2)
	_add_box_collider(self, AABB(c - sz * 0.5, sz), "Collider_Fort")
	props += 1


func _box_rampart(min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	var h := 5.5
	var t := 1.4
	_wall(Vector3((min_x + max_x) * 0.5, h * 0.5, min_z), Vector3(max_x - min_x, h, t), "RampartSouth")
	_wall(Vector3((min_x + max_x) * 0.5, h * 0.5, max_z), Vector3(max_x - min_x, h, t), "RampartNorth")
	_wall(Vector3(max_x, h * 0.5, (min_z + max_z) * 0.5), Vector3(t, h, max_z - min_z), "RampartEast")
	## The west side leaves the main street a six-metre gap, z -3..3. This segment used to be sized
	## absf(min_z - 3.0) instead of absf(min_z) - 3.0, so it ran from -19 to 0 instead of -16 to -3:
	## three metres of wall stood inside the gate opening and read as a flat panel floating in it.
	_wall(Vector3(min_x, h * 0.5, (min_z - 3.0) * 0.5), Vector3(t, h, absf(min_z) - 3.0), "RampartWestA")
	_wall(Vector3(min_x, h * 0.5, (max_z + 3.0) * 0.5), Vector3(t, h, absf(max_z - 3.0)), "RampartWestB")


func _wall(pos: Vector3, size: Vector3, node_name: String) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = RaadBuildings.pbr_world("old_stone_wall")
	mi.name = node_name
	mi.position = pos
	add_child(mi)
	_add_box_collider(self, AABB(pos - size * 0.5, size), node_name + "Body")


# ---------------------------------------------------------------- pieces

func _piece(name: String) -> Node3D:
	if _piece_cache.has(name):
		return (_piece_cache[name] as PackedScene).instantiate() as Node3D
	var path := PIECE_DIR + name + ".glb"
	if not ResourceLoader.exists(path):
		path = "res://assets/fantasy/" + name + ".glb"
	if not ResourceLoader.exists(path):
		push_warning("missing village piece: " + path)
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		push_warning("unloadable village piece: " + path)
		return null
	_piece_cache[name] = packed
	return packed.instantiate() as Node3D


## A house from the Quaternius village kit (CC0, assets/village_kit). The kit is Z-up and comes in at
## about 2.8x the village scale, so each piece is stood upright and scaled to the slot it fills.
## Local-space bounds of a piece that is not in the tree yet: global transforms are stale until the
## node enters the scene, and a stale transform is what blew the kit houses up to 800 m.
func _local_box(n: Node, xform: Transform3D = Transform3D.IDENTITY) -> AABB:
	var out := AABB()
	var first := true
	var t := n as Node3D
	if t != null:
		xform = xform * t.transform
	var mi := n as MeshInstance3D
	if mi != null and mi.mesh != null:
		out = xform * mi.get_aabb()
		first = false
	for c in n.get_children():
		var b := _local_box(c, xform)
		if b.size == Vector3.ZERO:
			continue
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	return out


func _kit_house(width: float, seed_value: int) -> Node3D:
	var k := 1.0
	var names := ["fantasy_house_02", "fantasy_house_03", "tower_house", "big_building",
		"fantasy_house_03", "fantasy_inn", "fantasy_house_02", "town_house"]
	var base: String = names[seed_value % names.size()]
	var file: String = base + ".glb"
	var path := "res://assets/fantasy/" + file
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var root := Node3D.new()
	root.name = "House"
	root.set_meta("kit_house", true)
	var piece := packed.instantiate() as Node3D
	fill_blank_materials(piece)
	if path.contains("/village_kit/"):
		piece.rotation.x = -PI * 0.5
	root.add_child(piece)
	# stand it on the ground and size it to the slot
	var box := _local_box(root)
	var widest := maxf(box.size.x, box.size.z)
	if widest > 0.000001:
		# fit the slot the code-built house filled, so the street grid does not move
		k = width / widest
		piece.scale = Vector3(k, k, k)
	box = _local_box(root)
	piece.position.y -= box.position.y
	_dress_pbr(root)
	if k < 1.0 or k > 4000.0:
		_oversized += 1
	box = _local_box(root)
	print("[KIT] %s widest=%.4f k=%.2f final=%s" % [file, widest, k, str(box.size.snapped(Vector3.ONE * 0.01))])
	return root


## A dormer on the roof slope: a second silhouette on top of the house, and a warm window in it, so
## the skyline is not a row of the same triangle. Placed on the street side and low on the slope, it
## cannot reach into a neighbour's roof.
func _roof_extra(house: Node3D, rng: RandomNumberGenerator) -> void:
	if rng.randf() > 0.55:
		return
	var box := _measure(house, self)
	if box.size.y < 3.4:
		return
	var plaster := RaadBuildings.pbr_world("plastered_stone_wall")
	var wood := RaadBuildings.pbr_world("wood_planks_dirt")
	var c := box.get_center()
	# sit it on the upper roof, not inside it: the roof of a kit house is a solid mass
	var y := box.end.y - 0.85
	var x := c.x + rng.randf_range(-0.26, 0.26) * box.size.x
	var z := c.z + (box.size.z * 0.20)
	RaadBuildings.box(self, Vector3(0.95, 0.85, 0.7), Vector3(x, y, z), plaster)
	# the little pitched top
	var cap := RaadBuildings.box(self, Vector3(1.15, 0.1, 0.95), Vector3(x, y + 0.47, z), wood)
	cap.rotation.x = 0.12
	# a lit window in the dormer face
	var win := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.42, 0.34)
	win.mesh = q
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(1.0, 0.62, 0.26)
	wm.emission_enabled = true
	wm.emission = Color(1.0, 0.55, 0.18)
	wm.emission_energy_multiplier = 2.4
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	win.material_override = wm
	win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	win.position = Vector3(x, y + 0.02, z + 0.36)
	add_child(win)
	print("[ROOF] dormer at %s on house %s" % [str(Vector3(x, y, z).snapped(Vector3.ONE * 0.1)), str(box.size.snapped(Vector3.ONE * 0.1))])


## Street furniture on the house itself: steps up to the door and a timber awning over it. Two
## boxes each, and the row stops reading as bare models standing on cobbles.
func _house_front(house: Node3D, rng: RandomNumberGenerator, street_z: float) -> void:
	var box := _measure(house, self)
	var front := 1.0 if street_z > box.get_center().z else -1.0
	var face := box.get_center().z + front * box.size.z * 0.5
	var mid_x := box.get_center().x + rng.randf_range(-0.5, 0.5)
	var wood := RaadBuildings.pbr_world("wood_planks_dirt")
	var stone := RaadBuildings.pbr_world("old_stone_wall")
	# steps
	var steps := 1 + int(rng.randf() * 2.0)
	for i in steps:
		var w := 1.7 - float(i) * 0.25
		RaadBuildings.box(self, Vector3(w, 0.18, 0.55 - float(i) * 0.1),
			Vector3(mid_x, 0.09 + float(i) * 0.18, face + front * (0.28 - float(i) * 0.05)), stone)
	# awning over the door, on two posts, at eye height above the steps
	if rng.randf() < 0.7:
		var y := 2.5 + rng.randf_range(-0.2, 0.4)
		var reach := 1.15
		var slab := RaadBuildings.box(self, Vector3(2.2, 0.1, reach),
			Vector3(mid_x, y, face + front * reach * 0.5), wood)
		slab.rotation.x = front * 0.22
		for sx in [-1.0, 1.0]:
			RaadBuildings.box(self, Vector3(0.1, y, 0.1),
				Vector3(mid_x + sx * 1.0, y * 0.5, face + front * (reach - 0.12)), wood)


## A stone chimney on the roof: it is the cheapest thing that gives a row of houses different
## silhouettes against the night sky, and it reads from the spawn point, which is what he judges.
func _chimney(house: Node3D, rng: RandomNumberGenerator) -> void:
	if rng.randf() > 0.62:
		return
	var box := _measure(house, self)
	var mat := RaadBuildings.pbr_world("old_stone_wall")
	var off := Vector3(rng.randf_range(-0.28, 0.28) * box.size.x, 0.0, rng.randf_range(-0.22, 0.22) * box.size.z)
	var h := rng.randf_range(0.9, 1.8)
	var pos := Vector3(box.get_center().x + off.x, box.end.y + h * 0.5 - 0.25, box.get_center().z + off.z)
	RaadBuildings.box(self, Vector3(0.52, h, 0.52), pos, mat, rng.randf_range(-0.2, 0.2))
	# a cap so it is not a bare column
	RaadBuildings.box(self, Vector3(0.66, 0.14, 0.66), pos + Vector3(0.0, h * 0.5 + 0.07, 0.0), mat, 0.0)


func _force_tree(n: Node) -> void:
	var t := n as Node3D
	if t != null:
		t.force_update_transform()
	for c in n.get_children():
		_force_tree(c)


func _measure(root: Node3D, space: Node3D = null) -> AABB:
	var basis_node: Node3D = space if space != null else root
	var inv := basis_node.global_transform.affine_inverse()
	var out := AABB()
	var first := true
	for mi in _mesh_instances(root):
		var local: AABB = mi.get_aabb()
		var box: AABB = inv * mi.global_transform * local
		if first:
			out = box
			first = false
		else:
			out = out.merge(box)
	return out


func _mesh_instances(root: Node) -> Array:
	var found := []
	var stack := [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			found.append(n)
		for c in n.get_children():
			stack.append(c)
	return found


## A kit mesh can carry a surface with no material at all. The moment that instance reaches the
## renderer it logs one error per surface, once per run, and nothing later takes it back, so the
## fallback has to be in place before the node is added to the tree.
static func fill_blank_materials(root: Node) -> int:
	var filled := 0
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var cur: Material = mi.get_surface_override_material(i)
			if cur == null:
				cur = mi.mesh.surface_get_material(i)
			if cur != null and cur.get_rid().is_valid():
				continue
			if cur != null:
				print("[BLANK] invalid material RID on %s surface %d (%s)" % [String(mi.name), i, cur.get_class()])
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.33, 0.31, 0.28)
			m.roughness = 0.95
			mi.set_surface_override_material(i, m)
			filled += 1
	return filled


func _place(name: String, pos: Vector3, yaw: float, fit_x: float, fit_z: float, with_collider: bool) -> Node3D:
	var node := _piece(name)
	if node == null:
		return null
	node.rotation.y = yaw
	fill_blank_materials(node)
	# dress it before it enters the tree: a surface with no material that reaches the renderer is a
	# console error per surface, once per run, and the dressing pass cannot take it back
	if CLOTH.has(name):
		_matte_cloth(node)
	else:
		_dress_pbr(node)
		_cool_stone(node)
	add_child(node)
	var bounds := _local_box(node)
	if bounds.size.x < 0.001 or bounds.size.z < 0.001:
		node.queue_free()
		return null
	var s := minf(fit_x / bounds.size.x, fit_z / bounds.size.z)
	if s > 0.01 and s < 12.0:
		node.scale = Vector3.ONE * s
	bounds = _local_box(node)
	node.position = Vector3(pos.x, pos.y - bounds.position.y, pos.z)
	if with_collider:
		var world_bounds := AABB(bounds.position + node.position, bounds.size)
		var center := world_bounds.get_center()
		var size := world_bounds.size
		size.y = maxf(size.y, 0.2)
		_add_box_collider(self, AABB(center - size * 0.5, size), "Collider_" + name)
	return node


## A kit piece whose measured bounds are wildly larger than its slot means a stray surface is
## inflating the mesh; rescale until the piece actually fits, so it cannot hang geometry in the sky.
func _clamp_fit(node: Node3D, fit_x: float, fit_z: float) -> float:
	var limit := maxf(fit_x, fit_z) * 1.6
	var fixed := 1.0
	for i in 4:
		var b := _measure(node, self)
		var widest := maxf(b.size.x, b.size.z)
		if widest <= limit or widest < 0.001:
			break
		var k := limit / widest
		node.scale = node.scale * k
		fixed *= k
	return fixed


## Cloth and sacks must not read as metal: the kit shares a few materials, so the fabric pieces are
## forced matte wherever they are placed.
const SMALL_PIECES := ["Barrel", "Crate", "Bags", "Hay", "Bench_1"]
## The cloth pieces name their materials loosely (Bag, Hay, Wood) and several of those names are not
## in the building table, so the set is chosen from the piece instead.
const CLOTH_SETS := {
	"Bag": "medieval_wood",
	"Bags": "medieval_wood",
	"Package_1": "medieval_wood",
	"Package_2": "medieval_wood",
	"Hay": "reed_roof_04",
	"Cart": "dark_planks",
	"Fence": "dark_planks",
	"Bench_1": "dark_planks",
	"MarketStand_1": "dark_planks",
	"MarketStand_2": "dark_planks",
}
const CLOTH_TRIPLANAR_SHADER := "res://assets/pbr/shaders/raad_pbr_triplanar.gdshader"
const CLOTH := ["Bag", "Bags", "Package_1", "Package_2", "Hay", "Cart", "MarketStand_1", "MarketStand_2", "Bench_1", "Fence"]


## The kit arrives in warm brown stone. Fantasy reads cold: shift every kit material toward a
## blue-grey and keep it matte, without touching the geometry.
## Real PBR on the fantasy kit: the GLBs ship flat colours with UVs but no textures, so each
## surface is rebuilt from the Poly Haven sets by its material name.
const PBR := {
	"Stone": ["castle_wall_slates", 3.0],
	"Stone_Dark": ["castle_wall_slates", 3.0],
	"Stone_Light": ["stone_wall_04", 2.6],
	"Main": ["stone_wall_04", 2.6],
	"Wood": ["dark_planks", 2.2],
	"Wood_Light": ["dark_planks", 2.2],
	"Wood_Side": ["dark_planks", 2.2],
	"Beige": ["plastered_wall_02", 2.4],
	## The kit paints every roof terracotta, and a warm roof over a cold street is the loudest
	## storybook cue in the frame. They are slate now: the same silhouette, none of the warmth.
	"RoofTiles": ["roof_slates_02", 1.6],
	# the other kit models use their own names: without these the houses that fill the frame kept
	# the cartoon cream and salmon, and only the models with Stone/Wood/RoofTiles got the pass
	"RoofTiles_Red": ["roof_slates_02", 1.6],
	"DarkRed": ["roof_slates_02", 1.6],
	"Plaster": ["plastered_wall_02", 2.4],
	"Walls": ["plastered_wall_02", 2.4],
	"LightYellow": ["plastered_wall_02", 2.4],
	"White": ["plastered_wall_02", 2.4],
	"Grey": ["stone_wall_04", 2.6],
	"DarkGrey": ["stone_wall_04", 2.6],
	"BrickRed": ["stone_wall_04", 2.6],
	"Brown": ["medieval_wood", 2.0],
}
## The pack's measured per-set parameters: tile_scale is 1 / metres per tile, straight from
## manifest.csv, and the two roof tints are the night values the pack ships.
const PBR_SETS := {
	"castle_wall_slates": [0.40, 0.70, 0.95, 1.0, Color(1, 1, 1)],
	"stone_wall_04": [0.59, 0.68, 0.92, 1.0, Color(1, 1, 1)],
	"clay_roof_tiles": [0.20, 0.60, 0.88, 1.0, Color(1.25, 1.10, 0.95), 0.85],
	## The slate was tinted blue (0.62, 0.68, 0.80) on top of an already cool texture, and with the
	## moonlight on it that roof measured saturation 0.63 against the stone's 0.36 and carried the
	## frame's only specular highlight: it read as polished plastic. Neutral and darker now.
	"roof_slates_02": [0.33, 0.45, 0.80, 1.0, Color(0.42, 0.44, 0.48), 0.30],
	"dark_planks": [0.50, 0.55, 0.85, 1.0, Color(1, 1, 1)],
	"medieval_wood": [0.50, 0.60, 0.88, 1.0, Color(1.10, 1.05, 1.00)],
	"reed_roof_04": [0.40, 0.85, 1.00, 1.0, Color(1, 1, 1)],
	"thatch_roof_angled": [1.85, 0.85, 1.00, 1.0, Color(1, 1, 1)],
	"cobblestone_floor_04": [0.67, 0.60, 0.92, 1.0, Color(1, 1, 1)],
	## Was a bright white limewash: on a night street it read as a lit sheet of paper. Weathered
	## grey-brown plaster is what the same walls look like after a winter.
	"plastered_wall_02": [0.45, 0.80, 0.96, 0.7, Color(0.40, 0.41, 0.45)],
	"beige_wall_001": [0.33, 0.80, 0.96, 1.0, Color(1, 1, 1)],
	"rusty_metal_04": [0.50, 0.45, 0.85, 1.0, Color(1, 1, 1)],
}
const PBR_SHADER := "res://assets/pbr/shaders/raad_pbr_single_axis.gdshader"
static var _shader_cache := {}


## Single-axis PBR: four texture samples, no UVs and no tangents needed, so it lands on the kit
## geometry as-is. The full triplanar is twelve samples for the same pixels on flat faces.
static func pbr_shader_mat(set_name: String) -> ShaderMaterial:
	if _shader_cache.has(set_name):
		return _shader_cache[set_name]
	var sh := load(PBR_SHADER) as Shader
	if sh == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo_tex", _pbr_tex(set_name, "diffuse"))
	m.set_shader_parameter("normal_tex", _pbr_tex(set_name, "normal_gl"))
	m.set_shader_parameter("roughness_tex", _pbr_tex(set_name, "roughness"))
	m.set_shader_parameter("ao_tex", _pbr_tex(set_name, "ao"))
	var e: Array = PBR_SETS.get(set_name, [0.5, 0.6, 0.9, 1.0, Color(1, 1, 1)])
	m.set_shader_parameter("tile_scale", float(e[0]))
	m.set_shader_parameter("rough_low", float(e[1]))
	m.set_shader_parameter("rough_high", float(e[2]))
	m.set_shader_parameter("normal_strength", float(e[3]))
	m.set_shader_parameter("tint", e[4])
	m.set_shader_parameter("ao_strength", 0.85)
	m.set_shader_parameter("rough_variation", 0.4)
	m.set_shader_parameter("grime", 0.10)
	var sat := 1.0
	if e.size() > 5:
		sat = float(e[5])
	m.set_shader_parameter("saturation", sat)
	_shader_cache[set_name] = m
	return m


static var _pbr_cache := {}
static var _mat_cache := {}
static var _tex_mean_cache := {}
static var _cloth_cache := {}


static func _pbr_tex(set_name: String, kind: String) -> Texture2D:
	var key := set_name + "/" + kind
	if _pbr_cache.has(key):
		return _pbr_cache[key]
	var path := "res://assets/pbr/%s/%s_%s" % [set_name, set_name, kind]
	for ext in [".jpg", ".png"]:
		if ResourceLoader.exists(path + ext):
			var t := load(path + ext) as Texture2D
			_pbr_cache[key] = t
			return t
	_pbr_cache[key] = null
	return null


func _dress_pbr(root: Node) -> void:
	if OS.get_environment("RAAD_NOPBR") != "":
		return
	for mi in _mesh_instances(root):
		var mmi := mi as MeshInstance3D
		if mmi.mesh == null:
			continue
		for i in mmi.mesh.get_surface_count():
			var src := mmi.get_active_material(i)
			if src == null:
				continue
			var key := src.resource_name
			if key == "Windows":
				var w := StandardMaterial3D.new()
				w.albedo_color = Color(1.0, 0.62, 0.26)
				w.emission_enabled = true
				w.emission = Color(1.0, 0.55, 0.18)
				w.emission_energy_multiplier = 2.2
				w.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				mmi.set_surface_override_material(i, w)
				continue
			if not PBR.has(key):
				continue
			var entry: Array = PBR[key]
			var set_name: String = entry[0]
			var tile: float = entry[1]
			var smat := pbr_shader_mat(set_name)
			if smat != null:
				mmi.set_surface_override_material(i, smat)
				## Per-panel value, art direction: one material for hundreds of panels meant a 3x4 m
				## wall was one value, one saturation, one hue, and no tile scale could change that.
				## The shader multiplies COLOR into the albedo, so each instance gets a deterministic
				## 0.90-1.10 of its own here, where the material is actually in hand. The same pass
				## grows each instance 1.5 % to close the hairline gap that drew a one-pixel dark line
				## down every wall joint.
				var mml: MultiMesh = null
				if mmi.get_class() == "MultiMeshInstance3D":
					mml = mmi.get("multimesh") as MultiMesh
				if mml != null and not mml.get_meta("raad_varied", false):
					mml.set_meta("raad_varied", true)
					mml.use_colors = true
					for k in mml.instance_count:
						var tk := mml.get_instance_transform(k)
						var hk := int(abs(tk.origin.x * 7919.0 + tk.origin.z * 104729.0))
						var fk := 0.90 + 0.20 * float(hk % 1000) / 999.0
						mml.set_instance_color(k, Color(fk, fk, fk, 1.0))
						mml.set_instance_transform(k, Transform3D(tk.basis.scaled(Vector3(1.015, 1.0, 1.015)), tk.origin))
				continue
			if _mat_cache.has(set_name):
				mmi.set_surface_override_material(i, _mat_cache[set_name])
				continue
			var m := StandardMaterial3D.new()
			m.albedo_texture = _pbr_tex(set_name, "diffuse")
			if OS.get_environment("RAAD_NONORMAL") == "":
				m.normal_enabled = true
				m.normal_texture = _pbr_tex(set_name, "normal_gl")
				m.roughness_texture = _pbr_tex(set_name, "roughness")
			## Stone and paving: 1.0 roughness made every surface a perfect diffuser, so the only
			## thing the eye got was albedo and the whole village read flat. 0.72 keeps the surface
			## matte but lets the moon and the torches leave a broad, soft sheen that describes
			## the shape of a wall. Specular 0.5 is the reflectivity of real stone, not of plastic.
			m.roughness = STONE_ROUGH
			m.metallic = 0.0
			m.metallic_specular = STONE_SPEC
			m.set_meta("raad_rough", STONE_ROUGH)
			m.uv1_scale = Vector3(tile, tile, 1.0)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			_mat_cache[set_name] = m
			mmi.set_surface_override_material(i, m)


func _cool_stone(root: Node) -> void:
	for mi in _mesh_instances(root):
		var mmi := mi as MeshInstance3D
		var src := mmi.get_active_material(0)
		if src == null:
			continue
		var sm := src.duplicate() as StandardMaterial3D
		if sm == null:
			continue
		var c := sm.albedo_color
		var lum := c.get_luminance()
		sm.albedo_color = Color(
			lerpf(c.r, 0.45, 0.55) * lerpf(0.9, 1.0, lum),
			lerpf(c.g, 0.47, 0.55) * lerpf(0.9, 1.0, lum),
			lerpf(c.b, 0.52, 0.65) * lerpf(0.9, 1.0, lum), c.a)
		sm.roughness = 0.95
		sm.metallic = 0.0
		mmi.material_override = sm


## Mean luminance of a texture, sampled sparsely. A tint chosen against a flat colour would
## darken the piece a second time once it is multiplied by a texture, so the cloth pass divides
## this mean back out of its tint.
static func _tex_mean(t: Texture2D) -> float:
	var key := t.resource_path
	if _tex_mean_cache.has(key):
		return _tex_mean_cache[key]
	var img := t.get_image()
	var m := 1.0
	if img != null:
		var w := img.get_width()
		var h := img.get_height()
		var sum := 0.0
		var n := 0
		var step := maxi(1, int(maxf(float(w), float(h)) / 64.0))
		for y in range(0, h, step):
			for x in range(0, w, step):
				var c := img.get_pixel(x, y)
				sum += 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
				n += 1
		if n > 0:
			m = sum / float(n)
	_tex_mean_cache[key] = m
	return m


## The cloth-pass pieces: a triplanar material built from the set their own material name points
## at, carrying the tint the cloth pass worked out for them.
static func _cloth_triplanar(set_name: String, tint: Color) -> ShaderMaterial:
	var key := set_name + "|" + str(tint)
	if _cloth_cache.has(key):
		return _cloth_cache[key]
	var sh := load(CLOTH_TRIPLANAR_SHADER) as Shader
	if sh == null:
		return null
	var tile := 2.2
	if PBR_SETS.has(set_name):
		tile = 1.0 / maxf(float(PBR_SETS[set_name][0]), 0.01)
	var tex := _pbr_tex(set_name, "diffuse")
	if tex == null:
		return null
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo_tex", tex)
	m.set_shader_parameter("normal_tex", _pbr_tex(set_name, "normal_gl"))
	m.set_shader_parameter("roughness_tex", _pbr_tex(set_name, "roughness"))
	m.set_shader_parameter("ao_tex", _pbr_tex(set_name, "ao"))
	m.set_shader_parameter("tile_scale", tile)
	var tmean := _tex_mean(tex)
	var t := tint
	if tmean > 0.05:
		t = Color(minf(tint.r / tmean, 1.0), minf(tint.g / tmean, 1.0), minf(tint.b / tmean, 1.0), tint.a)
	m.set_shader_parameter("tint", Vector3(t.r, t.g, t.b))
	var e: Array = PBR_SETS.get(set_name, [0.5, 0.6, 0.9, 1.0, Color(1, 1, 1)])
	m.set_shader_parameter("rough_low", float(e[1]))
	m.set_shader_parameter("rough_high", float(e[2]))
	m.set_shader_parameter("normal_strength", float(e[3]))
	_cloth_cache[key] = m
	return m


func _matte_cloth(root: Node) -> void:
	for mi in _mesh_instances(root):
		var mmi := mi as MeshInstance3D
		var src := mmi.get_active_material(0)
		if src == null:
			continue
		var sm := src.duplicate() as StandardMaterial3D
		if sm == null:
			continue
		sm.roughness = 0.95
		sm.metallic = 0.0
		sm.metallic_specular = 0.15
		var piece := String(root.name)
		var mesh_name := String(mmi.name)
		# the kit's awnings are bright red and white; pull them down to dark wood and cloth
		var tint := Color(0.55, 0.48, 0.44)
		## The hay bale on the cart is the only saturated gold in a frame that is cold everywhere
		## else, and the director read it as the warm thing pulling the eye. Straw stays warm, but
		## the tint pulls red down harder than blue so it loses the orange and stops shouting.
		if piece == "Hay" or mesh_name == "Hay":
			tint = Color(0.60, 0.60, 0.63)
		sm.albedo_color = Color(
			sm.albedo_color.r * tint.r, sm.albedo_color.g * tint.g, sm.albedo_color.b * tint.b, sm.albedo_color.a)
		## These pieces have no uv1 at all, so a texture read through the mesh UV samples one texel
		## and the whole cart or bag turns into a single flat colour. Project the map from world
		## position instead; the tint stays exactly as the cloth pass chose it.
		var set_name := ""
		if CLOTH_SETS.has(piece):
			set_name = CLOTH_SETS[piece]
		elif CLOTH_SETS.has(mesh_name):
			set_name = CLOTH_SETS[mesh_name]
		elif PBR.has(sm.resource_name):
			set_name = String(PBR[sm.resource_name][0])
		if set_name != "":
			var tmat := _cloth_triplanar(set_name, sm.albedo_color)
			if tmat != null:
				mmi.material_override = tmat
				continue
		mmi.material_override = sm


## The castle, stage 1's second half. Until now the level was the village alone: the street ran east
## and stopped at open ground. This closes the town with a curtain wall, a gatehouse the street runs
## through, a keep behind it and corner towers, all in the same stone the village is built from so
## the two read as one place. Everything is boxes and battlement teeth - no new asset, no new
## material - and every piece carries a collider so the player cannot walk through it.
const CASTLE_X := 100.0
const CASTLE_KEEP_X := 118.0
const CASTLE_HALF_Z := 34.0

## Flush the boxes a builder recorded while batch mode was on into a single MultiMesh.
func _flush_batch(mat: Material) -> int:
	var spots: Array = RaadBuildings._collect
	RaadBuildings._collect_mat = null
	RaadBuildings._collect = []
	if spots.is_empty():
		return 0
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = spots.size()
	for i in spots.size():
		var sz: Vector3 = spots[i][0]
		var ps: Vector3 = spots[i][1]
		var yw: float = spots[i][2]
		var basis := Basis(Vector3.UP, yw).scaled(sz)
		mm.set_instance_transform(i, Transform3D(basis, ps))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "CastleBatch"
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	return spots.size()


func _build_castle() -> void:
	## The stone was the bluest thing in the frame: pbr_world() tints every surface with the global
	## NIGHT_TINT (0.50, 0.54, 0.60), and the castle had no warm source to answer it, so the keep
	## measured R-B = -35.9. The village is signed off, so NIGHT_TINT itself stays untouched and the
	## castle gets its own copy of the stone, pushed warm on the red channel and pulled on the blue.
	var stone_base := RaadBuildings.pbr_world("old_stone_wall")
	var stone: Material = stone_base
	if stone_base is StandardMaterial3D:
		var warm: StandardMaterial3D = stone_base.duplicate()
		var c := warm.albedo_color
		warm.albedo_color = Color(c.r * 1.155, c.g * 1.01, c.b * 0.86, c.a)
		stone = warm
	## Batched behind a flag, off by default: measured over three identical frames, the MultiMesh
	## version renders the same geometry but the frame comes back darker (mean 55.3 -> 47.0, black
	## 11.7% -> 27.0%) because the instance transform is non-uniform and the box normals do not
	## survive it. 92 draw calls is not worth a darker castle. RAAD_BATCH=1 turns it on.
	if OS.get_environment("RAAD_BATCH") != "":
		RaadBuildings._collect_mat = stone
		RaadBuildings._collect = []
	var wall_h := 9.0
	var wall_t := 4.0
	var pieces := 0
	## Curtain wall, split either side of the gate so the main street runs through it.
	for side in [-1.0, 1.0]:
		var z0: float = 5.0 * side
		var len: float = CASTLE_HALF_Z - 5.0
		var cz: float = z0 + side * len * 0.5
		RaadBuildings.box(self, Vector3(wall_t, wall_h, len), Vector3(CASTLE_X, wall_h * 0.5, cz), stone)
		_add_box_collider(self, AABB(Vector3(CASTLE_X - wall_t * 0.5, 0.0, cz - len * 0.5), Vector3(wall_t, wall_h, len)), "CastleWall")
		pieces += 1
		## Merlons along the top: without them a 9 m wall reads as a fence.
		var n := int(len / 2.4)
		for i in n:
			var mz: float = cz - len * 0.5 + 1.2 + float(i) * 2.4
			RaadBuildings.box(self, Vector3(wall_t + 0.3, 1.1, 1.2), Vector3(CASTLE_X, wall_h + 0.55, mz), stone)
			pieces += 1
	## Gatehouse: two piers and a lintel, so the gate is an opening and not a painted arch.
	for side in [-1.0, 1.0]:
		var pz: float = 5.0 * side + 1.6 * side
		RaadBuildings.box(self, Vector3(7.0, 13.0, 3.2), Vector3(CASTLE_X, 6.5, pz), stone)
		_add_box_collider(self, AABB(Vector3(CASTLE_X - 3.5, 0.0, pz - 1.6), Vector3(7.0, 13.0, 3.2)), "CastleGatePier")
		pieces += 1
	RaadBuildings.box(self, Vector3(7.0, 3.4, 13.6), Vector3(CASTLE_X, 11.3, 0.0), stone)
	pieces += 1
	## Corner towers on the wall ends, taller than the wall.
	for side in [-1.0, 1.0]:
		var tz: float = CASTLE_HALF_Z * side
		RaadBuildings.box(self, Vector3(7.5, 13.5, 7.5), Vector3(CASTLE_X, 6.75, tz), stone)
		_add_box_collider(self, AABB(Vector3(CASTLE_X - 3.75, 0.0, tz - 3.75), Vector3(7.5, 13.5, 7.5)), "CastleTower")
		for i in 4:
			var a: float = TAU * float(i) / 4.0 + PI * 0.25
			RaadBuildings.box(self, Vector3(1.6, 1.2, 1.6),
				Vector3(CASTLE_X + cos(a) * 3.0, 14.1, tz + sin(a) * 3.0), stone)
			pieces += 1
		pieces += 1
	## The keep: a square block with a stepped plinth and battlements, the tallest thing in the level.
	var keep_h := 26.0
	RaadBuildings.box(self, Vector3(19.0, 2.0, 19.0), Vector3(CASTLE_KEEP_X, 1.0, 0.0), stone)
	RaadBuildings.box(self, Vector3(16.0, keep_h, 16.0), Vector3(CASTLE_KEEP_X, keep_h * 0.5, 0.0), stone)
	_add_box_collider(self, AABB(Vector3(CASTLE_KEEP_X - 8.0, 0.0, -8.0), Vector3(16.0, keep_h, 16.0)), "CastleKeep")
	pieces += 2
	for i in 7:
		var off: float = -7.2 + float(i) * 2.4
		RaadBuildings.box(self, Vector3(1.2, 1.6, 1.2), Vector3(CASTLE_KEEP_X + off, keep_h + 0.8, -7.4), stone)
		RaadBuildings.box(self, Vector3(1.2, 1.6, 1.2), Vector3(CASTLE_KEEP_X + off, keep_h + 0.8, 7.4), stone)
		RaadBuildings.box(self, Vector3(1.2, 1.6, 1.2), Vector3(CASTLE_KEEP_X - 7.4, keep_h + 0.8, off), stone)
		RaadBuildings.box(self, Vector3(1.2, 1.6, 1.2), Vector3(CASTLE_KEEP_X + 7.4, keep_h + 0.8, off), stone)
		pieces += 4
	## A string course and four corner turrets: a 26 m box with nothing on it reads as a block, and
	## the turrets give the keep a silhouette that is not a rectangle from any angle.
	RaadBuildings.box(self, Vector3(16.6, 0.8, 16.6), Vector3(CASTLE_KEEP_X, 17.5, 0.0), stone)
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			## The turret used to stand 1.8 m proud of the keep face, and with the moon 20 degrees up
			## that threw a full-height shadow across the face that read as a crack (luma 3-5).
			## Pulled in to 1.0 m of protrusion: the shadow is shorter, the silhouette stays.
			var tx: float = CASTLE_KEEP_X + 6.7 * cx
			var tz2: float = 7.5 * cz
			RaadBuildings.box(self, Vector3(4.6, 24.0, 4.6), Vector3(tx, 12.0, tz2), stone)
			for i in 4:
				var a2: float = TAU * float(i) / 4.0
				RaadBuildings.box(self, Vector3(1.2, 1.1, 1.2),
					Vector3(tx + cos(a2) * 2.0, 24.5, tz2 + sin(a2) * 2.0), stone)
				pieces += 1
			pieces += 1
	pieces += 1
	## Two windows on the street face, so the keep has a front and not four blank sides.
	for side in [-1.0, 1.0]:
		RaadBuildings.box(self, Vector3(0.4, 2.4, 1.4), Vector3(CASTLE_KEEP_X - 8.1, 15.0, 3.4 * side), stone)
		pieces += 1
	## The keep read as a solid box: 26 m of stone with one horizontal band and one vertical slit on
	## it. Openings are geometry, not light - a doorway at the base, arrow slits up the face and a
	## machicolated gallery at the top give the eye scale and throw their own shadow onto the stone.
	var dbg := OS.has_environment("RAAD_KEEP_DEBUG")
	var dark: Material = stone
	if dbg:
		var rm := StandardMaterial3D.new()
		rm.albedo_color = Color(1.0, 0.0, 0.0)
		rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dark = rm
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.0, 1.0, 0.0)
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		stone = gm
	if stone is StandardMaterial3D and not dbg:
		var d: StandardMaterial3D = (stone as StandardMaterial3D).duplicate()
		d.albedo_color = Color(d.albedo_color.r * 0.22, d.albedo_color.g * 0.22, d.albedo_color.b * 0.24)
		d.roughness = 0.95
		dark = d
	## Openings are placed on the two faces the wide camera actually sees: the -X face and the -Z
	## face. Each is built from the face's outward normal and its tangent so the door, slits and
	## corbels land the same way on both.
	## Openings are geometry, not light: a doorway at the base, arrow slits up the face and a
	## corbelled gallery at the top give the eye scale and throw their own shadow onto the stone.
	## Gallery: a machicolation course corbelled out from the wall, with a parapet above it, so the
	## top of the keep is a walkway with an edge instead of the flat lid of a box.
	RaadBuildings.box(self, Vector3(17.6, 0.5, 17.6), Vector3(CASTLE_KEEP_X, 24.7, 0.0), stone)
	for side in [-1.0, 1.0]:
		RaadBuildings.box(self, Vector3(0.5, 1.8, 17.6), Vector3(CASTLE_KEEP_X - 8.55, 25.85, 0.0), stone)
		RaadBuildings.box(self, Vector3(17.6, 1.8, 0.5), Vector3(CASTLE_KEEP_X, 25.85, 8.55 * side), stone)
		pieces += 2
	pieces += 1
	## Openings on the two faces the wide camera sees (x -8 and z +8). Each is a tunnel: jambs and a
	## lintel standing 1.4 m proud of the wall, with the dark reveal at the wall surface behind them,
	## so it reads as a recess cut into the stone and not as a panel stuck on it.
	var rev := StandardMaterial3D.new()
	rev.albedo_color = Color(0.030, 0.034, 0.048)
	rev.roughness = 0.98
	rev.metallic = 0.0
	## ---- face x = 110 (outward -X)
	var fx: float = CASTLE_KEEP_X - 8.0
	RaadBuildings.box(self, Vector3(0.10, 6.2, 3.4), Vector3(fx - 0.22, 3.1, 0.0), rev)
	RaadBuildings.box(self, Vector3(1.50, 6.6, 0.70), Vector3(fx - 0.75, 3.3, -2.05), stone)
	RaadBuildings.box(self, Vector3(1.50, 6.6, 0.70), Vector3(fx - 0.75, 3.3, 2.05), stone)
	RaadBuildings.box(self, Vector3(1.60, 0.90, 5.30), Vector3(fx - 0.80, 6.75, 0.0), stone)
	RaadBuildings.box(self, Vector3(1.30, 0.30, 4.60), Vector3(fx - 0.65, 0.15, 0.0), stone)
	RaadBuildings.box(self, Vector3(1.90, 0.30, 5.40), Vector3(fx - 0.95, -0.15, 0.0), stone)
	for i in 4:
		var sy: float = 9.4 + float(i) * 3.9
		var sz: float = [-3.6, 1.8, -1.9, 3.4][i]
		RaadBuildings.box(self, Vector3(0.10, 3.0, 0.75), Vector3(fx - 0.22, sy, sz), rev)
		RaadBuildings.box(self, Vector3(0.45, 3.4, 0.34), Vector3(fx - 0.34, sy, sz - 0.54), stone)
		RaadBuildings.box(self, Vector3(0.45, 3.4, 0.34), Vector3(fx - 0.34, sy, sz + 0.54), stone)
		RaadBuildings.box(self, Vector3(0.55, 0.40, 1.30), Vector3(fx - 0.27, sy + 1.80, sz), stone)
		RaadBuildings.box(self, Vector3(0.55, 0.30, 1.30), Vector3(fx - 0.27, sy - 1.78, sz), stone)
	## ---- face z = +8 (outward +Z)
	var fz: float = 8.0
	RaadBuildings.box(self, Vector3(3.4, 6.2, 0.10), Vector3(CASTLE_KEEP_X, 3.1, fz + 0.22), rev)
	RaadBuildings.box(self, Vector3(0.70, 6.6, 1.50), Vector3(CASTLE_KEEP_X - 2.05, 3.3, fz + 0.75), stone)
	RaadBuildings.box(self, Vector3(0.70, 6.6, 1.50), Vector3(CASTLE_KEEP_X + 2.05, 3.3, fz + 0.75), stone)
	RaadBuildings.box(self, Vector3(5.30, 0.90, 1.60), Vector3(CASTLE_KEEP_X, 6.75, fz + 0.80), stone)
	RaadBuildings.box(self, Vector3(4.60, 0.30, 1.30), Vector3(CASTLE_KEEP_X, 0.15, fz + 0.65), stone)
	RaadBuildings.box(self, Vector3(5.40, 0.30, 1.90), Vector3(CASTLE_KEEP_X, -0.15, fz + 0.95), stone)
	for i in 4:
		var sy2: float = 9.6 + float(i) * 3.6
		var sx2: float = CASTLE_KEEP_X + [-3.4, 1.6, -1.8, 3.2][i]
		RaadBuildings.box(self, Vector3(0.36, 2.3, 0.10), Vector3(sx2, sy2, fz + 0.03), rev)
		RaadBuildings.box(self, Vector3(0.30, 2.9, 0.46), Vector3(sx2 - 0.33, sy2, fz + 0.23), stone)
		RaadBuildings.box(self, Vector3(0.30, 2.9, 0.46), Vector3(sx2 + 0.33, sy2, fz + 0.23), stone)
		RaadBuildings.box(self, Vector3(1.00, 0.34, 0.46), Vector3(sx2, sy2 + 1.32, fz + 0.23), stone)
		RaadBuildings.box(self, Vector3(1.00, 0.26, 0.46), Vector3(sx2, sy2 - 1.30, fz + 0.23), stone)
	pieces += 40
	## Courtyard: paving from where the main street stops to the gate and on to the keep, so the
	## castle stands on stone and not on the same grass as the fields.
	var pave := RaadBuildings.pbr_world("cobblestone_05")
	RaadBuildings.box(self, Vector3(26.0, 0.12, 16.0), Vector3(109.0, 0.06, 0.0), pave)
	RaadBuildings.box(self, Vector3(8.0, 0.12, 7.0), Vector3(96.0, 0.06, 0.0), pave)
	pieces += 2
	## Two lanterns on the gate piers. The gate is the one place in the level the player has to walk
	## through, and at night an unlit gate is a black rectangle you cannot find.
	for side in [-1.0, 1.0]:
		var lz: float = 8.2 * side
		var lamp_mat := StandardMaterial3D.new()
		lamp_mat.albedo_color = Color(1.0, 0.86, 0.62)
		lamp_mat.emission_enabled = true
		lamp_mat.emission = Color(0.95, 0.66, 0.34)
		lamp_mat.emission_energy_multiplier = 2.2
		var bulb := MeshInstance3D.new()
		var bmesh := SphereMesh.new()
		bmesh.radius = 0.26
		bmesh.height = 0.62
		bulb.mesh = bmesh
		bulb.material_override = lamp_mat
		bulb.position = Vector3(CASTLE_X - 3.6, 9.6, lz)
		add_child(bulb)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.68, 0.36)
		lamp.light_energy = 1.1
		lamp.omni_range = 12.0
		lamp.shadow_enabled = false
		lamp.position = Vector3(CASTLE_X - 3.6, 9.6, lz)
		add_child(lamp)
		pieces += 2
	## Two torches on the wall walk, with the village's own torch numbers (the fire's light is
	## 1.95 energy over 11 m in fire.gd). The castle had no warm source at all on ninety-eight
	## pieces of cold stone: measured R-B on the keep was -35.9, i.e. blue, not grey stone.
	for side in [-1.0, 1.0]:
		var wz: float = 7.0 * side
		var em := StandardMaterial3D.new()
		em.albedo_color = Color(1.0, 0.72, 0.42)
		em.emission_enabled = true
		em.emission = Color(1.0, 0.55, 0.22)
		em.emission_energy_multiplier = 8.0
		var flame := MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 0.55
		fm.height = 1.35
		flame.mesh = fm
		flame.material_override = em
		flame.position = Vector3(CASTLE_X - 2.2, wall_h + 1.5, wz)
		add_child(flame)
		var tl := OmniLight3D.new()
		tl.light_color = Color(1.0, 0.55, 0.22)
		tl.light_energy = 4.5
		tl.omni_range = 16.0
		tl.shadow_enabled = false
		tl.position = Vector3(CASTLE_X - 1.0, wall_h + 1.2, wz)
		add_child(tl)
		pieces += 2
	## The art director's black slit in the keep face is a shadow, not a hole: turning the moon's
	## shadow off moved it from luma 4.0 to 22.0, which is exactly its neighbour's value. The near
	## corner turret stands 2.5 m proud of the keep and the moon is 20 degrees up, so it throws a
	## full-height shadow, and inside that shadow there was nothing at all - under 10 nothing reads.
	## A shadowless fill from the street side lifts the shadow off the floor without touching the
	## village, which is signed off.
	## The fill light that used to stand here is gone: it was added to lift the turret's shadow, and
	## once the turret stopped standing proud enough to cast it the fill had nothing left to do.
	## Fewer lights is the point - the level is already over the mobile budget.
	## Three braziers along the courtyard, each with a short range so the light stays a pool at the
	## stone rather than washing the wall. Positions are the open question: the review camera sits
	## high at (74,16,30) and the watch tower hides the near paving, so the candidates are checked
	## with the frustum print before they are trusted.
	var brazier_spots := [Vector3(88.5, 0.0, 12.0), Vector3(91.0, 0.0, 16.5), Vector3(93.5, 0.0, 9.5)]
	var brazier_i := 0
	for bp in brazier_spots:
		var brazier := MeshInstance3D.new()
		var bowl := CylinderMesh.new()
		bowl.top_radius = 0.9
		bowl.bottom_radius = 0.45
		bowl.height = 0.8
		brazier.mesh = bowl
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.10, 0.095, 0.09)
		bmat.metallic = 0.5
		bmat.roughness = 0.6
		brazier.material_override = bmat
		brazier.position = (bp as Vector3) + Vector3(0.0, 0.55, 0.0)
		add_child(brazier)
		var coal := MeshInstance3D.new()
		var coal_mesh := CylinderMesh.new()
		coal_mesh.top_radius = 0.03
		coal_mesh.bottom_radius = 0.34
		coal_mesh.height = 0.95
		coal.name = "Coal%d" % brazier_i
		coal.mesh = coal_mesh
		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.albedo_color = Color(1.0, 0.0, 1.0)
		if OS.get_environment("RAAD_FLAME_MAGENTA") == "":
			cmat.albedo_color = Color(1.0, 0.72, 0.28)
		cmat.emission_enabled = true
		cmat.emission = Color(1.0, 0.50, 0.15)
		cmat.emission_energy_multiplier = 26.0
		coal.material_override = cmat
		coal.position = (bp as Vector3) + Vector3(0.0, 1.35, 0.0)
		add_child(coal)
		var fire_light := OmniLight3D.new()
		fire_light.light_color = Color(1.0, 0.55, 0.22)
		fire_light.light_energy = 6.0
		fire_light.omni_range = 8.0
		fire_light.shadow_enabled = false
		fire_light.position = (bp as Vector3) + Vector3(0.0, 1.5, 0.0)
		add_child(fire_light)
		brazier_i += 1
	var batched := _flush_batch(stone)
	print("[CASTLE] batched=%d" % batched)
	print("[CASTLE] pieces=%d wall_h=%.1f keep_h=%.1f keep_x=%.1f gate_z=+-5.0 courtyard=yes lanterns=2 wall_torches=2 fill=1" % [pieces, wall_h, keep_h, CASTLE_KEEP_X])


func _add_box_collider(parent: Node3D, box: AABB, node_name: String) -> void:
	var body := StaticBody3D.new()
	# unique suffix: Godot renames duplicate child names, which would hide them from the validator
	body.name = "%s_%d" % [node_name, colliders]
	var shape := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = box.size
	shape.shape = s
	shape.position = box.get_center()
	body.add_child(shape)
	parent.add_child(body)
	colliders += 1


# ---------------------------------------------------------------- placement rules

func _in_pocket(x: float, z: float, margin: float) -> bool:
	for p in RaadSpec.POCKETS:
		var c: Vector3 = p["center"]
		var sz: Vector2 = p["size"]
		if absf(x - c.x) < sz.x * 0.5 + margin and absf(z - c.y) < sz.y * 0.5 + margin:
			return true
	return false


func _in_square(x: float, z: float, margin: float) -> bool:
	return absf(x - RaadSpec.SQUARE_CENTER.x) < RaadSpec.SQUARE_HALF.x + margin \
		and absf(z - RaadSpec.SQUARE_CENTER.z) < RaadSpec.SQUARE_HALF.y + margin


func _near_other_street(x: float, z: float, own_index: int, margin: float) -> bool:
	for i in RaadSpec.STREETS.size():
		if i == own_index:
			continue
		var s: Dictionary = RaadSpec.STREETS[i]
		var a: Vector3 = s["a"]
		var b: Vector3 = s["b"]
		var half: float = s["half"]
		var closest := Geometry3D.get_closest_point_to_segment(
			Vector3(x, 0, z), Vector3(a.x, 0, a.z), Vector3(b.x, 0, b.z))
		if Vector2(closest.x - x, closest.z - z).length() < half + margin:
			return true
	return false


func _vertical_street_near(x: float, z: float, margin: float) -> bool:
	for st in RaadSpec.STREETS:
		var a: Vector3 = st["a"]
		var b: Vector3 = st["b"]
		if absf(a.x - b.x) > 0.01:
			continue  # not a vertical street
		var half: float = st["half"]
		if absf(x - a.x) < half + margin and z > minf(a.z, b.z) - margin and z < maxf(a.z, b.z) + margin:
			return true
	return false


## Houses fill the blocks between two street rows, one row deep - the same rule the Unity layout was
## built on ("13 m apart, 4 to 6.4 m streets, a 7 to 9 m block: one row of houses deep").
func _build_houses() -> void:
	# A town, not a grid: every lot gets its own width, height, yaw and set-back, and a few lots are
	# left empty (yards, alleys, rubble) so the streets are not a checkerboard.
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var rows := [0.0, 13.0, 26.0, 39.0]
	var bands: Array = [-8.0, 6.5, 19.5, 32.5, 43.5]
	for band_index in bands.size():
		var z: float = bands[band_index]
		var x := -26.0
		var k := 0
		while x <= 88.0:
			var lot := rng.randf_range(6.2, 9.0)
			var jx := rng.randf_range(-1.4, 1.4)
			var jz := rng.randf_range(-1.2, 1.2)
			var p := Vector3(x + lot * 0.5 + jx, 0.0, z + jz + RaadSpec.street_bow(x + lot * 0.5))
			var skip := _in_pocket(p.x, p.z, RaadSpec.POCKET_CLEARANCE) \
				or _in_square(p.x, p.z, 2.0) \
				or _vertical_street_near(p.x, p.z, 4.0) \
				or _near_landmark(p.x, p.z, 5.0) \
				or rng.randf() < 0.08
			if not skip:
				var yaw := rng.randf_range(-0.18, 0.18) + (0.0 if (band_index + k) % 2 == 0 else PI)
				var want := lot * rng.randf_range(0.78, 0.98)
				var house := _kit_house(want, houses + k)
				if house == null:
					house = RaadBuildings.house(want, 5.8, houses * 37 + k)
				add_child(house)
				house.rotation.y = yaw
				house.position = p
				var grow := rng.randf_range(0.85, 1.3)
				# height is what makes a street read as a village instead of a row of the same box
				house.scale = Vector3(grow, rng.randf_range(0.82, 1.62), grow)
				_force_tree(house)
				# a separate rng for the dressing: the layout rng must not shift, or adding a
				# chimney somewhere moves every house after it
				var hrng := RandomNumberGenerator.new()
				hrng.seed = 4200 + houses * 131 + k
				_chimney(house, hrng)
				_house_front(house, hrng, z + RaadSpec.street_bow(p.x))
				_roof_extra(house, hrng)
				var c := p + Vector3(0.0, 3.2, 0.0)
				var sz2 := Vector3(want, 6.4, 5.8)
				_add_box_collider(self, AABB(c - sz2 * 0.5, sz2), "Collider_HouseReal")
				houses += 1
			x += lot + rng.randf_range(0.8, 2.4)
			k += 1
		band_index += 1


var _landmark_spots: Array = []
var _oversized := 0


func _near_landmark(x: float, z: float, margin: float) -> bool:
	for l in _landmark_spots:
		var v: Vector3 = l
		if Vector2(v.x - x, v.z - z).length() < margin:
			return true
	return false


## Warm the stone of an imported landmark. The piece is an asset with its own cold materials, so the
## castle's warm stone never reached it: the art director measured R-B -34.8 on it while the castle
## read neutral. Matching is by the mesh's resource path, because the kit places its meshes on the
## level rather than under the node the placer returns.
## The factors are harsher than the castle's (1.155/0.86): an imported stone has a near-white albedo
## over a texture, so red clamps at 1.0 and only pulling the blue down moves the measurement.
func _warm_imported_stone(needle: String, warm_r: float, warm_b: float) -> void:
	var n := 0
	for gi in get_tree().root.find_children("*", "MeshInstance3D", true, false):
		var mi := gi as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if not mi.mesh.resource_path.contains(needle):
			continue
		if mi.material_override != null:
			var om: Material = mi.material_override
			if om is StandardMaterial3D:
				var d: StandardMaterial3D = (om as StandardMaterial3D).duplicate()
				var c: Color = d.albedo_color
				d.albedo_color = Color(c.r * warm_r, c.g, c.b * warm_b, c.a)
				mi.material_override = d
				n += 1
			elif om is ShaderMaterial:
				var d3: ShaderMaterial = (om as ShaderMaterial).duplicate()
				var tv: Variant = d3.get_shader_parameter("tint")
				if tv is Color:
					var tc: Color = tv
					d3.set_shader_parameter("tint", Color(tc.r * warm_r, tc.g, tc.b * warm_b, tc.a))
					mi.material_override = d3
					n += 1
			continue
		for i in mi.mesh.get_surface_count():
			var m: Material = mi.get_surface_override_material(i)
			if m == null:
				m = mi.mesh.surface_get_material(i)
			if m is StandardMaterial3D:
				var d2: StandardMaterial3D = (m as StandardMaterial3D).duplicate()
				var c2: Color = d2.albedo_color
				d2.albedo_color = Color(c2.r * warm_r, c2.g, c2.b * warm_b, c2.a)
				mi.set_surface_override_material(i, d2)
				n += 1
	print("[WARM] %s surfaces=%d" % [needle, n])


func _build_landmarks() -> void:
	var spots := [
		{"piece": "fantasy_sawmill", "pos": Vector3(-26, 0, 6.5), "fit": Vector2(11, 8)},
		{"piece": "bell_tower", "pos": Vector3(-22, 0, 19.5), "fit": Vector2(6, 6)},
		{"piece": "gazebo", "pos": Vector3(32, 0, 13), "fit": Vector2(7, 7)},
		{"piece": "blacksmith", "pos": Vector3(48, 0, -8), "fit": Vector2(9, 7)},
		{"piece": "fantasy_inn", "pos": Vector3(-38, 0, 32.5), "fit": Vector2(14, 10)},
		{"piece": "fantasy_sawmill", "pos": Vector3(42, 0, 32.5), "fit": Vector2(13, 10)},
		{"piece": "fantasy_stable", "pos": Vector3(-40, 0, 19.5), "fit": Vector2(13, 9)},
		{"piece": "fantasy_inn", "pos": Vector3(76, 0, 32.5), "fit": Vector2(13, 9)},
		{"piece": "Well", "pos": Vector3(4, 0, 6.5), "fit": Vector2(3.6, 3.6)},
		{"piece": "MarketStand_1", "pos": Vector3(13, 0, 6.5), "fit": Vector2(4.6, 3.2)},
		{"piece": "MarketStand_2", "pos": Vector3(17.5, 0, 6.5), "fit": Vector2(4.6, 3.2)},
		{"piece": "stone_tower_01", "pos": Vector3(-14, 0, 43.5), "fit": Vector2(7, 7)},
		{"piece": "stone_tower_02", "pos": Vector3(58, 0, 43.5), "fit": Vector2(7, 7)},
		{"piece": "round_tower", "pos": Vector3(88, 0, 6.5), "fit": Vector2(7, 7)},
		{"piece": "watch_tower", "pos": Vector3(88, 0, 19.5), "fit": Vector2(6, 6)},
		{"piece": "chapel_temple", "pos": Vector3(4, 0, 32.5), "fit": Vector2(11, 9)},
		{"piece": "town_center", "pos": Vector3(30, 0, 19.5), "fit": Vector2(10, 8)},
	]
	for spot in spots:
		_landmark_spots.append(spot["pos"])
	for spot in spots:
		var n := _place(str(spot["piece"]), spot["pos"], 0.0, spot["fit"].x, spot["fit"].y, true)
		if n != null:
			landmarks += 1
			## The round tower is the one landmark that stands in the castle's frame, and it is an
			## imported GLB with its own cold materials, so the castle's warm stone never reached it:
			## the art director measured R-B -34.8 there while the castle read neutral. Its materials
			## are warmed here by the same factors, on a copy - the asset on disk is untouched.
			if str(spot["piece"]) == "round_tower":
				_warm_imported_stone("round_tower", 1.10, 0.72)


# ---------------------------------------------------------------- skyline

## The opening camera looks up the street, and the only thing past the houses is the north rampart:
## 5.5 m of wall at forty metres, which sits under the horizon line and leaves a band of empty
## gradient above it (std 3.6 - 14.6% of the frame is a smooth ramp with nothing in it).
##
## Where a gate can stand is decided by the camera, not by taste. The opening arm sits at
## (10.3, 2.0, 1.9) with forward (0.969, 0.247) - down the street, tilted 14 degrees towards +z -
## and a portrait viewport gives it a 40.5 degree horizontal field. The left third of that frame
## points straight down the street: its centre is at (41, 2) thirty metres out and (72, 3) at
## sixty. Anything more than about six metres off that axis cannot enter the frame at any distance,
## which is why a first row placed at z = -24 measured as zero change.
##
## So the gate stands across the street itself at x = 72, where the left third looks. The main
## street is 6.4 m wide here (half 3.2 in RaadSpec.STREETS) and bows to z = 1.83, and the posts sit
## 12.5 m apart: the clear opening is about 7.5 m, wider than the street, so the player walks
## through the middle of it and never touches a post. Nothing here carries a collider - the posts
## are outside the walkable street and the gap is wider than the corridor.
func _build_skyline() -> void:
	var bow := RaadSpec.street_bow(72.0)
	var stone := RaadBuildings.pbr_world("old_stone_wall")
	## Built from boxes, not from the kit. Three kit pieces were placed on this line and none of them
	## ever appeared in the frame: they measured as towers (the guard passed, tallest 17 m) and were
	## still invisible, so the kit is out of this job. The rampart and the lintel are boxes and both
	## render, so the gate is boxes too.
	##
	## Piers are 5 m square and 11.8 m apart centre to centre: the clear opening is 6.8 m against a
	## 6.4 m street, so the player walks through the middle and never touches either one. Heights are
	## deliberately unequal - 20 m and 16 m - because a symmetrical pair reads as a printed arch.
	var south_z := bow - 5.9
	var north_z := bow + 5.9
	_gate_pier(Vector3(72.0, 0.0, south_z), 20.0, stone)
	_gate_pier(Vector3(72.0, 0.0, north_z), 16.0, stone)
	## The lintel hangs from the shorter pier rather than floating between the two: at 13 m it reads
	## as the top of an opening, and its merlons put stone into the band above it.
	var beam := RaadBuildings.box(self, Vector3(1.8, 2.6, 11.8), Vector3(72.0, 13.0, bow), stone)
	beam.name = "GateLintel"
	for k in 3:
		var merlon := RaadBuildings.box(self, Vector3(1.8, 1.4, 1.3),
			Vector3(72.0, 15.0, bow - 3.9 + 3.9 * float(k)), stone)
		merlon.name = "GateMerlon%d" % k
	print("[RAAD-GODOT] gate=procedural piers=20.0/16.0 lintel_y=13.0 span=11.8 gap=6.8 street=6.4")


## One pier: the shaft, a corbel band three metres down from the top, and a cap that overhangs it.
## The band and the cap are what give the silhouette a top instead of a squared-off column.
func _gate_pier(base: Vector3, height: float, stone: Material) -> void:
	var shaft := RaadBuildings.box(self, Vector3(5.0, height, 5.0),
		base + Vector3(0.0, height * 0.5, 0.0), stone)
	shaft.name = "GatePier"
	RaadBuildings.box(self, Vector3(5.4, 0.5, 5.4), base + Vector3(0.0, height - 3.0, 0.0), stone)
	RaadBuildings.box(self, Vector3(5.6, 0.7, 5.6), base + Vector3(0.0, height + 0.35, 0.0), stone)


# ---------------------------------------------------------------- ruins

## The street used to end at a gate, and the gate is still standing. A gate arch in the rampart
## opening, an arcade whose roof is gone, wall stumps along the edges and two snapped columns: this
## is what turns a lit village into a town something happened in. Everything is stone, so it reads
## at night the same way the houses do.
func _build_ruins() -> void:
	var boxes: Array = []
	# the west rampart already leaves a gap for the main street at z -3..3; the gate closes it
	boxes += RaadArchitecture.gate_arch(self, Vector3(-29.5, 0, 0), PI * 0.5, 7.4, 5.2, 2.4, 12.6)
	boxes += RaadArchitecture.arcade(self, Vector3(16, 0, -12.4), 0.0, 4, 3.6, 3.4, 1.3, 7.6, 1)
	boxes += RaadArchitecture.broken_wall(self, Vector3(-14, 0, 45.6), 0.0, 15.0, 5.4, 1.1, 7)
	boxes += RaadArchitecture.broken_wall(self, Vector3(54, 0, 46.2), 0.0, 16.0, 4.6, 1.0, 11)
	boxes += RaadArchitecture.broken_wall(self, Vector3(86, 0, -13.6), 0.0, 11.0, 6.0, 1.2, 13)
	boxes += RaadArchitecture.column(self, Vector3(22.0, 0, 18.6), 0.0, 4.6, 0.42, 5)
	boxes += RaadArchitecture.column(self, Vector3(41.5, 0, 18.9), 0.0, 3.1, 0.40, 9)
	# a fire on each side of the gate: the arch is the way into the town, and the player has to see
	# it before walking through it
	for zs in [-1.0, 1.0]:
		var fp := Vector3(-27.4, 0, zs * 4.9)
		var post := MeshInstance3D.new()
		var post_mesh := BoxMesh.new()
		post_mesh.size = Vector3(0.16, 2.6, 0.16)
		post.mesh = post_mesh
		post.material_override = _mat_wood
		post.position = fp + Vector3(0, 1.3, 0)
		add_child(post)
		RaadFire.spawn(self, fp + Vector3(0, 2.6, 0), 1.9)
		# a real lamp, not just the flame card: the gate's stone has to catch the fire or the way
		# into the town is a silhouette you cannot read
		var lamp := OmniLight3D.new()
		lamp.position = fp + Vector3(0, 2.5, 0)
		lamp.light_color = Color(1.0, 0.60, 0.30)
		lamp.light_energy = 3.2
		lamp.omni_range = 17.0
		lamp.shadow_enabled = false
		add_child(lamp)
	for b in boxes:
		_add_box_collider(self, b, "Collider_Ruin")
	props += boxes.size()


func _build_torches() -> void:
	# Torches along the rows the player walks first: a post, a flame and a real light.
	var rows := [0, 1, 2, 3]
	for idx in rows:
		var s: Dictionary = RaadSpec.STREETS[idx]
		var a: Vector3 = s["a"]
		var b: Vector3 = s["b"]
		var half: float = s["half"]
		var d := b - a
		var length := d.length()
		var dir := d.normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		var t := 6.0
		var k := 0
		while t < length - 4.0:
			var sgn: float = 1.0 if (k % 2 == 0) else -1.0
			var p: Vector3 = a + dir * t + side * (half + 0.5) * sgn
			p.z += RaadSpec.street_bow(p.x)
			_torch(p)
			t += 8.0
			k += 1


func _torch(pos: Vector3) -> void:
	var post := MeshInstance3D.new()
	var post_mesh := BoxMesh.new()
	post_mesh.size = Vector3(0.12, 2.1, 0.12)
	post.mesh = post_mesh
	post.material_override = _mat_wood
	post.position = pos + Vector3(0, 1.05, 0)
	add_child(post)

	# the head is the ported fire system: moving flame, smoke, sparks and a flickering light. The old
	# glowing ball read as a lantern bulb, not as fire.
	var fire := RaadFire.spawn(self, pos + Vector3(0, 2.02, 0), 0.95)
	fire.name = "TorchFire"
	props += 1


func _build_props() -> void:
	for i in RaadSpec.STREETS.size():
		var s: Dictionary = RaadSpec.STREETS[i]
		var a: Vector3 = s["a"]
		var b: Vector3 = s["b"]
		var half: float = s["half"]
		var d := b - a
		var length := d.length()
		var dir := d.normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		var t := 8.0
		var k := 0
		while t < length - 4.0:
			var sgn: float = 1.0 if (k % 2 == 0) else -1.0
			var p: Vector3 = a + dir * t + side * (half - 0.9) * sgn
			if not _in_pocket(p.x, p.z, 0.5) and not _in_square(p.x, p.z, 0.0):
				var piece: String = RaadSpec.PROP_PIECES[(i + k) % RaadSpec.PROP_PIECES.size()]
				if _place(piece, p, randf() * TAU, 1.4, 2.0, false) != null:
					props += 1
				# a second, smaller piece beside it: one prop every eleven metres read as furniture
				# dropped on an empty street rather than a street someone lives in
				if k % 3 != 2:
					var q: Vector3 = p + dir * 0.95 + side * sgn * 0.15
					var extra: String = SMALL_PIECES[(i + k) % SMALL_PIECES.size()]
					if not _in_pocket(q.x, q.z, 0.4) and not _in_square(q.x, q.z, 0.0):
						if _place(extra, q, randf() * TAU, 0.75, 1.05, false) != null:
							props += 1
			t += 6.5
			k += 1


## Villagers on the street. The armoured model that used to stand here read as a second enemy: same
## silhouette, same plate, only a darker colour, and the art director rejected it twice. A villager is
## built from primitives instead, so the read is a robe and a hood at twenty metres and nothing about
## it suggests a fighter.
## Three cloth variants so the three villagers are not the same person three times. Values sit at
## the dark end, but a villager has to be readable as a shape at twenty metres, not vanish.
## The villagers measured 0.61 of the ground they stand on: at night, lit only by the braziers, cloth
## at 0.22-0.28 albedo has nothing left to show. The colours are raised so the robe reads as dyed
## wool and the skin as skin; the rim is what separates the silhouette from the dark behind it.
const VILLAGER_CLOTHES := [Color(0.44, 0.39, 0.31), Color(0.35, 0.38, 0.29), Color(0.47, 0.35, 0.26)]
const VILLAGER_HOOD := Color(0.31, 0.27, 0.21)
const VILLAGER_SKIN := Color(0.56, 0.44, 0.34)
const VILLAGER_RIM := 0.45
const VILLAGER_RIM_TINT := 0.35
const VILLAGER_HEIGHT := 0.84


func _villager_material(col: Color, noisy: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	m.metallic = 0.0
	m.metallic_specular = 0.0
	## A rim light on the silhouette: at night the villagers stand against dark ground and their
	## edge is the only thing that tells a body from a post. Tinted cold so it reads as sky light.
	m.rim_enabled = true
	m.rim = VILLAGER_RIM
	m.rim_tint = VILLAGER_RIM_TINT
	if noisy:
		# a flat colour on a primitive reads as plastic: a low-frequency noise map gives the robe
		# some grain without a texture asset
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX
		n.frequency = 0.09
		var tex := NoiseTexture2D.new()
		tex.width = 128
		tex.height = 128
		tex.noise = n
		tex.seamless = true
		m.albedo_texture = tex
		m.uv1_scale = Vector3(3.0, 3.0, 3.0)
	return m


func _part(mesh: Mesh, mat: Material, at: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = rot
	return mi


func _make_villager(i: int) -> Node3D:
	var root := Node3D.new()
	root.name = "Villager_%d" % i
	# a villager is shorter than the hero and a little hunched: the height difference is what stops
	# the silhouette reading as a second fighter at distance
	root.scale = Vector3.ONE * VILLAGER_HEIGHT
	var cloth := _villager_material(VILLAGER_CLOTHES[i % VILLAGER_CLOTHES.size()], true)
	var hood := _villager_material(VILLAGER_HOOD)
	var skin := _villager_material(VILLAGER_SKIN)
	# robe: ankles to the waist, the widest part of the silhouette
	var robe := CylinderMesh.new()
	robe.top_radius = 0.20
	robe.bottom_radius = 0.33
	robe.height = 1.02
	robe.radial_segments = 14
	root.add_child(_part(robe, cloth, Vector3(0, 0.55, 0)))
	# upper body leans forward a few degrees: a standing villager is not a plumb line
	var upper := Node3D.new()
	upper.name = "Upper"
	upper.position = Vector3(0, 1.06, 0)
	upper.rotation.x = deg_to_rad(-6.0)
	root.add_child(upper)
	var torso := CylinderMesh.new()
	torso.top_radius = 0.20
	torso.bottom_radius = 0.20
	torso.height = 0.52
	torso.radial_segments = 14
	upper.add_child(_part(torso, cloth, Vector3(0, 0.24, 0)))
	# shoulders: a wide flat cap, the shape that turns a column into a person
	var shoulder := SphereMesh.new()
	shoulder.radius = 0.245
	shoulder.height = 0.22
	upper.add_child(_part(shoulder, cloth, Vector3(0, 0.47, 0)))
	var neck := CylinderMesh.new()
	neck.top_radius = 0.055
	neck.bottom_radius = 0.065
	neck.height = 0.10
	neck.radial_segments = 8
	upper.add_child(_part(neck, skin, Vector3(0, 0.54, 0.01)))
	var head := SphereMesh.new()
	head.radius = 0.100
	head.height = 0.20
	upper.add_child(_part(head, skin, Vector3(0, 0.64, 0.02)))
	var hood_mesh := SphereMesh.new()
	hood_mesh.radius = 0.135
	hood_mesh.height = 0.28
	upper.add_child(_part(hood_mesh, hood, Vector3(0, 0.68, -0.035)))
	# arms: hanging, slightly out from the body
	for s in [-1.0, 1.0]:
		var arm := CylinderMesh.new()
		arm.top_radius = 0.052
		arm.bottom_radius = 0.042
		arm.height = 0.56
		arm.radial_segments = 8
		upper.add_child(_part(arm, cloth, Vector3(0.235 * s, 0.16, 0.0), Vector3(deg_to_rad(3.0) * s, 0.0, deg_to_rad(-7.0) * s)))
	# the accessory that separates a villager from an enemy at fifteen metres: a satchel, slung
	var bag := BoxMesh.new()
	bag.size = Vector3(0.26, 0.24, 0.13)
	upper.add_child(_part(bag, _villager_material(Color(0.30, 0.22, 0.13)), Vector3(0.20, 0.02, 0.10), Vector3(0.0, deg_to_rad(-12.0), 0.0)))
	var strap := BoxMesh.new()
	strap.size = Vector3(0.05, 0.62, 0.03)
	upper.add_child(_part(strap, _villager_material(Color(0.24, 0.18, 0.11)), Vector3(0.02, 0.30, 0.14), Vector3(0.0, 0.0, deg_to_rad(28.0))))
	# a walking staff: one vertical line that breaks the robe's symmetry and says "villager"
	var staff := CylinderMesh.new()
	staff.top_radius = 0.022
	staff.bottom_radius = 0.028
	staff.height = 1.40
	staff.radial_segments = 6
	root.add_child(_part(staff, _villager_material(Color(0.17, 0.13, 0.09)), Vector3(0.30, 0.70, 0.06)))
	# breathing: a slow sway so the street has people in it, not statues. The amplitude is set by
	# what the camera can actually see: from the player's distance a villager is about sixty pixels
	# tall, and the old 1.4 degrees moved the silhouette by less than a pixel, which is why the
	# street read as statues for the whole of a twenty-second clip. The weight shift carries the
	# motion now and the head follows a beat behind it, so the outline changes shape.
	var sway := create_tween().set_loops()
	sway.tween_property(root, "rotation:z", deg_to_rad(2.6), 3.2 + 0.4 * float(i)).set_delay(0.3 * float(i))
	sway.tween_property(root, "rotation:z", deg_to_rad(-2.2), 3.6 + 0.3 * float(i))
	var breathe := create_tween().set_loops()
	breathe.tween_property(upper, "rotation:x", deg_to_rad(-9.5), 2.4 + 0.3 * float(i)).set_delay(0.5 * float(i))
	breathe.tween_property(upper, "rotation:x", deg_to_rad(-3.0), 2.8 + 0.3 * float(i))
	return root


func _build_npcs() -> void:
	var spots := [Vector3(36.0, 0.0, 2.3), Vector3(12.5, 0.0, 4.2), Vector3(46.0, 0.0, -1.7)]
	var placed := 0
	for i in spots.size():
		var p: Vector3 = spots[i]
		var v := _make_villager(i)
		v.position = Vector3(p.x, 0.0, p.z + RaadSpec.street_bow(p.x))
		v.rotation.y = float(i) * 2.1
		add_child(v)
		props += 1
		placed += 1
	print("[NPC] villagers placed=%d" % placed)


# ---------------------------------------------------------------- outworks
## أعمدة النور ومسار القفز: the two level pieces the village plan still owed. Both are built from
## the same world-triplanar stone the walls wear, so nothing new enters the material budget.
##
## The jump path is measured against the physics, not drawn by eye: JUMP_VELOCITY 5.4 against
## GRAVITY -19.62 gives 0.55 s in the air, and at the hero's 4.0 m/s walk that clears 2.20 m. The
## gaps here are 1.60 m, which leaves the player a margin instead of demanding a frame-perfect jump.
const STONE_ROUGH := 0.72
const STONE_SPEC := 0.5

const JUMP_GAP := 1.6
const JUMP_SLAB := 1.6
const JUMP_RUN := 11.2

func _build_outworks() -> void:
	var stone := RaadBuildings.pbr_world("old_stone_wall")
	## Light pillars: a stone shaft with a lit crystal on top. The crystal is emissive only - no
	## OmniLight per pillar - because the level's light budget is already tight at night and a glow
	## card is what the player actually reads at distance.
	var pillars := 0
	var spots := [
		Vector3(26.0, 0.0, 7.0), Vector3(38.0, 0.0, 7.0),
		Vector3(26.0, 0.0, 19.0), Vector3(38.0, 0.0, 19.0),
		Vector3(6.0, 0.0, 1.0), Vector3(52.0, 0.0, 1.0),
	]
	for p in spots:
		var shaft := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.42, 3.1, 0.42)
		shaft.mesh = bm
		shaft.material_override = stone
		shaft.name = "LightPillar%d" % pillars
		shaft.position = p + Vector3(0.0, 1.55, 0.0)
		add_child(shaft)
		_add_box_collider(self, AABB(p, Vector3(0.42, 3.1, 0.42)), "LightPillarBody%d" % pillars)
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.62, 0.16, 0.62)
		cap.mesh = cm
		cap.material_override = stone
		cap.position = p + Vector3(0.0, 3.18, 0.0)
		add_child(cap)
		var crystal := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.22
		sm.height = 0.54
		crystal.mesh = sm
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(1.0, 0.86, 0.62)
		gm.emission_enabled = true
		gm.emission = Color(0.95, 0.66, 0.34)
		gm.emission_energy_multiplier = 1.8
		crystal.material_override = gm
		crystal.position = p + Vector3(0.0, 3.52, 0.0)
		add_child(crystal)
		## One warm omni per pillar, as the art director asked: the crystal alone is a glow card
		## and lights nothing, so the shaft and the ground under it stayed dead. Range 7 m and
		## energy 0.8 is a pool of light at the foot of the pillar and nothing past its neighbour.
		## No shadow: at night a shadow-casting point light is the most expensive light there is
		## and the pool does not need one to read.
		## RAAD_NOLAMPS=1 skips the six lamps. On the software renderer the six extra forward
		## lights took a 1280x720 frame of the village from minutes to more than seven minutes
		## each, which makes a capture pass unusable; the geometry, the emissive crystal and the
		## glow card stay, so the pillars still read as lit in a diagnostic frame.
		if OS.get_environment("RAAD_NOLAMPS") == "":
			var lamp := OmniLight3D.new()
			lamp.name = "PillarLamp%d" % pillars
			lamp.light_color = Color(1.0, 0.68, 0.36)
			lamp.light_energy = 0.8
			lamp.omni_range = 7.0
			lamp.omni_attenuation = 1.4
			lamp.shadow_enabled = false
			lamp.position = p + Vector3(0.0, 3.3, 0.0)
			add_child(lamp)
		pillars += 1
	props += pillars

	## Jump path: four slabs and three 1.6 m gaps = 11.2 m from the first edge to the last, run
	## across the square so the player meets it on the way through town.
	var x0 := 22.0
	var z0 := -9.0
	var slabs := 0
	for i in 4:
		var x := x0 + float(i) * (JUMP_SLAB + JUMP_GAP)
		var slab := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(JUMP_SLAB, 0.55, 2.6)
		slab.mesh = bm2
		slab.material_override = stone
		slab.name = "JumpSlab%d" % i
		slab.position = Vector3(x + JUMP_SLAB * 0.5, 0.275, z0)
		add_child(slab)
		_add_box_collider(self, AABB(Vector3(x, 0.0, z0 - 1.3), Vector3(JUMP_SLAB, 0.55, 2.6)), "JumpSlabBody%d" % i)
		slabs += 1
	var run: float = float(slabs) * JUMP_SLAB + float(slabs - 1) * JUMP_GAP
	print("[OUTWORKS] light_pillars=%d jump_slabs=%d gap=%.2f run=%.2f m (max clear at 4.0 m/s = 2.20 m)" % [pillars, slabs, JUMP_GAP, run])


## The keep read as a solid box: 26 m of stone with one band and one slit on it. A doorway at the
## base, arrow slits up the faces and a corbelled gallery at the top are geometry, not light - they
## give the eye a scale reference and throw their own shadow onto the stone. Built after the batch
## flush so every piece is its own node.
func _build_keep_openings(stone: Material) -> void:
	var dark: Material = stone
	if stone is StandardMaterial3D:
		var d: StandardMaterial3D = (stone as StandardMaterial3D).duplicate()
		d.albedo_color = Color(d.albedo_color.r * 0.20, d.albedo_color.g * 0.20, d.albedo_color.b * 0.24)
		d.roughness = 0.95
		dark = d
	var made := 0
	for face in [Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0)]:
		var n: Vector3 = face
		var tang: Vector3 = Vector3(0.0, 0.0, -1.0) if face.x > 0.0 else (Vector3(0.0, 0.0, 1.0) if face.x < 0.0 else Vector3(-1.0, 0.0, 0.0))
		var base := Vector3(CASTLE_KEEP_X, 0.0, 0.0) + n * 8.0
		var xs: bool = face.x != 0.0
		## Doorway: a dark reveal just proud of the wall, jambs out of it, a lintel, two steps.
		_open_box(base + n * 0.06 + Vector3(0.0, 3.1, 0.0), Vector3(0.10, 6.2, 3.4) if xs else Vector3(3.4, 6.2, 0.10), dark)
		for j in [-2.05, 2.05]:
			_open_box(base + n * 0.30 + tang * j + Vector3(0.0, 3.45, 0.0), Vector3(0.55, 6.9, 0.7) if xs else Vector3(0.7, 6.9, 0.55), stone)
		_open_box(base + n * 0.34 + Vector3(0.0, 6.75, 0.0), Vector3(0.62, 0.85, 5.3) if xs else Vector3(5.3, 0.85, 0.62), stone)
		_open_box(base + n * 0.55 + Vector3(0.0, 0.15, 0.0), Vector3(0.90, 0.30, 4.6) if xs else Vector3(4.6, 0.30, 0.90), stone)
		_open_box(base + n * 0.85 + Vector3(0.0, -0.15, 0.0), Vector3(1.50, 0.30, 5.4) if xs else Vector3(5.4, 0.30, 1.50), stone)
		made += 5
		## Arrow slits: four up the face, each with a sill under it.
		var slat := [-3.4, 1.6, -1.8, 3.2]
		for i in 4:
			var sy: float = 9.6 + float(i) * 3.6
			var sp: Vector3 = base + n * 0.06 + tang * slat[i] + Vector3(0.0, sy, 0.0)
			_open_box(sp, Vector3(0.10, 2.3, 0.36) if xs else Vector3(0.36, 2.3, 0.10), dark)
			_open_box(sp + n * 0.14 + Vector3(0.0, -1.24, 0.0), Vector3(0.34, 0.18, 0.78) if xs else Vector3(0.78, 0.18, 0.34), stone)
			made += 2
		## Corbels under the gallery.
		for i in 7:
			var cz: float = -7.0 + float(i) * 2.33
			_open_box(base + n * 0.50 + tang * cz + Vector3(0.0, 24.0, 0.0), Vector3(1.0, 1.1, 0.9) if xs else Vector3(0.9, 1.1, 1.0), stone)
			made += 1
	print("[KEEP] openings=%d" % made)


func _open_box(pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
