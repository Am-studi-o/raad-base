## Water + vegetation pass.
## The moat ring is a real annulus with a low-roughness surface so the sky and the fire light it;
## the greenery is MultiMesh, thousands of instances in a handful of draw calls, because the target
## device is a Mali-G57 and every blade cannot be a node.
extends Node3D
class_name RaadVegetation

const MOAT_INNER := 30.0
const MOAT_OUTER := 46.0
# the moat sits at ground level: a ring dug below the ground plane is simply hidden by it
const MOAT_Y := 0.02
# the village sits away from the castle: greenery follows the streets, the moat follows the keep
const VILLAGE := Vector2(30.0, 17.0)
## ground cover light layer: the rim light skips it (see _multimesh)
const GROUND_LAYER := 2

var grass_count := 0
var shrub_count := 0
var tree_count := 0
var rock_count := 0
var water := false
var _water_mat: ShaderMaterial
var _t := 0.0


func build() -> Dictionary:
	_build_moat()
	var only := OS.get_environment("RAAD_VEGONLY")
	if only != "brush":
		_scatter_grass()
	if only != "grass":
		_scatter_brush()
	_build_cliffs()
	return {"water": water, "grass": grass_count, "shrubs": shrub_count, "trees": tree_count, "rocks": rock_count}


# ------------------------------------------------------------------ water

func _water_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://assets/shaders/water.gdshader")
	m.set_shader_parameter("waves", load("res://assets/tex/water_waves_atlas.png"))
	m.set_shader_parameter("tile", 5.0)
	m.set_shader_parameter("fps", 11.0)
	return m


func _build_moat() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 96
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p := [
			Vector3(cos(a0) * MOAT_INNER, 0, sin(a0) * MOAT_INNER),
			Vector3(cos(a0) * MOAT_OUTER, 0, sin(a0) * MOAT_OUTER),
			Vector3(cos(a1) * MOAT_OUTER, 0, sin(a1) * MOAT_OUTER),
			Vector3(cos(a1) * MOAT_INNER, 0, sin(a1) * MOAT_INNER),
		]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for tri in [[0, 1, 2], [0, 2, 3]]:
			for k in tri:
				st.set_uv(uvs[k])
				st.add_vertex(p[k])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "MoatWater"
	mi.mesh = st.commit()
	mi.material_override = _water_material()
	mi.position = Vector3(100, MOAT_Y, 100)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	water = true


# ------------------------------------------------------------------ greenery

