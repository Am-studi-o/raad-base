class_name RaadFire
extends Node3D
## Fire that reads as fire: moving flame, smoke, sparks, and a light that flickers.
## GPUParticles3D so it stays cheap on a phone: a flame is 24 particles, smoke 12, sparks 8.
## RaadFireBudget keeps only a handful running, so the cost never stacks up.

static var all: Array = []

var size := 1.0
var light: OmniLight3D
var flames: GPUParticles3D
var smoke: GPUParticles3D
var sparks: GPUParticles3D
var _t := 0.0
var _seed := 0.0

static var _soft: GradientTexture2D


## A soft round puff drawn in code, so a flame particle reads as a lick of fire instead of a square.
static func soft_texture() -> GradientTexture2D:
	if _soft != null:
		return _soft
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_soft = t
	return t


static func spawn(parent: Node3D, pos: Vector3, scale_factor := 1.0) -> RaadFire:
	var f := RaadFire.new()
	f.size = scale_factor
	f.position = pos
	parent.add_child(f)
	f.build()
	all.append(f)
	return f


func build() -> void:
	_seed = randf() * 10.0
	var quad := QuadMesh.new()
	quad.size = Vector2(0.17, 0.17)
	flames = _puffs(78, 0.62, quad, Color(1.0, 0.90, 0.55), Color(0.85, 0.14, 0.03), 0.55, true)
	_taper(flames)
	add_child(flames)

	# the connected flame body: one billboarded card with animated noise, under the sparks
	var card := MeshInstance3D.new()
	var cq := QuadMesh.new()
	cq.size = Vector2(0.85 * size, 1.45 * size)
	card.mesh = cq
	# the shader is a nicety, not a dependency: if the file is not in the build, the card falls back
	# to an additive soft sprite so there is still fire, instead of a white quad and a wall of errors
	var sm: Material = null
	var shader_path := "res://assets/shaders/flame_card.gdshader"
	if ResourceLoader.exists(shader_path):
		var sh := load(shader_path) as Shader
		if sh != null:
			var shm := ShaderMaterial.new()
			shm.shader = sh
			sm = shm
	if sm == null:
		var fb := StandardMaterial3D.new()
		fb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fb.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fb.albedo_texture = soft_texture()
		fb.albedo_color = Color(1.0, 0.62, 0.24, 0.85)
		fb.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		fb.disable_receive_shadows = true
		sm = fb
	card.material_override = sm
	card.position = Vector3(0.0, 0.95 * size, 0.0)
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(card)
	# a second card at 90 degrees: crossed planes read as a body of fire from any angle
	var card2 := MeshInstance3D.new()
	var cq2 := QuadMesh.new()
	cq2.size = Vector2(0.85 * size, 1.45 * size)
	card2.mesh = cq2
	card2.material_override = card.material_override
	card2.position = Vector3(0.0, 0.95 * size, 0.0)
	card2.rotation.y = PI * 0.5
	card2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(card2)

	var smoke_quad := QuadMesh.new()
	smoke_quad.size = Vector2(0.8, 0.8)
	smoke = _puffs(10, 2.4, smoke_quad, Color(0.42, 0.42, 0.45, 0.16), Color(0.20, 0.20, 0.23, 0.0), 1.0, false)
	add_child(smoke)

	var spark_quad := QuadMesh.new()
	spark_quad.size = Vector2(0.045, 0.045)
	sparks = _puffs(26, 1.5, spark_quad, Color(1.0, 0.92, 0.6), Color(1.0, 0.30, 0.04), 2.6, true)
	add_child(sparks)

	var stand := MeshInstance3D.new()
	stand.name = "Brazier"
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.17 * size
	bowl.bottom_radius = 0.09 * size
	bowl.height = 0.22 * size
	bowl.radial_segments = 10
	stand.mesh = bowl
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.16, 0.15, 0.15)
	smat.roughness = 0.9
	smat.metallic = 0.2
	stand.material_override = smat
	stand.position = Vector3(0.0, 0.02 * size, 0.0)
	add_child(stand)

	## The flame cards are additive and unshaded, so they glow on their own. The point light that used
	## to sit here lit the cobbles around the fire, and on a GL Compatibility renderer that pool of
	## light cost more than every flame in the street put together. It stays as a node, switched off,
	## so the flicker code below still runs and the light can be turned back on in one place.
	light = OmniLight3D.new()
	light.name = "FireLight"
	light.light_color = Color(1.0, 0.55, 0.22)
	light.light_energy = 1.95 * size
	light.omni_range = 11.0 * size
	light.shadow_enabled = false
	light.position = Vector3(0, 1.1 * size, 0)
	## Test flag: the pool of light the fire used to throw on the cobbles, for measuring what the
	## ground loses without it. Off by default; RAAD_FIRELIGHT=1 turns it on at a low energy.
	light.visible = OS.get_environment("RAAD_FIRELIGHT") != ""
	if light.visible:
		light.light_energy = 0.55 * size
	add_child(light)


## A flame that keeps its width reads as a ball. Shrink each puff as it ages so the column tapers.
func _taper(p: GPUParticles3D) -> void:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(0.35, 0.72))
	c.add_point(Vector2(1.0, 0.08))
	var tex := CurveTexture.new()
	tex.curve = c
	var pm := p.process_material as ParticleProcessMaterial
	if pm != null:
		pm.scale_curve = tex


static var _puff_mat := {}


func _puffs(amount: int, life: float, mesh: Mesh, start: Color, end: Color, rise: float, additive: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emitting = true

	## One material per blend mode, shared by every fire in the level. Every torch used to build its
	## own copy of this, and on a GL Compatibility renderer each distinct material is a shader state
	## switch in the draw pass - the level was carrying several hundred of them.
	var mat: StandardMaterial3D = _puff_mat.get(additive, null)
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
		mat.albedo_color = Color(1, 1, 1, 0.62 if additive else 0.5)
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = soft_texture()
		mat.disable_receive_shadows = true
		_puff_mat[additive] = mat
	# a PrimitiveMesh carries its material on the mesh itself; surface_set_material on it is a silent
	# no-op that leaves the particle draw pass with a null material
	if mesh is PrimitiveMesh:
		(mesh as PrimitiveMesh).material = mat
	else:
		mesh.surface_set_material(0, mat)
	p.draw_pass_1 = mesh

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.45 * size
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 18.0
	pm.initial_velocity_min = rise * 0.4 * size
	pm.initial_velocity_max = rise * size
	pm.gravity = Vector3(0, 1.0, 0)
	pm.scale_min = 0.5 * size
	pm.scale_max = 0.95 * size
	var ramp := Gradient.new()
	ramp.set_color(0, start)
	ramp.set_color(1, end)
	var tex := GradientTexture1D.new()
	tex.gradient = ramp
	pm.color_ramp = tex
	pm.damping_min = 0.4
	pm.damping_max = 1.2
	p.process_material = pm
	return p


func _process(delta: float) -> void:
	_t += delta
	if light == null:
		return
	var f := 0.78 + 0.16 * sin(_t * 9.3 + _seed) + 0.10 * sin(_t * 21.7 + _seed * 2.0)
	light.light_energy = 1.95 * size * f
	light.omni_range = (10.2 + 1.4 * sin(_t * 5.1 + _seed)) * size


func set_burning(on: bool) -> void:
	for p in [flames, smoke, sparks]:
		if p != null:
			p.emitting = on
			p.visible = on
	if light != null:
		light.visible = on
