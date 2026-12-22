extends Node3D
## The RAAD village, ported into the Cat souls base: the same level the user has been grading,
## standing on the base's own player, camera, combat and touch layer.
##
## The world comes from world/village.gd (streets, houses, props, rampart) and world/vegetation.gd
## (moat water, grass, trees, rocks). Nothing here re-implements a player or a HUD: the base owns
## those, and this script only places them in the village.

const PLAYER_SCENE := preload("res://player/player_charbody3d.tscn")
const ENEMY_SCENE := preload("res://enemy/enemy_base_root_motion.tscn")

var player: Node3D
var village: Node3D
var _summary := {}
var _veg := {}


func _ready() -> void:
	_lighting()
	_build_world()
	_spawn_player()
	_weather_player()
	_spawn_enemies()
	_tidy_gui()
	print("[VILLAGE] %s" % str(_summary))
	print("[VILLAGE] veg=%s" % str(_veg))
	_shot_mode()


# ------------------------------------------------------------------ world

func _lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.03, 0.045, 0.09)
	mat.sky_horizon_color = Color(0.10, 0.11, 0.16)
	mat.ground_bottom_color = Color(0.02, 0.02, 0.03)
	mat.ground_horizon_color = Color(0.07, 0.08, 0.11)
	mat.sun_angle_max = 0.0
	sky.sky_material = mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.32, 0.36)
	env.ambient_light_energy = 0.26
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.86
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 0.82
	env.glow_enabled = true
	env.glow_intensity = 0.15
	env.glow_bloom = 0.02
	env.fog_enabled = true
	env.fog_light_color = Color(0.10, 0.11, 0.15)
	env.fog_density = 0.0040
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.55, 0.62, 0.85)
	moon.light_energy = 0.16
	moon.rotation = Vector3(deg_to_rad(-12.0), deg_to_rad(-40.0), 0.0)
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.shadow_blur = 1.2
	moon.shadow_bias = 0.04
	moon.directional_shadow_max_distance = 80.0
	add_child(moon)

	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.light_color = Color(0.30, 0.42, 0.85)
	fill.light_energy = 0.08
	fill.rotation = Vector3(deg_to_rad(-18.0), deg_to_rad(140.0), 0.0)
	fill.shadow_enabled = false
	add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.name = "Rim"
	rim.light_color = Color(0.66, 0.78, 1.0)
	rim.light_energy = 1.05
	rim.rotation = Vector3(deg_to_rad(-22.0), deg_to_rad(150.0), 0.0)
	rim.shadow_enabled = false
	add_child(rim)


func _build_world() -> void:
	village = RaadVillage.new()
	village.name = "Village"
	add_child(village)
	_summary = village.build()
	var veg: Node3D = load("res://world/vegetation.gd").new()
	veg.name = "Vegetation"
	add_child(veg)
	_veg = veg.build()


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	add_child(player)
	var start := RaadSpec.PLAYER_START
	player.global_position = Vector3(start.x, start.y + 0.3, start.z + RaadSpec.street_bow(start.x))
	player.rotation.y = -PI * 0.5


## The base's placeholder hero is a cartoon character. Until the retargeted hero lands this pulls
## its surfaces toward weathered iron - material overrides only, on the instantiated player, so no
## protected file and nothing that has to be undone when the real model arrives.
func _weather_player() -> void:
	var shader := load("res://world/placeholder_iron.gdshader") as Shader
	var stack: Array = [player]
	var done := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src == null:
				continue
			if src is StandardMaterial3D and (src as StandardMaterial3D).albedo_texture != null:
				var m := ShaderMaterial.new()
				m.shader = shader
				m.set_shader_parameter("albedo_tex", (src as StandardMaterial3D).albedo_texture)
				mi.set_surface_override_material(i, m)
			else:
				var s2 := (src.duplicate() as StandardMaterial3D)
				if s2 != null:
					var c := s2.albedo_color
					var l := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
					s2.albedo_color = Color(l, l, l).lerp(c, 0.2) * 0.55
					s2.roughness = maxf(s2.roughness, 0.85)
					s2.metallic = minf(s2.metallic, 0.2)
					mi.set_surface_override_material(i, s2)
			done += 1
	print("[VILLAGE] player_surfaces_recoloured=%d" % done)
	# one small cold key on the player only: the iron has to catch an edge or he reads as another
	# dark body. Range is short, so it lights him and the cobbles at his feet, nothing else.
	var key := OmniLight3D.new()
	key.name = "PlaceholderKey"
	key.light_color = Color(0.78, 0.86, 1.0)
	key.light_energy = 1.6
	key.omni_range = 3.4
	key.omni_attenuation = 1.4
	key.shadow_enabled = false
	key.position = Vector3(0.0, 2.3, 0.6)
	player.add_child(key)


## The base puts the item slot at the lower left, where the touch stick lives: on a 390x844 phone the
## two overlap. Moved here at runtime, so the base's own UI file stays untouched.
func _tidy_gui() -> void:
	var slot := player.get_node_or_null("GUI/CurrentItem") as Control
	if slot == null:
		return
	var vp := get_viewport().get_visible_rect().size
	slot.anchor_left = 1.0
	slot.anchor_right = 1.0
	slot.anchor_top = 0.0
	slot.anchor_bottom = 0.0
	slot.offset_left = -150.0
	slot.offset_right = -16.0
	slot.offset_top = 96.0
	slot.offset_bottom = 220.0
	print("[VILLAGE] item_slot moved clear of the stick, viewport=%s" % str(vp))


func _spawn_enemies() -> void:
	var group := Node3D.new()
	group.name = "Enemies"
	add_child(group)
	var base := RaadSpec.PLAYER_START
	for i in 3:
		var e := ENEMY_SCENE.instantiate()
		e.name = "Enemy%d" % (i + 1)
		group.add_child(e)
		var a := deg_to_rad(-30.0 + 30.0 * i)
		e.global_position = Vector3(base.x + cos(a) * 4.0, 0.2, base.z + RaadSpec.street_bow(base.x) + sin(a) * 4.0)
		if "default_target" in e:
			e.default_target = player


# ------------------------------------------------------------------ shots

func _arg(flag: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == flag:
			return "1"
		if a.begins_with(flag + "="):
			return a.substr(flag.length() + 1)
	return ""


func _shot_mode() -> void:
	if _arg("--hero") == "" and _arg("--street") == "":
		return
	await get_tree().create_timer(0.6).timeout
	var base := player.global_position
	var cam := Camera3D.new()
	cam.name = "ShotCamera"
	cam.fov = 58.0
	cam.far = 600.0
	add_child(cam)
	if _arg("--hero") != "":
		cam.global_position = base + Vector3(-6.5, 2.6, 0.2)
		cam.look_at(base + Vector3(1.2, 1.1, 0.0), Vector3.UP)
	else:
		cam.global_position = base + Vector3(-6.2, 2.6, -1.6)
		cam.look_at(base + Vector3(6.0, 1.5, 1.6), Vector3.UP)
	cam.current = true
	await get_tree().create_timer(0.5).timeout
	var path := _arg("--shot")
	if path == "":
		path = "user://village.png"
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("[VILLAGE] shot=%s err=%d size=%dx%d" % [path, err, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)