func _green(shade: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	# at night an unlit dark green reads as black: the field was there all along and nobody could see
	# it. These values are picked so the grass sits a stop above the ground under the same moonlight.
	m.albedo_color = Color(0.17 * shade, 0.27 * shade, 0.11 * shade)
	m.roughness = 0.92
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Foliage cards: the OBJ grass and shrub are textured quads, not solid shapes. Without the alpha
## cutout they draw as green boxes standing in the street.
func _foliage(tex: String, tint: Color, rim: float, emit: float = 0.0, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(tex)
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.42
	m.roughness = 0.95
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = false
	# a blade has no gloss: leaving the default specular on thousands of cards puts a white sheen
	# on the field that reads as paper litter from twenty metres away
	m.metallic_specular = 0.0
	if unshaded:
		# ground cover at night is a tone, not a lighting problem: shaded blades lit only by the
		# ambient term go black, and the rim light turns them white. Unshaded keeps one olive tone
		# at every distance for one draw call and no light cost on the Mali.
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if rim > 0.0:
		# a rim is what separates a tree from a hole in the scene at night: without it the bark
		# falls to pure black and the silhouette reads as a gap
		m.rim_enabled = true
		m.rim = rim
		m.rim_tint = 0.55
	if emit > 0.0:
		m.emission_enabled = true
		m.emission_texture = load(tex)
		m.emission = Color(1.0, 0.92, 0.82)
		m.emission_energy_multiplier = emit
	return m


func _mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var r := load(path)
	return r as Mesh


## Instances are scaled to a real world height, measured from the mesh, so a kit that arrives in
## centimetres and one that arrives in metres both land at the size the field needs.
## Cliffs: the level had no edge. The village and the castle stand on ground that simply stops, so
## from any high angle the world reads as a diorama on a table. These are the village's own
## rock_medium boulders, scaled to 6-13 m and packed along the rim, so the edge of the map is a rock
## face instead of a line where the grass ends. No new asset, no new material family: the same mesh
## the rubble is made of. A collider per cluster stops the player walking off the world.
func _build_cliffs() -> int:
	var boulder := _mesh("res://assets/nature/rock_medium.obj")
	if boulder == null:
		return 0
	var rmat := StandardMaterial3D.new()
	var cliff_lift := 0.50
	if OS.get_environment("RAAD_CLIFF_LIFT") != "":
		cliff_lift = float(OS.get_environment("RAAD_CLIFF_LIFT"))
	## Less saturated as well as darker: the eye reads saturation as proximity, and a blue-grey rim
	## pulled the castle back. The three channels are brought close together so the rim reads as
	## distant rock, not as a lit object behind the hero.
	rmat.albedo_color = Color(minf(0.175 * cliff_lift, 1.0), minf(0.178 * cliff_lift, 1.0), minf(0.190 * cliff_lift, 1.0))
	rmat.roughness = 0.95
	rmat.metallic = 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225
	var spots: Array = []
	## Two staggered rows per rim, so the face has depth and no gap you can see the void through.
	for side in [-1.0, 1.0]:
		var z: float = 20.0 + side * 64.0
		var row := 0
		while row < 2:
			var x := -70.0
			while x < 160.0:
				spots.append(Vector3(x + rng.randf_range(-2.5, 2.5),
					rng.randf_range(-1.0, 1.5) - float(row) * 1.2,
					z + side * float(row) * 4.5 + rng.randf_range(-2.0, 2.0)))
				x += rng.randf_range(7.0, 10.0)
			row += 1
	for side in [-1.0, 1.0]:
		var xx: float = 40.0 + side * 122.0
		var row2 := 0
		while row2 < 2:
			var zz := -46.0
			while zz < 88.0:
				spots.append(Vector3(xx + side * float(row2) * 4.5 + rng.randf_range(-2.0, 2.0),
					rng.randf_range(-1.0, 1.5) - float(row2) * 1.2,
					zz + rng.randf_range(-2.5, 2.5)))
				zz += rng.randf_range(7.0, 10.0)
			row2 += 1
	_multimesh_h(boulder, rmat, spots, 6.0, 13.0, "cliff", GROUND_LAYER)
	## One collider box per cliff mass, at the size the mesh is actually drawn.
	var col := 0
	var src := maxf(0.001, boulder.get_aabb().size.y)
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 20261222
	for p in spots:
		var h := rng2.randf_range(6.0, 13.0)
		var body := StaticBody3D.new()
		body.name = "CliffBody_%d" % col
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(h * 1.1, h, h * 1.1)
		shape.shape = box
		shape.position = p + Vector3(0.0, h * 0.35, 0.0)
		body.add_child(shape)
		add_child(body)
		col += 1
	print("[CLIFFS] rocks=%d colliders=%d scale=6-13m mesh=rock_medium" % [spots.size(), col])
	return spots.size()


func _multimesh_h(mesh: Mesh, mat: Material, spots: Array, h_min: float, h_max: float, label: String = "", layer: int = 1) -> void:
	if mesh == null or spots.is_empty():
		return
	var src := maxf(0.001, mesh.get_aabb().size.y)
	_multimesh(mesh, mat, spots, h_min / src, h_max / src, false, label, layer)


func _multimesh(mesh: Mesh, mat: Material, spots: Array, s_min: float, s_max: float, sway: bool, label: String = "", layer: int = 1) -> void:
	if mesh == null or spots.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = spots.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222
	for i in spots.size():
		var p: Vector3 = spots[i]
		var s := rng.randf_range(s_min, s_max)
		var b := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(b, p))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Veg_%s" % (label if label != "" else "group")
	mmi.multimesh = mm
	mmi.material_override = mat
	# layer 2 is "ground cover": the rim light skips that layer, so grass and brush are lit by the
	# moon and the fill only. The rim is what turns a blade into a white spark at distance.
	mmi.layers = layer
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# a MultiMesh without a custom AABB is culled by its mesh's own bounds, which drops the whole
	# field the moment the origin leaves the frustum: this is why the grass vanished
	var box := AABB(spots[0], Vector3.ZERO)
	for p in spots:
		box = box.expand(p)
	box = box.grow(4.0)
	mmi.custom_aabb = box
	add_child(mmi)


## Every blade in a wide band around the streets, kept off the cobbles.
func _grass_spots(count: int, radius: float) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7717
	var out: Array = []
	var tries := 0
	while out.size() < count and tries < count * 6:
		tries += 1
		var ang := rng.randf_range(0.0, TAU)
		var r := sqrt(rng.randf()) * radius
		var p := Vector3(VILLAGE.x + cos(ang) * r, 0.02, VILLAGE.y + sin(ang) * r)
		# keep the plaza clear, and never inside a building block
		if r < 12.0:
			continue
		# keep the grass out of the streets: the rows are at z = 0, 13, 26, 39 and the main run
		# is the one at z = 0
		var on_street := false
		for row in [0.0, 13.0, 26.0, 39.0]:
			if absf(p.z - (row + RaadSpec.street_bow(p.x))) < 3.4:
				on_street = true
				break
		if on_street:
			continue
		if p.distance_to(Vector3(100, 0.02, 100)) < MOAT_OUTER + 4.0:
			continue
		out.append(p)
	return out


func _scatter_grass() -> void:
	var a := _mesh("res://assets/nature/grass_wild_a.obj")
	var b := _mesh("res://assets/nature/grass_wild_b.obj")
	var mat := _foliage("res://assets/nature/grass_512.png", Color(0.42, 0.50, 0.24), 0.0, 0.0, true)
	print("[VEG] grass_a=%s b=%s aabb_a=%s" % [str(a != null), str(b != null), str(a.get_aabb() if a != null else AABB())])
	var sa := _grass_spots(2600, 74.0)
	var sb := _grass_spots(2600, 74.0)
	# a floor under the blades: unshaded cards still multiply the texture, and a dark texel at a
	# grazing angle came out pure black in the art director's samples. Emission is that floor.
	mat.emission_enabled = true
	mat.emission = Color(0.22, 0.27, 0.12)
	mat.emission_energy_multiplier = 1.0
	_multimesh_h(a, mat, sa, 0.45, 0.85, "grass_a", GROUND_LAYER)
	_multimesh_h(b, mat, sb, 0.40, 0.75, "grass_b", GROUND_LAYER)
	grass_count = sa.size() + sb.size()


func _scatter_brush() -> void:
	var shrub := _mesh("res://assets/nature/shrub_dry_a.obj")
	var shrub2 := _mesh("res://assets/nature/shrub_dry_b.obj")
	var tree := _mesh("res://assets/nature/tree_dead_a.obj")
	# the scatter stones are the cheap mesh: rock_medium is 1280 triangles, and 220 of those alone
	# were a quarter of the whole frame's primitives on a phone
	var rock := _mesh("res://assets/nature/rock_small.obj")
	var boulder := _mesh("res://assets/nature/rock_medium.obj")
	var rubble := _mesh("res://assets/nature/rubble_pile.obj")
	var smat := _foliage("res://assets/nature/shrub_512.png", Color(0.40, 0.48, 0.24), 0.0, 0.0, true)
	# the art director measured whole bushes at (0,0,0) with only the bottom edge green: the brush
	# material had no floor under it, so every dark texel went to pure black. Same floor as the grass.
	smat.emission_enabled = true
	smat.emission = Color(0.24, 0.30, 0.13)
	smat.emission_energy_multiplier = 1.0
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.30, 0.30, 0.32)
	rmat.roughness = 0.95
	# bark, not a flat colour: the dead trees were drawing as pure black cut-outs
	var tmat := _foliage("res://assets/nature/bark_1024.png", Color(0.55, 0.46, 0.36), 0.55, 0.08)
	var ss := _grass_spots(320, 76.0)
	var ss2 := _grass_spots(240, 76.0)
	var rs := _grass_spots(220, 80.0)
	var bs := _grass_spots(10, 26.0)
	var ts := _grass_spots(110, 76.0)
	var rbs := _grass_spots(46, 60.0)
	_multimesh_h(shrub, smat, ss, 0.55, 1.05, "shrub_a", GROUND_LAYER)
	_multimesh_h(shrub2, smat, ss2, 0.45, 0.95, "shrub_b", GROUND_LAYER)
	_multimesh_h(rock, rmat, rs, 0.30, 0.75, "rock", GROUND_LAYER)
	_multimesh_h(rubble, rmat, rbs, 0.45, 0.95, "rubble", GROUND_LAYER)
	# ten hero boulders stay high-poly, close enough to the street that the silhouette matters
	_multimesh_h(boulder, rmat, bs, 0.9, 1.8, "boulder", GROUND_LAYER)
	_multimesh_h(tree, tmat, ts, 4.6, 7.8, "tree")
	shrub_count = ss.size() + ss2.size()
	rock_count = rs.size() + rbs.size()
	tree_count = ts.size()
