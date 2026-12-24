extends Node3D
## The RAAD village, ported into the Cat souls base: the same level the user has been grading,
## standing on the base's own player, camera, combat and touch layer.
##
## The world comes from world/village.gd (streets, houses, props, rampart) and world/vegetation.gd
## (moat water, grass, trees, rocks). Nothing here re-implements a player or a HUD: the base owns
## those, and this script only places them in the village.

const PLAYER_SCENE := preload("res://player/player_charbody3d.tscn")
const ENEMY_SCENE := preload("res://enemy/enemy_base_root_motion.tscn")
## The front enemy is scenery until the hero walks up to it, so it does not use the shared
## CombatConfig.DETECT_RANGE (twelve metres): at eight metres that range made it charge on spawn
## and stand on top of the hero before the page had settled. One named value, in one place.
const FRONT_ENEMY_DETECT_RANGE : float = 3.5
## The front enemy is scenery, not an ambush: it never starts closer than this to the hero, so a
## player who opens the page and does nothing is not killed while reading the screen.
const FRONT_ENEMY_MIN_DISTANCE : float = 5.0
const ENEMY_LIGHT := preload("res://enemy/enemy_light.gd")

var player: Node3D
var village: Node3D
var _summary := {}
var _veg := {}
## ?cam=front turns the camera half a turn around the hero so the front of the model, the shield
## face and the sword can be judged from the live build.
var _front_cam := false
var _fps_label: Label = null


func _ready() -> void:
	## ?empty=1 answers one question only: how fast is an empty Godot scene in the same browser
	## that renders this village at about one frame a second? A camera, one plane, one light.
	var boot := _query()
	if boot.contains("empty=1"):
		_empty_scene()
		return
	## Two probes that answer "what is slow": the world without enemies, and the level without the
	## village geometry at all. Same camera, same player, same HUD, so the difference is the cost.
	var skip_world := boot.contains("novillage=1")
	var skip_enemies := boot.contains("noenemies=1")
	_lighting()
	if not skip_world:
		_build_world()
		_fix_materials()
		_shadow_budget()
		_visibility_budget()
	_spawn_player()
	# only the nearest handful of torches burn: a street has a dozen, the GPU pays for four
	var budget := RaadFireBudget.new()
	budget.name = "FireBudget"
	add_child(budget)
	# the hero is the art director's now: the world places him and does not touch his materials
	if not skip_enemies:
		_spawn_enemies()
	_tidy_gui()
	_maybe_fps_meter()
	print("[VILLAGE] %s" % str(_summary))
	print("[VILLAGE] veg=%s" % str(_veg))
	if _arg("--diag") != "":
		_diag_bright()
		get_tree().quit(0)
		return
	if OS.get_environment("RAAD_BENCH") != "":
		_bench()
		return
	get_tree().create_timer(4.0).timeout.connect(func(): _perf_report())
	if OS.has_feature("web"):
		var state_timer := Timer.new()
		state_timer.name = "StateProbe"
		state_timer.wait_time = 0.5
		state_timer.autostart = true
		state_timer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(state_timer)
		state_timer.timeout.connect(_publish_state)
	if OS.has_feature("web"):
		var q := String(JavaScriptBridge.eval("window.location.search", true))
		_front_cam = q.contains("cam=front")
		if q.contains("pause=1"):
			## ?pause=1 freezes the world after the first frames so a test agent can measure the
			## controls against a frame that does not change by itself.
			await get_tree().create_timer(1.5).timeout
			get_tree().paused = true
			print("[VILLAGE] pause=1: world paused")
		if _front_cam:
			var cam := player.find_child("FollowCam", true, false)
			if cam:
				cam.rotation.y += PI
				print("[VILLAGE] cam=front: turned the follow camera around the hero")
	## Diagnosis only: ?nolights=1 turns every point and spot light off, leaving the sun, so a frame
	## rate can be attributed to the lights instead of guessed at.
	if _query().contains("nolights=1"):
		_kill_local_lights()
	## Diagnosis: the moon casts a four-split shadow map, which means the whole village is drawn four
	## more times every frame. On a GL Compatibility renderer that is the most expensive thing in the
	## level and the least visible at night.
	## Category probes: hide one kind of thing at a time and measure, so the cost can be attributed
	## instead of guessed. Nothing is deleted; the nodes are only made invisible.
	for probe in ["nofoliage=1", "noroofs=1", "nowalls=1", "nonight=1", "nograss=1", "notrees=1", "nobrush=1"]:
		if _query().contains(probe):
			_probe_hide(probe.trim_suffix("=1").trim_prefix("no"))
	## ?perf=1 puts the numbers on the screen so the game can be measured on the phone it will be
	## played on. Nothing else changes: no lighting, no geometry, and the overlay is off unless the
	## flag is in the URL.
	if _query().contains("perf=1"):
		_perf_overlay()
	if _query().contains("noshadow=1"):
		for n in find_children("*", "DirectionalLight3D", true, false):
			(n as DirectionalLight3D).shadow_enabled = false
		print("[VILLAGE] noshadow=1: directional shadows off")
	_shot_mode()
	if OS.get_environment("RAAD_PERF") != "":
		_perf_probe()


## A tiny, always-on state line for outside measurement: the hero's health and position and how many
## enemies are in the level, readable as window.__RAAD without any query flag.
func _publish_state() -> void:
	var hp := -1
	var pos := Vector3.ZERO
	if player != null and is_instance_valid(player):
		pos = player.global_position
		var hs = player.get("health_system")
		if hs != null:
			hp = int(hs.get("current_health"))
	var enemies := get_tree().get_nodes_in_group("targets").size()
	var cam3 := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cam_pos := Vector3.ZERO
	var cam_rot := Vector3.ZERO
	if cam3 != null:
		cam_pos = cam3.global_position
		cam_rot = cam3.global_rotation_degrees
	var st := {"hp": hp, "x": snappedf(pos.x, 0.01), "y": snappedf(pos.y, 0.01), "z": snappedf(pos.z, 0.01), "enemies": enemies,
		"cam": {"pos": [snappedf(cam_pos.x, 0.01), snappedf(cam_pos.y, 0.01), snappedf(cam_pos.z, 0.01)],
			"rot": [snappedf(cam_rot.x, 0.01), snappedf(cam_rot.y, 0.01), snappedf(cam_rot.z, 0.01)]}}
	JavaScriptBridge.eval("window.__RAAD=%s" % JSON.stringify(st), true)


## The page's query string, or "" outside the web export.
func _query() -> String:
	if not OS.has_feature("web"):
		return ""
	return String(JavaScriptBridge.eval("window.location.search", true))


## A deliberately empty scene: the baseline that separates "this browser is slow" from "this level
## is heavy". Camera, one plane, one light, nothing else.
func _empty_scene() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.20, 0.25, 0.30)
	var we := WorldEnvironment.new()
	we.name = "EmptyEnv"
	we.environment = env
	add_child(we)
	var cam := Camera3D.new()
	cam.name = "EmptyCam"
	cam.position = Vector3(0.0, 3.0, 8.0)
	add_child(cam)
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	var mi := MeshInstance3D.new()
	mi.name = "EmptyPlane"
	mi.mesh = plane
	add_child(mi)
	var sun := DirectionalLight3D.new()
	sun.name = "EmptySun"
	sun.rotation_degrees = Vector3(-50.0, -30.0, 0.0)
	add_child(sun)
	print("[VILLAGE] empty=1: camera, plane and one light only")


## Turns off every OmniLight3D and SpotLight3D in the level. The sun stays: a scene with no light at
## all measures the shadow pass instead of the light count.
func _kill_local_lights() -> void:
	var off := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is OmniLight3D or n is SpotLight3D:
			var l := n as Light3D
			l.visible = false
			off += 1
	print("[VILLAGE] nolights=1: %d local lights off" % off)


## Distance culling for the static village. The frame cost here is per object, not per triangle:
## four hundred and ninety meshes cost the frame about a millisecond each. A prop that is forty
## metres away at night, behind fog, is not worth one of those milliseconds.
func _visibility_budget() -> void:
	var near := 0
	var far := 0
	var stack: Array = [village]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var g := n as GeometryInstance3D
		if g == null or g is MultiMeshInstance3D:
			continue
		var size := Vector3.ZERO
		var mi := g as MeshInstance3D
		if mi != null and mi.mesh != null:
			size = mi.mesh.get_aabb().size
		var tallest := maxf(size.x, maxf(size.y, size.z))
		if tallest >= 3.0:
			g.visibility_range_end = 80.0
			g.visibility_range_end_margin = 12.0
			far += 1
		else:
			g.visibility_range_end = 38.0
			g.visibility_range_end_margin = 8.0
			near += 1
	print("[VILLAGE] visibility: %d props end at 38 m, %d large objects end at 80 m" % [near, far])


## A big, readable frame readout in the top-left corner: fps, frame time, draw calls, primitives,
## mesh count and the commit the page was built from. Built for a phone screenshot, so the text is
## large, high contrast and ignores touches.
func _perf_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "PerfOverlay"
	layer.layer = 128
	add_child(layer)
	var label := Label.new()
	label.name = "PerfLabel"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 26)
	label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.5))
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.95))
	label.add_theme_constant_override("shadow_offset_x", 3)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.position = Vector2(14.0, 44.0)
	layer.add_child(label)
	var commit := "?"
	if OS.has_feature("web"):
		commit = String(JavaScriptBridge.eval("(window.__COMMIT||'').slice(0,7)", true))
	var meshes := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D or n is MultiMeshInstance3D:
			meshes += 1
	var timer := Timer.new()
	timer.wait_time = 0.25
	timer.autostart = true
	## The readout has to keep ticking while the world is frozen with ?pause=1, otherwise the one
	## frame a frozen test can look at has no numbers on it.
	timer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(timer)
	timer.timeout.connect(func():
		var fps := Performance.get_monitor(Performance.TIME_FPS)
		var ms := 1000.0 / maxf(fps, 0.001)
		label.text = "%d fps   %d ms\ndraws %d   prims %d\nmeshes %d   %s" % [
			int(round(fps)), int(round(ms)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			meshes, commit])


## Hides one category of the level for a measurement. Foliage is the first suspect: grass, bushes and
## billboards are alpha-tested or transparent, and overdraw on a phone GPU is expensive in a way that
## neither draw calls nor triangles show.
func _probe_hide(what: String) -> void:
	var hidden := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Node3D and not (n as Node3D).visible:
			continue
		var nm := String(n.name).to_lower()
		var hit := false
		if what == "grass":
			hit = nm.contains("grass")
		elif what == "trees":
			hit = nm.contains("tree") or nm.contains("trunk") or nm.contains("canopy")
		elif what == "brush":
			hit = nm.contains("brush") or nm.contains("bush") or nm.contains("rock")
		elif what == "foliage":
			hit = nm.contains("veget") or nm.contains("grass") or nm.contains("tree") or nm.contains("bush") or nm.contains("leaf") or nm.contains("foliage")
		elif what == "roofs":
			hit = nm.contains("roof")
		elif what == "walls":
			hit = nm.contains("wall") or nm.contains("house") or nm.contains("stone")
		if hit and n is Node3D:
			(n as Node3D).visible = false
			hidden += 1
			continue
		for c in n.get_children():
			stack.append(c)
	if what == "night":
		var we := get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null and we.environment != null:
			we.environment.fog_enabled = false
			we.environment.glow_enabled = false
			hidden = 1
	print("[VILLAGE] probe %s: %d hidden" % [what, hidden])
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__probe=%s" % JSON.stringify("[VILLAGE] probe %s: %d hidden" % [what, hidden]), true)


# ------------------------------------------------------------------ world

## Sky targets, in linear values: the screen result is measured back from the render after tonemap.
## The art director's approved gradient is (14,18,32) at the top of the frame falling to (55,64,90) at
## the horizon over about 340 pixels; the hero's luma is 49.7, so a horizon at 64 keeps him a
## silhouette against it.
const SKY_TOP := Vector3(0.0060, 0.0080, 0.0200)
const SKY_HORIZON := Vector3(0.0500, 0.0640, 0.1100)
const SKY_SHADER := """
shader_type sky;
uniform vec3 top_col;
uniform vec3 horizon_col;
uniform float horizon_at;

void sky() {
	float y = clamp(EYEDIR.y, -1.0, 1.0);
	float t = clamp((y + horizon_at) / (1.0 + horizon_at), 0.0, 1.0);
	COLOR = mix(horizon_col, top_col, t);
}
"""


func _lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	## The sky is a shader, not a ProceduralSkyMaterial. On the art director's frame the procedural
	## sky came back as exactly (0,0,0) over 99,332 pixels: the value never reached the pixel, which
	## is a drawing problem, not a colour problem. A sky shader writes the gradient directly, so the
	## value that is asked for is the value that lands, and it is measured back out of the render.
	var sky := Sky.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("top_col", SKY_TOP)
	sm.set_shader_parameter("horizon_col", SKY_HORIZON)
	sm.set_shader_parameter("horizon_at", 0.35)
	sky.sky_material = sm
	env.sky = sky
	## The ambient is the whole mood, and it was the reason the level read as an overcast afternoon
	## with a night sky painted on it. It used to be a near-white colour at 0.74 energy: ambient is
	## not a light pass, it is a flat value added to every surface from every direction at once, so
	## stone, timber, cloth and hero all landed on the same brightness and nothing cast anything.
	## A frame lit that way cannot look like a dark fantasy even when the sky is black. Ambient is
	## now a cold 0.10: enough to keep a wall out of pure black, not enough to model anything. The
	## modelling belongs to the moon (one direction, hard shadow) and to the fires (warm, close, and
	## the only bright thing in the street).
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.24, 0.31, 0.48)
	## Tried at 0.16 to open the shadows: the frame median moved 1.3%, the flat 40-70 band did not
	## budge, and the right wall's median fell from 21.3 to 14.0 for nothing. Ambient only lifts
	## shadow, it does not shape anything, so it was never going to fix a flat picture. Back at
	## 0.35 until a lever that actually shapes the light lands. The colour stays: it is what makes
	## the night blue.
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	## 1.80 lifted the whole frame after every light had done its work, which is why dropping the
	## ambient from 0.35 to 0.16 moved the frame median by 1.3%: the exposure was putting back what
	## the lights gave up. At 1.50 the frame darkens by a sixth across the board, the shadow end
	## finally separates from the mid band, and the sky gradient loses nothing that matters at night.
	env.tonemap_exposure = 1.80
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.20
	env.adjustment_saturation = 0.72
	env.glow_enabled = true
	env.glow_intensity = 0.30
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 0.90
	## Depth fog pulled in close: the far end of the street dissolves before its geometry ends, so
	## the village reads as a few metres of lit street inside a much larger dark. It is also the
	## cheapest depth cue there is. Sky is left out of it, or the fog greys the night above the
	## rooftops and the frame goes flat again.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = Color(0.115, 0.132, 0.175)
	env.fog_sky_affect = 0.0
	env.fog_depth_begin = 15.0
	env.fog_depth_end = 70.0
	env.fog_depth_curve = 1.7
	env.fog_density = 0.016
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	var cam0 := get_viewport().get_camera_3d() if is_inside_tree() else null
	print("[SKY] background_mode=%d sky_assigned=%s sky_mat=%s cam_env=%s" % [
		int(env.background_mode), str(env.sky != null),
		(env.sky.sky_material.get_class() if env.sky != null and env.sky.sky_material != null else "none"),
		(str(cam0.environment != null) if cam0 != null else "no-camera")])
	_make_sky_backdrop()

	## One key light for the whole level, raking down the street at about 20 degrees above the
	## horizon: long shadows across the paving, the near faces of the houses in shadow and their
	## far edges catching the cold. That single direction is what the ambient used to take away.
	var moon := DirectionalLight3D.new()
	moon.name = "Moon"
	## Tried warm (0.690, 0.671, 0.746) and reverted. It did move the warm share - from 10.6% to
	## 34.1% - but three times past the target and on the wrong surfaces: the slate roofs lost their
	## blue (R-B went from -51 to -21) and the paving went warm, so the frame became a warm scene
	## under a blue sky instead of warm light against cold shadow. One light that touches everything
	## cannot separate anything; the fires are the tool for that. Back to the cold moon.
	moon.light_color = Color(0.60, 0.68, 0.92)
	moon.light_energy = 1.25
	moon.rotation = Vector3(deg_to_rad(-20.0), deg_to_rad(-40.0), 0.0)
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.shadow_blur = 1.6
	moon.shadow_bias = 0.04
	moon.directional_shadow_max_distance = 90.0
	add_child(moon)

	## Fill and rim used to sit here. On the web the renderer is GL Compatibility: every light is a
	## forward pass on every fragment it touches, and these two were the two most expensive pixels in
	## the level for the least visible difference. Sun and moon carry the scene now, and their energy
	## is raised to keep the same overall level.


func _build_world() -> void:
	village = RaadVillage.new()
	village.name = "Village"
	add_child(village)
	_summary = village.build()
	if OS.get_environment("RAAD_NOVEG") != "":
		return
	var veg: Node3D = load("res://world/vegetation.gd").new()
	veg.name = "Vegetation"
	add_child(veg)
	_lift_plant_materials.call_deferred()
	_darken_ground_materials.call_deferred()
	_clamp_night_materials.call_deferred()
	## After the clamp: the enemy pass sets its own values and must not be flattened by it.
	_dress_enemy_materials.call_deferred()
	_veg = veg.build()


func _spawn_player() -> void:
	player = PLAYER_SCENE.instantiate()
	player.name = "Player"
	add_child(player)
	var start := RaadSpec.PLAYER_START
	## Half a metre down the street, which the spawn probe measures as free. At +2.0 the hero stood
	## inside Collider_MarketStand_1_52 and the physics pushed him out by a different amount every
	## restart, so "the same spawn" was three different points. Free band measured: z 3.80-4.30,
	## blocked 4.80-8.30, free again from 8.80.
	## The camera pulls back 3.6 m along (-0.88, 0, -0.48) from the hero, and at -2.8 the hero stood
	## 1.8 m south of the street crown, which put the camera inside the Inn's footprint: its timber
	## wall filled the left edge of the opening frame a metre from the lens. The spawn now sits on
	## the crown of the street, so the camera lands on open paving instead of inside a house.
	player.global_position = Vector3(start.x, start.y + 0.3, start.z + RaadSpec.street_bow(start.x) - 1.0)
	player.rotation.y = -PI * 0.5
	## The camera opens looking down the street, the way the hero faces. Left at its scene rotation
	## the arm looked across the street at a house five metres away, so the first thing a player did
	## was walk into a wall.
	var arm := player.find_child("FollowCam", true, false)
	if arm is Node3D:
		## Slightly off the street axis and a touch down: dead down the street the first frame was
		## half sky and one building block. This shows the street with houses on both sides.
		(arm as Node3D).rotation.y = -PI * 0.5 - 0.25
		(arm as Node3D).rotation.x = -0.10
	_dress_hero()
	if OS.get_environment("RAAD_SPAWNPROBE") != "":
		_spawn_probe(start)
	if OS.get_environment("RAAD_PROPPROBE") != "":
		_prop_probe()


## A frame counter for whoever is measuring on a real phone: on only when the page asks for it with
## `?fps=1` (web) or `--fps` (desktop), so the build everyone else loads carries no extra HUD.
func _maybe_fps_meter() -> void:
	var want := _arg("--fps") != "" or _query().contains("fps=1")
	if not want:
		return
	var layer := CanvasLayer.new()
	layer.name = "FpsMeterLayer"
	layer.layer = 128
	var label := Label.new()
	label.name = "FpsMeter"
	label.text = "-- fps"
	label.position = Vector2(10, 6)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(0.65, 1.0, 0.65))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 4)
	layer.add_child(label)
	add_child(layer)
	_fps_label = label


func _process(_delta: float) -> void:
	_keep_sky_backdrop()
	if _fps_label == null:
		return
	_fps_label.text = "%d fps · %d ms" % [Engine.get_frames_per_second(), int(1000.0 / maxf(Engine.get_frames_per_second(), 1.0))]


## Development only: name what fills the gate frame. Rays through the pixels the review looked at,
## plus every mesh whose world AABB the ray passes, so a flat panel in the opening can be identified
## instead of guessed at.
func _gate_probe(cam: Camera3D) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	for pt in [Vector2(200, 400), Vector2(200, 300), Vector2(120, 700), Vector2(150, 640), Vector2(60, 200)]:
		var origin := cam.project_ray_origin(pt)
		var dir := cam.project_ray_normal(pt)
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 80.0, 1)
		var hit := space.intersect_ray(q)
		var who := "none"
		var where := Vector3.ZERO
		if not hit.is_empty():
			who = str(hit.collider.name)
			where = hit.position
		print("[GATEPROBE] ray %s hit=%s at %s d=%.2f" % [str(pt), who, str(where), origin.distance_to(where)])


## Development only: which props stand next to the spawn and how far the camera sits from them, so a
## piece that fills the opening frame can be named instead of guessed.
func _prop_probe() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var cam := get_viewport().get_camera_3d()
	var cam_pos: Vector3 = player.global_position
	if cam != null:
		cam_pos = cam.global_position
	print("[PROPPROBE] hero=%s cam=%s" % [str(player.global_position), str(cam_pos)])
	var near: Array = []
	for n in get_tree().root.find_children("*", "VisualInstance3D", true, false):
		var vi := n as VisualInstance3D
		var gb: AABB = vi.global_transform * vi.get_aabb()
		var dd := _aabb_point_distance(gb, cam_pos)
		if dd < 4.0:
			near.append([dd, str(vi.name)])
	near.sort()
	for row in near.slice(0, 12):
		print("[NEARPROBE] d_cam=%.2f %s" % [float(row[0]), str(row[1])])

	# what actually occupies the edges of the opening frame: a ray through the left strip and the
	# middle names the surface instead of leaving it to a guess from the picture
	if cam != null:
		var space := get_world_3d().direct_space_state
		for pt in [Vector2(8, 400), Vector2(30, 620), Vector2(195, 420), Vector2(360, 300)]:
			var origin := cam.project_ray_origin(pt)
			var dir := cam.project_ray_normal(pt)
			var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * 60.0, 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				print("[RAYPROBE] %s no hit" % str(pt))
			else:
				print("[RAYPROBE] %s hit=%s at %s d=%.2f" % [str(pt), str(hit.collider.name), str(hit.position), origin.distance_to(hit.position)])
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		if str(n.name) == "Inn" or str(n.name) == "MarketStand_1":
			var vis := n as VisualInstance3D
			if vis != null:
				var gb: AABB = vis.global_transform * vis.get_aabb()
				print("[AABBPROBE] %s pos=%s size=%s" % [str(n.name), str(gb.position), str(gb.size)])
	for n in get_tree().root.find_children("*", "Node3D", true, false):
		var n3 := n as Node3D
		if n3 == player or player.is_ancestor_of(n3):
			continue
		var d: float = n3.global_position.distance_to(player.global_position)
		var dc: float = n3.global_position.distance_to(cam_pos)
		if n3 is VisualInstance3D:
			var box: AABB = (n3 as VisualInstance3D).get_aabb()
			var gt := n3.global_transform
			dc = _aabb_point_distance(gt * box, cam_pos)
			d = _aabb_point_distance(gt * box, player.global_position)
		if d < 6.0 or dc < 4.0:
			var par := ""
			if n3.get_parent() != null:
				par = str(n3.get_parent().name)
			print("[PROPPROBE] %s parent=%s d_hero=%.2f d_cam=%.2f at %s" % [n3.name, par, d, dc, str(n3.global_position)])


## Distance from a point to a transformed box: the nearest surface, which is what fills the frame.
func _aabb_point_distance(box: AABB, p: Vector3) -> float:
	var c := box.get_center()
	var h := box.size * 0.5
	var q := Vector3(
		clampf(p.x, c.x - h.x, c.x + h.x),
		clampf(p.y, c.y - h.y, c.y + h.y),
		clampf(p.z, c.z - h.z, c.z + h.z))
	return q.distance_to(p)


## Development only: which spots along the street are free for the hero's capsule. Prints one line
## per candidate so the spawn can be a measured point instead of a guess.
func _spawn_probe(start: Vector3) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.7
	for i in 22:
		var z: float = start.z + RaadSpec.street_bow(start.x) + 0.5 - float(i) * 0.5
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis(), Vector3(start.x, start.y + 0.95, z))
		q.collision_mask = 1
		var hits := space.intersect_shape(q, 8)
		var names: Array = []
		for h in hits:
			names.append(str(h.collider.name))
		print("[SPAWNPROBE] z=%.2f free=%s hits=%s" % [z, str(hits.is_empty()), str(names)])


## Small props do not need to cast a shadow at night: their shadow is a few pixels of an already
## dark street, and every caster is a second draw call for its surfaces. This keeps the one shadow
## that matters (the hero and the buildings) and drops the rest.
func _shadow_budget() -> void:
	var off := 0
	var stack: Array = [village]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var g := n as GeometryInstance3D
		if g == null:
			continue
		var mi := n as MeshInstance3D
		var mmi := n as MultiMeshInstance3D
		var mesh: Mesh = null
		if mmi != null and mmi.multimesh != null:
			mesh = mmi.multimesh.mesh
		elif mi != null:
			mesh = mi.mesh
		if mesh == null:
			continue
		var size := mesh.get_aabb().size
		var tallest := maxf(size.x, maxf(size.y, size.z))
		if mmi != null:
			# a multimesh is one draw either way; it only needs to stop casting if it is small
			tallest = maxf(size.x, size.z) * 1.0
		if tallest < 1.6 and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			off += 1
	print("[VILLAGE] shadow casters dropped=%d" % off)


## The kit houses ship with flat vertex colours and no textures at all: "Beige" is a cream
## (0.62, 0.60, 0.47) and "RoofTiles_Red" a terracotta. That is why the village reads as a toy set
## of painted blocks whatever the lighting does. Each kit material is mapped onto a Poly Haven PBR
## set that is already in assets/tex (CC0) and sampled world-triplanar, so the walls get stone
## coursing, the timber gets grain and the roofs get slate - without touching the kit's geometry,
## its UVs or its files.
const KIT_TEX := {
	## walls and towers: coursed stone, the material the whole village is built of
	"beige": "old_stone_wall",
	"plaster": "old_stone_wall",
	"walls": "old_stone_wall",
	"white": "old_stone_wall",
	"lightyellow": "old_stone_wall",
	"stone": "old_stone_wall",
	"stone_dark": "old_stone_wall",
	"stone_light": "old_stone_wall",
	"grey": "old_stone_wall",
	"darkgrey": "old_stone_wall",
	"tower": "old_stone_wall",
	"tower_dark": "old_stone_wall",
	## timber
	"wood": "wood_planks_dirt",
	"wood_light": "wood_planks_dirt",
	"wood_side": "wood_planks_dirt",
	"darkwood": "wood_planks_dirt",
	"brown": "wood_planks_dirt",
	## roofs: the kit paints them terracotta ("Main", "BrickRed", "RoofTiles_Red"), which is the
	## single warmest mass in the frame. They become dark slate.
	"rooftiles": "cobblestone_05",
	"rooftiles_red": "cobblestone_05",
	"main": "cobblestone_05",
	"brickred": "cobblestone_05",
}
## Roofs get a tighter sample than walls: a slate is a hand's width, a wall course is a forearm.
const KIT_ROOF_SCALE := 1.7

## Two material passes over the village, aimed by name and by what the material is:
## 1. A prop whose material has no texture and a bright albedo is a placeholder: under moonlight it
##    reads as paper litter on the ground. Those get pulled down to a night value.
## 2. Every tree gets a rim, near or far, so the ones beyond the light do not read as black holes.
func _fix_materials() -> void:
	var stack: Array = [self]
	## One adjusted material per source material, not one per surface. This pass used to duplicate
	## every material of every mesh in the village, so two hundred boxes built from the same wall
	## material became two hundred different materials: in GL Compatibility that is two hundred
	## shader states to switch between every frame, and it cost more than the geometry did.
	var cache := {}
	var plain: StandardMaterial3D = null
	var pale := 0
	var trees := 0
	var blank := 0
	var blue := 0
	var stoned := 0
	var kit := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n.is_queued_for_deletion():
			continue
		var nm := String(n.name).to_lower()
		if nm.contains("flame") or nm.contains("fire") or nm.contains("glow") or nm.contains("torch") or nm.contains("lantern"):
			continue
		var is_tree := nm.contains("tree")
		var is_water := nm.contains("water")
		var mi := n as MeshInstance3D
		## Most of the village is batched into MultiMeshes before this pass runs (five draw calls
		## instead of eight hundred), and a batched node is a MultiMeshInstance3D carrying ONE
		## material override for all of its instances. It has no per-surface override at all, so the
		## pass used to skip it entirely: the cream plaster, the salmon tiles and the timber on the
		## batched houses came through untouched, which is why the village kept its sunny palette
		## under a black sky. Same tone rule, one material for the whole batch.
		var mmi := n as MultiMeshInstance3D
		if mmi != null:
			var src_mm := mmi.material_override as StandardMaterial3D
			if src_mm == null:
				continue
			var key_mm := "mm%d" % src_mm.get_instance_id()
			var dm: StandardMaterial3D = cache.get(key_mm)
			if dm == null:
				dm = src_mm.duplicate() as StandardMaterial3D
				if dm == null or dm.emission_enabled:
					continue
				if dm.albedo_texture != null and not is_water and not is_tree:
					dm.albedo_color = dm.albedo_color * Color(0.50, 0.53, 0.58)
					dm.roughness = maxf(dm.roughness, 0.92)
					stoned += 1
				cache[key_mm] = dm
			mmi.material_override = dm
			continue
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as StandardMaterial3D
			if m == null:
				# a surface with no material makes the renderer ask for instance shader parameters
				# on a null material, once per frame, for ever: that was 1200+ console errors a run
				if mi.get_surface_override_material(i) == null:
					if plain == null:
						plain = StandardMaterial3D.new()
						plain.albedo_color = Color(0.34, 0.32, 0.29)
						plain.roughness = 0.95
						plain.metallic = 0.0
					mi.set_surface_override_material(i, plain)
					blank += 1
				continue
			var kit_name := String(m.resource_name).to_lower()
			var kit_id: String = KIT_TEX.get(kit_name, "")
			if kit_id != "":
				var km := RaadBuildings.pbr_world(kit_id).duplicate() as StandardMaterial3D
				if km != null:
					if kit_id == "cobblestone_05":
						## A slate, not a terracotta: tighter sample, and dark enough that the roof
						## reads as a silhouette with a few cold highlights instead of a warm mass.
						km.uv1_scale = Vector3(KIT_ROOF_SCALE, KIT_ROOF_SCALE, KIT_ROOF_SCALE)
						km.albedo_color = km.albedo_color * Color(0.34, 0.36, 0.42)
					elif kit_name == "beige" or kit_name == "plaster" or kit_name == "lightyellow":
						km.albedo_color = km.albedo_color * Color(0.72, 0.74, 0.78)
					km.roughness = 1.0
					km.metallic = 0.0
					mi.set_surface_override_material(i, km)
					kit += 1
					continue
			var key := "%d|%s" % [m.get_instance_id(), "t" if is_tree else "-"]
			var d: StandardMaterial3D = cache.get(key)
			if d == null:
				d = m.duplicate() as StandardMaterial3D
				if d == null:
					continue
				if d.emission_enabled:
					continue
				var l := d.albedo_color.r * 0.299 + d.albedo_color.g * 0.587 + d.albedo_color.b * 0.114
				if d.albedo_texture == null and l > 0.42:
					d.albedo_color = d.albedo_color * 0.32
					d.roughness = maxf(d.roughness, 0.9)
					pale += 1
				## Blue with no texture is a placeholder, not a colour choice: the village walls and
				## cliffs read as flat blue blocks in the first minute of play. They take the same
				## weathered stone as the street. Water keeps its own colour, or the river becomes
				## a paved road.
				if d.albedo_texture == null and d.albedo_color.b > d.albedo_color.r + 0.02 and not is_water:
					d.albedo_color = Color(0.34, 0.32, 0.29)
					d.roughness = maxf(d.roughness, 0.95)
					d.metallic = 0.0
					blue += 1
				## A textured surface is the one case the pass above cannot see: its albedo is white
				## and the colour lives in the texture, so cream plaster and salmon tiles came through
				## untouched. Every textured stone/wood/plaster surface is multiplied by a cold, dark
				## factor: plaster reads as weathered grey stone, tiles as dark slate, and the frame
				## leaves the warm half of the palette to the fires.
				if d.albedo_texture != null and not is_water and not is_tree:
					d.albedo_color = d.albedo_color * Color(0.50, 0.53, 0.58)
					d.roughness = maxf(d.roughness, 0.92)
					stoned += 1
				if is_tree:
					d.rim_enabled = true
					d.rim = 0.85
					d.rim_tint = 0.5
					trees += 1
				cache[key] = d
			mi.set_surface_override_material(i, d)
	print("[VILLAGE] pale_surfaces_darkened=%d tree_surfaces_rimmed=%d blank_surfaces_filled=%d blue_placeholders_stoned=%d textured_surfaces_cooled=%d kit_surfaces_textured=%d" % [pale, trees, blank, blue, stoned, kit])


## The base's placeholder hero is a cartoon character. Until the retargeted hero lands this pulls
## its surfaces toward weathered iron - material overrides only, on the instantiated player, so no
## protected file and nothing that has to be undone when the real model arrives.
## Raad, as the world can dress him without touching the base's player scene: the knight mesh
## that scene ships with is a hooded figure in a pale rose cloak - the rose is what read as a
## purple dress in every frame, and it is the single loudest wrong thing on the hero. Per surface,
## on the atlas the mesh already carries:
##   cloth -> the torn cloak and the hood in dark navy (the user's own description of Raad)
##   metal -> weathered iron, darker and rougher than the pack's polished steel
##   skin  -> the hood (this model carries no head under it) and the hands, both dark
## Everything here is a material override on the instantiated player, so the base file stays intact.
const HERO_TINT := {
	## Dark leather, not the pale lavender the mesh shipped with. Down from 0.13 with the surface
	## pass below: the cloak is the darkest mass in a Dark-Souls frame, not the brightest, and a
	## flat 0.13 measured p50 60.9 against a target of ~39.
	"knight_cloth": Color(0.085, 0.072, 0.066),
	## Dark steel. At 0.52 the metal surfaces measured 195+ and read as flat white patches.
	"knight_metal": Color(0.30, 0.31, 0.34),
	## The pale surface is the hood itself, not skin: the model has no head under it. Tinted dark
	## it reads as a dark cowl, which is the closest this mesh gets to a face at gameplay distance.
	"knight_skin": Color(0.16, 0.15, 0.14),
}


## The hero's cloth and plate had no surface at all: the imported material carried the colour
## map and nothing else, so at gameplay distance the cloak was one flat tone (std 23.3 against
## 37.4 for the wall behind it). Both maps are derived from the atlas itself, so they sit in the
## same UV space as the colour map and the shading lines up with the painted folds - the cheapest
## surface this mesh can get, and no new artwork to keep in sync.
const HERO_SURFACE := {
	"normal": "res://assets/characters/knight_manny_detail_normal.png",
	"rough": "res://assets/characters/knight_manny_detail_rough.png",
}
## Switched off: the map derived from the atlas read as speckle and smeared vertical streaks at
## gameplay distance, not as weave - the pale dots read as dirt on the shoulder and collar, and
## softening the relief only made dirty cloth instead of clean cloth. The roughness map stays and
## carries the variation on its own; raising this number brings the relief back.
const HERO_NORMAL_SCALE := 0.0


## The shield ships with a colour map, a normal map and an ORM map, and the imported material only
## carried the colour: a flat disc with no surface, and the brightest thing in a night frame. The
## three maps go back on, and the albedo comes down thirty per cent so it stops catching the eye.
const SHIELD_TEX := {
	"albedo": "res://assets/weapons/RAAD_KiteShield_LOD1__tex_kite-shield_lod1_color.png",
	"normal": "res://assets/weapons/RAAD_KiteShield_LOD1__tex_kite-shield_lod1_normal.png",
	"orm": "res://assets/weapons/RAAD_KiteShield_LOD1__tex_kite-shield_lod1_orm.png",
}
## The face was the darkest thing on the character: the ORM map drives a high metalness, and with no
## reflection probe a metal surface in a moonlit street returns almost nothing. Metalness is forced
## off, the albedo comes up, and a rim term catches the moon along the shield's edge.
const SHIELD_ALBEDO := Color(0.95, 0.94, 0.92)


func _shield_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var albedo := load(SHIELD_TEX["albedo"]) as Texture2D
	var nrm := load(SHIELD_TEX["normal"]) as Texture2D
	var orm := load(SHIELD_TEX["orm"]) as Texture2D
	m.albedo_texture = albedo
	m.albedo_color = SHIELD_ALBEDO
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.0
	if orm != null and "orm_texture" in m:
		m.set("orm_texture", orm)
	else:
		m.roughness = 0.62
		m.metallic = 0.35
	m.metallic = 0.0
	m.metallic_specular = 0.45
	m.roughness = 0.42
	m.rim_enabled = true
	m.rim = 0.65
	m.rim_tint = 0.35
	return m


func _dress_hero() -> void:
	var hero_normal := load(HERO_SURFACE["normal"]) as Texture2D
	var hero_rough := load(HERO_SURFACE["rough"]) as Texture2D
	var stack: Array = [player]
	var done := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var is_shield := str(mi.name).to_lower().contains("shield") or str(mi.mesh.resource_path).contains("KiteShield")
		for i in mi.mesh.get_surface_count():
			if is_shield:
				mi.set_surface_override_material(i, _shield_material())
				done += 1
				continue
			var src := mi.get_active_material(i) as StandardMaterial3D
			if src == null:
				continue
			var key := String(src.resource_name).to_lower()
			if not HERO_TINT.has(key):
				continue
			var m := src.duplicate() as StandardMaterial3D
			if m == null:
				continue
			m.albedo_color = m.albedo_color * (HERO_TINT[key] as Color)
			m.roughness = maxf(m.roughness, 0.85)
			# Cloth and plate only: the skin surface is the hood and the hands, and relief there
			# reads as noise. The roughness map multiplies the base value, so the base stays high
			# and the map carries the variation (0.52-0.84 effective) instead of a flat 0.85.
			if key == "knight_cloth" or key == "knight_metal":
				if hero_normal != null and HERO_NORMAL_SCALE > 0.0:
					m.normal_enabled = true
					m.normal_texture = hero_normal
					m.normal_scale = HERO_NORMAL_SCALE
				if hero_rough != null:
					m.roughness = 0.95
					m.roughness_texture = hero_rough
					m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			# Metal without a reflection probe renders black: the same lesson the shield taught. The
			# hero's plates are lit by their albedo and the moon, not by a metal response, so the
			# metal response is switched off and the approved tints stay exactly as they are.
			m.metallic = 0.0
			mi.set_surface_override_material(i, m)
			done += 1
	print("[HERO] surfaces_dressed=%d" % done)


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
	## The hero's key light is the camera-relative one in ui/hero_light.gd. This second, static omni
	## on his chest was a duplicate cost: two lights doing the same job on the same pixels.


## The base puts the item slot at the lower left, where the touch stick lives: on a 390x844 phone the
## two overlap. Moved here at runtime, so the base's own UI file stays untouched.
func _tidy_gui() -> void:
	var slot := player.get_node_or_null("GUI/CurrentItem") as Control
	if slot == null:
		return
	var vp := get_viewport().get_visible_rect().size
	# same button scale the base's touch controls use, so the HUD and the buttons agree
	var s: float = clampf(minf(vp.x, vp.y) / 420.0, 0.85, 1.6)
	# the safe area, not a fixed offset: on a notched phone the top inset is real
	var top_inset := 0.0
	if DisplayServer.get_name() != "headless":
		var sa := DisplayServer.get_display_safe_area()
		var win := DisplayServer.window_get_size()
		if win.y > 0 and sa.size.y > 0:
			top_inset = float(sa.position.y) * (vp.y / float(win.y))
	var top := top_inset + 12.0
	## Directly under the health bar itself, measured from the bar's own rect. Scanning every
	## Control in the top band picked up a container and dropped the slot 125 px down the screen,
	## where it read as a box floating over a roof rather than as part of the HUD.
	var bar_bottom := 0.0
	var gui := player.get_node_or_null("GUI")
	if gui != null:
		for c in gui.find_children("*", "Control", true, false):
			if c is HudHealth and (c as Control).visible:
				bar_bottom = maxf(bar_bottom, (c as Control).get_global_rect().end.y)
	top = maxf(top, bar_bottom + 8.0)
	## 60, not 96: the potion is a corner read-out, not a tile. The 96 box ate the top-left corner
	## of the play area and left the gold frame floating inside it.
	var box: float = 60.0 * s
	slot.anchor_left = 0.0
	slot.anchor_right = 0.0
	slot.anchor_top = 0.0
	slot.anchor_bottom = 0.0
	## 14, not 16: the health bar starts at 14, and a 2 px step is the kind of thing you see
	## immediately once the two sit on top of each other.
	slot.offset_left = 14.0
	slot.offset_right = 14.0 + box
	slot.offset_top = top
	slot.offset_bottom = top + box
	print("[VILLAGE] item_slot rect=%s viewport=%s scale=%.2f hud_top=%.1f" % [str(slot.get_global_rect()), str(vp), s, top])
	if OS.get_environment("RAAD_GUIDIAG") != "":
		var g := player.get_node_or_null("GUI")
		if g != null:
			_dump_gui(g, "")


func _dump_gui(n: Node, ind: String) -> void:
	for c in n.get_children():
		if c is Control:
			print("[GUI] %s%s rect=%s vis=%s" % [ind, c.name, str((c as Control).get_global_rect()), str((c as Control).visible)])
			_dump_gui(c, ind + "  ")


## The bottom edge of everything already sitting in the top-left of the HUD: the health bar and its
## frame. The item slot sits under that, so it clears the HUD at any aspect ratio instead of at the
## one resolution a fixed offset was tuned for.
func _hud_top(vp: Vector2, slot: Control) -> float:
	var g := player.get_node_or_null("GUI")
	if g == null:
		return 0.0
	var bottom := 0.0
	var stack: Array = [g]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var ctl := n as Control
		if ctl == null or ctl == slot or not ctl.visible:
			continue
		var r := ctl.get_global_rect()
		# top band only: anything lower belongs to the stick or the button column
		if r.position.y < vp.y * 0.30 and r.position.x < vp.x * 0.80 and r.size.y > 0.0:
			bottom = maxf(bottom, r.end.y)
	return bottom


## Prints why an enemy may be invisible: where it stands, whether the ground is above it, how many
## meshes it actually carries, and whether anything stands between it and the camera.
func _diag_enemy(e: Node3D) -> void:
	if e == null or not is_instance_valid(e):
		return
	var p := e.global_position
	var meshes := e.find_children("*", "MeshInstance3D", true, false).size()
	var space := get_world_3d().direct_space_state
	var ground := "none"
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 20.0, p.z), Vector3(p.x, p.y - 5.0, p.z))
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		ground = "%.2f" % hit.position.y
	var blocked := "clear"
	var cam := player.find_child("Camera3D", true, false)
	if cam:
		var c := cam as Camera3D
		var to := p + Vector3(0, 1.0, 0)
		var q2 := PhysicsRayQueryParameters3D.create(c.global_position, to)
		q2.exclude = [player.get_rid()] if player is CollisionObject3D else []
		var h2 := space.intersect_ray(q2)
		if not h2.is_empty():
			blocked = "%s at %.1f m" % [str(h2.collider.name), c.global_position.distance_to(h2.position)]
	var line := "[ENEMY-DIAG] pos=%s y=%.2f ground=%s meshes=%d cam_block=%s cam=%s" % [str(p), p.y, ground, meshes, blocked, "yes" if cam else "no"]
	print(line)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__enemy=%s" % JSON.stringify(line), true)


## One-off render cost report: draw calls, primitives, nodes and lights, so the frame budget can be
## argued from numbers instead of a feeling.
func _perf_report() -> void:
	var lights := 0
	var meshes := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Light3D:
			lights += 1
		if n is MeshInstance3D or n is MultiMeshInstance3D:
			meshes += 1
	## Script and physics time matter as much as the draw calls: a frame this slow on a real GPU is
	## usually GDScript walking fifteen hundred nodes, not the renderer.
	## Unique materials in the scene: on a GL Compatibility renderer every distinct one is a shader
	## state switch, and that turned out to cost more than the geometry did.
	var mats := {}
	var stack2: Array = [self]
	while not stack2.is_empty():
		var n2: Node = stack2.pop_back()
		for c2 in n2.get_children():
			stack2.append(c2)
		if n2 is MeshInstance3D:
			var mi2 := n2 as MeshInstance3D
			if mi2.mesh != null:
				for i2 in mi2.mesh.get_surface_count():
					var m2: Material = mi2.get_surface_override_material(i2)
					if m2 == null:
						m2 = mi2.mesh.surface_get_material(i2)
					if m2 != null:
						mats[m2.get_instance_id()] = true
	var line := "[PERF] fps=%.1f process=%.1fms physics=%.1fms draw_calls=%d primitives=%d nodes=%d meshes=%d materials=%d lights=%d video_mem=%.1fMB" % [
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		meshes, mats.size(), lights,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]
	print(line)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__perf=%s" % JSON.stringify(line), true)


## The camera arm is a ray on collision layer 1, and the enemies live on that layer (5 is 1 + 3),
## so an enemy standing behind the hero pulls the camera into his back. Every enemy is excluded
## from the arm instead, and the arm keeps colliding with the village.
func _exclude_from_camera(e: Node3D) -> void:
	if not (e is CollisionObject3D):
		return
	var fc := get_tree().root.find_child("FollowCam", true, false)
	if fc == null:
		return
	if fc.has_method("exclude_body"):
		fc.call("exclude_body", (e as CollisionObject3D).get_rid())


## Every enemy gets one camera-side key light: a body that stands in the dark has to read as a
## body, and the level's own lighting leaves them at silhouette brightness.
## Every part of an enemy wears the same material: armour, helm, cloth and body all arrive at one
## value (0.30/0.28/0.26), so the figure reads as a single flat cut-out with no separation between
## metal and cloth. Each part gets its own copy with its own value, and a rim from the camera side
## so the silhouette holds against the dark street. The eye is left exactly as it is.
const ENEMY_VALUES := {
	"armor": [Color(0.34, 0.35, 0.38), 0.22, 0.60],
	"helm": [Color(0.36, 0.37, 0.40), 0.26, 0.55],
	"mannyquinn": [Color(0.20, 0.19, 0.19), 0.10, 0.92],
	"body": [Color(0.27, 0.24, 0.22), 0.10, 0.90],
	"lashes": [Color(0.10, 0.09, 0.09), 0.00, 0.95],
}
const ENEMY_RIM := 0.30
const ENEMY_RIM_TINT := 0.30


func _dress_enemy_materials() -> void:
	var group := find_child("Enemies", true, false)
	if group == null:
		return
	var done := 0
	for e in group.get_children():
		for mi in e.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if m == null or m.mesh == null:
				continue
			var nm := str(m.name).to_lower()
			if nm.contains("eye"):
				continue
			var spec: Array = []
			for k in ENEMY_VALUES.keys():
				if nm.contains(k):
					spec = ENEMY_VALUES[k]
					break
			if spec.is_empty():
				continue
			for i in m.mesh.get_surface_count():
				var src := m.get_active_material(i)
				var sm := src.duplicate() as StandardMaterial3D
				if sm == null:
					continue
				## Surface 1 of the body is the skin; keep it a shade warmer than the cloth.
				var col: Color = spec[0]
				if nm.contains("mannyquinn") and i > 0:
					col = Color(col.r + 0.10, col.g + 0.06, col.b + 0.04)
				sm.albedo_color = col
				sm.metallic_specular = float(spec[1])
				sm.roughness = float(spec[2])
				sm.metallic = 0.0
				sm.rim_enabled = true
				sm.rim = ENEMY_RIM
				sm.rim_tint = ENEMY_RIM_TINT
				m.set_surface_override_material(i, sm)
				done += 1
	print("[ENEMYMAT] surfaces dressed=%d" % done)


func _add_enemy_light(e: Node3D) -> void:
	var rig := Node.new()
	rig.name = "EnemyLight"
	rig.set_script(ENEMY_LIGHT)
	e.add_child(rig)


func _spawn_enemies() -> void:
	var group := Node3D.new()
	group.name = "Enemies"
	add_child(group)
	var base := RaadSpec.PLAYER_START
	## Far enough that the hero is outside their twelve-metre notice range: the street is alive, but
	## a player who has just opened the page is not standing in the middle of four of them. The hero
	## walks to them; they do not start on top of him.
	var ring := [26.0, 28.0, 30.0]
	for i in 3:
		var e := ENEMY_SCENE.instantiate()
		e.name = "Enemy%d" % (i + 1)
		group.add_child(e)
		var a := deg_to_rad(-40.0 + 40.0 * i)
		var r: float = ring[i]
		e.global_position = Vector3(base.x + cos(a) * r, 0.2, base.z + RaadSpec.street_bow(base.x) + sin(a) * r)
		if "default_target" in e:
			e.default_target = player
		_add_enemy_light(e)
		_exclude_from_camera(e)
	## One enemy in front of the hero, close enough that a portrait frame cannot miss it: at
	## 390x844 the horizontal field is about 39 degrees, so anything past +-1.4 m of the axis at
	## 4 m falls outside the picture. The default spot needs no physics query at all, because the
	## level must build even when every probe below fails; _refine_front_enemy moves it onto the
	## camera axis a few frames later, where nothing stands between it and the lens.
	var front := ENEMY_SCENE.instantiate()
	front.name = "EnemyFront"
	group.add_child(front)
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	var spot: Vector3 = player.global_position + fwd.normalized() * 15.0
	spot.y = 0.05
	front.global_position = spot
	front.rotation.y = player.rotation.y + PI
	if "default_target" in front:
		front.default_target = player
	_exclude_from_camera(front)
	## This one is scenery the player can see from the first frame, not a guard: it holds its spot
	## at eight metres until the hero walks up to it. With the shared twelve-metre notice range it
	## charged on spawn and was on top of the hero before the page had settled.
	if "detect_range" in front:
		front.detect_range = FRONT_ENEMY_DETECT_RANGE
	_add_enemy_light(front)
	_refine_front_enemy(front)
	get_tree().create_timer(1.0).timeout.connect(func(): _diag_enemy(front))


## Moves the front enemy onto the camera axis, 7 to 9 m out, at a spot with the ground under it and
## a clear line to the lens. Runs after _ready has finished: anything that goes wrong here leaves
## the enemy on its default spot and the level untouched. Nothing in this function may be allowed
## to stop the world from building.
func _refine_front_enemy(e: Node3D) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	if e == null or not is_instance_valid(e):
		return
	var cam := player.find_child("Camera3D", true, false) as Camera3D
	if cam == null:
		print("[VILLAGE] no camera: the front enemy keeps its default spot")
		return
	if player == null:
		print("[VILLAGE] no player: the front enemy keeps its default spot")
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		print("[VILLAGE] no physics space: the front enemy keeps its default spot")
		return
	## Only the enemy itself is excluded from the tests. The hero is not: a spot directly behind him
	## is a spot the player cannot see, and that is exactly what the sight ray has to catch.
	var exclude: Array[RID] = []
	if e is CollisionObject3D:
		exclude.append((e as CollisionObject3D).get_rid())
	var axis: Vector3 = -cam.global_transform.basis.z
	axis.y = 0.0
	axis = axis.normalized()
	var origin: Vector3 = cam.global_position
	## Seven to nine metres out, and never more than sixteen degrees off the axis: at 390x844 the
	## horizontal half-field is 19.5 degrees, so a spot further out than that is a spot the portrait
	## frame cuts. The street is not flat either, so every candidate stands on the ground found
	## under it, never on a fixed height.
	var distances: Array[float] = [8.0, 7.0, 9.0]
	## The hero is a metre wide at 3.6 m in a 39 degree frame: an enemy closer to the axis than
	## about sixteen degrees sits behind him, so the widest angle that still fits the frame wins.
	var angles: Array[float] = [16.0, -16.0, 18.0, -18.0, 12.0, -12.0, 6.0, -6.0, 0.0]
	var rejected := 0
	for strict in [true, false]:
		for a in angles:
			for d in distances:
				var dir: Vector3 = axis.rotated(Vector3.UP, deg_to_rad(a))
				var probe: Vector3 = origin + dir * d
				var ground := _ground_y(space, probe.x, probe.z, origin.y, exclude)
				if ground < -999.0:
					rejected += 1
					continue
				var p := Vector3(probe.x, ground + 0.05, probe.z)
				if player.global_position.distance_to(p) < FRONT_ENEMY_MIN_DISTANCE:
					rejected += 1
					continue
				if not _spot_clear(space, origin, p, exclude):
					rejected += 1
					continue
				## Clear in the world is not enough: the enemy has to land on a free part of the screen.
				## The right-hand column is the touch buttons and the top-left is the item slot, so a
				## spot there is a spot behind a control. Measured in pixels, against the hero's own
				## width, so "beside him" is a number and not an opinion.
				var mid: Vector3 = player.global_position + Vector3(0, 0.9, 0)
				var rx: Vector3 = cam.global_transform.basis.x
				var hs: Vector2 = cam.unproject_position(mid)
				var hl: Vector2 = cam.unproject_position(mid - rx * 0.45)
				var hr: Vector2 = cam.unproject_position(mid + rx * 0.45)
				var hero_w: float = absf(hr.x - hl.x)
				var sp: Vector2 = cam.unproject_position(p + Vector3(0, 0.9, 0))
				var vs3: Vector2 = get_viewport().get_visible_rect().size
				## A dummy viewport (headless, a tiny window) has no touch layout to respect and no
				## pixel budget for two bodies: there the world test above is the whole test.
				if minf(vs3.x, vs3.y) >= 240.0:
					if absf(sp.x - hs.x) < hero_w * 0.5 + 24.0:
						rejected += 1
						continue
					if strict and (sp.x < vs3.x * 0.07 or sp.x > vs3.x * 0.77 or sp.y < vs3.y * 0.25 or sp.y > vs3.y * 0.76):
						rejected += 1
						continue
				e.global_position = p
				e.rotation.y = atan2(player.global_position.x - p.x, player.global_position.z - p.z)
				var off_axis := rad_to_deg(absf(atan2(origin.distance_to(Vector3(p.x, origin.y, p.z)) * sin(deg_to_rad(a)), d)))
				print("[VILLAGE] EnemyFront at %s cam_dist=%.2f ground=%.2f angle=%.0f off_axis=%.1f screen=(%.0f,%.0f) hero_w=%.0f sep=%.0f" % [str(p), origin.distance_to(p), ground, a, off_axis, sp.x, sp.y, hero_w, absf(sp.x - hs.x)])
				return
		## A fallback, not a fault: the enemy is already standing at its default spot and the level is
		## fine. push_error here failed the CI smoke, which treats any console error as a failure.
	print("[VILLAGE] no clear spot for the front enemy: keeping the default (rejected=%d)" % rejected)


## The camera's own spring length, for the acceptance line.
func spring_of_cam() -> float:
	var fc := get_tree().root.find_child("FollowCam", true, false)
	if fc == null:
		return -1.0
	return float(fc.get("spring_length"))


## A node's screen rectangle: the eight corners of every mesh box under it, projected and unioned.
func _node_screen_box(cam: Camera3D, node: Node3D) -> Rect2:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var found := false
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m == null or m.mesh == null or not m.is_visible_in_tree():
			continue
		var box: AABB = m.get_aabb()
		var xf: Transform3D = m.global_transform
		for i in 8:
			var w: Vector3 = xf * box.get_endpoint(i)
			if cam.is_position_behind(w):
				continue
			var sp2: Vector2 = cam.unproject_position(w)
			lo = Vector2(minf(lo.x, sp2.x), minf(lo.y, sp2.y))
			hi = Vector2(maxf(hi.x, sp2.x), maxf(hi.y, sp2.y))
			found = true
	if not found:
		return Rect2(Vector2.ZERO, Vector2.ZERO)
	return Rect2(lo, hi - lo)


## The surface a body would stand on at (x, z), or -1000.0 when there is none. The street bows and
## the stalls sit on it, so the ground is well above y=0 in places; a fixed height buried the enemy
## under the surface. Only upward-facing surfaces count, and only ones at the camera's own level or
## below: a stall roof over the spot is not a floor.
func _ground_y(space: PhysicsDirectSpaceState3D, x: float, z: float, from_y: float, exclude: Array[RID]) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, from_y + 1.5, z), Vector3(x, from_y - 8.0, z))
	q.exclude = exclude
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return -1000.0
	var normal: Vector3 = hit.normal
	if normal.y < 0.7:
		return -1000.0
	var hy: float = (hit.position as Vector3).y
	if hy > from_y + 0.6:
		return -1000.0
	return hy


## True when a body fits at p and nothing stands between it and the camera at origin. Every value
## here is typed: a Variant operand in a `:=` is a parse error in GDScript, and a parse error in
## this file is a level that never builds.
func _spot_clear(space: PhysicsDirectSpaceState3D, origin: Vector3, p: Vector3, exclude: Array[RID]) -> bool:
	var box := BoxShape3D.new()
	box.size = Vector3(0.7, 1.7, 0.7)
	var shape := PhysicsShapeQueryParameters3D.new()
	shape.shape = box
	shape.transform = Transform3D(Basis(), Vector3(p.x, p.y + 0.9, p.z))
	shape.exclude = exclude
	for r in space.intersect_shape(shape, 4):
		var nm: String = str(r.collider.name)
		if nm != "GroundBody":
			return false
	var sight := PhysicsRayQueryParameters3D.create(origin, Vector3(p.x, p.y + 1.0, p.z))
	sight.exclude = exclude
	return space.intersect_ray(sight).is_empty()


# ------------------------------------------------------------------ shots

## Diagnostic: every mesh that is bright and has no texture is a placeholder that will read as paper
## litter under moonlight. Prints the node path so the fix can be aimed at the right object.
func _diag_bright() -> void:
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var m := mi.get_active_material(0) as StandardMaterial3D
		if m == null:
			continue
		var bright := m.albedo_color.r * 0.299 + m.albedo_color.g * 0.587 + m.albedo_color.b * 0.114
		if m.albedo_texture == null and bright > 0.45:
			print("[BRIGHT] %s mat=%s albedo=%s" % [str(mi.get_path()), m.resource_name, str(m.albedo_color)])


## Frame time with the torches at a given budget. The numbers are from a software rasteriser, so the
## absolute milliseconds mean nothing for the phone; the shape of the curve and the light count do.
func _bench() -> void:
	var frames := int(OS.get_environment("RAAD_BENCH"))
	if frames < 30:
		frames = 120
	for i in 20:
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var worst := 0.0
	var prev := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := float(now - prev) / 1000.0
		worst = maxf(worst, ms)
		prev = now
	var total := float(Time.get_ticks_usec() - t0) / 1000.0
	var lights := 0
	for f in RaadFire.all:
		if not is_instance_valid(f):
			continue
		var l := (f as Node).get("light") as OmniLight3D
		if l != null and l.visible:
			lights += 1
	print("[BENCH] viewport=%s fire_limit=%s fires=%d avg_ms=%.2f worst_ms=%.2f fps=%.1f" % [
		str(get_viewport().get_visible_rect().size), OS.get_environment("RAAD_FIRE_LIMIT"),
		lights, total / float(frames), worst, 1000.0 * float(frames) / total])
	get_tree().quit(0)


## What the frame actually costs: the target is a Mali-G57, so the number that matters is draw
## calls, not node count.
func _perf_probe() -> void:
	## Let the level's own opening flash / exposure settle: capturing straight away caught it.
	for i in 48:
		await get_tree().process_frame
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var objs := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	var mi := 0
	var stack: Array = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			mi += 1
	print("[PERF] draws=%d prims=%d objects=%d mesh_instances=%d nodes=%d" % [int(draws), int(prims), int(objs), mi, get_tree().get_node_count()])
	# where the triangles are: a Mali-G57 budget is roughly 150k primitives a frame at 30 fps
	var by: Dictionary = {}
	var st2: Array = [self]
	while not st2.is_empty():
		var n: Node = st2.pop_back()
		for c in n.get_children():
			st2.append(c)
		var g := n as GeometryInstance3D
		if g == null:
			continue
		var mesh: Mesh = null
		var count := 1
		var mmi := n as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null:
			mesh = mmi.multimesh.mesh
			count = mmi.multimesh.instance_count
		else:
			var mi3 := n as MeshInstance3D
			if mi3 != null:
				mesh = mi3.mesh
		if mesh == null:
			continue
		var tris := 0
		for i in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(i)
			if arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
				tris += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		var key := mesh.resource_path if mesh.resource_path != "" else "<builtin:%s>" % mesh.get_class()
		by[key] = int(by.get(key, 0)) + tris * count
	var rows: Array = by.keys()
	rows.sort_custom(func(a, b): return by[a] > by[b])
	for i in mini(40, rows.size()):
		print("[PERF]   %8d  %s" % [int(by[rows[i]]), rows[i]])


func _arg(flag: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == flag:
			return "1"
		if a.begins_with(flag + "="):
			return a.substr(flag.length() + 1)
	return ""


func _shot_mode() -> void:
	if _arg("--hero") == "" and _arg("--street") == "" and _arg("--torch") == "" and _arg("--roof") == "" and _arg("--guard") == "" and _arg("--play") == "" and _arg("--gate") == "" and _arg("--arcade") == "" and _arg("--anim") == "" and _arg("--villager") == "" and _arg("--shield") == "" and _arg("--demo") == "":
		return
	if _arg("--demo") != "":
		await _demo_capture()
		get_tree().quit(0)
		return
	## The frame the player actually opens: the game's own camera, untouched, after the level has
	## settled. The only way to judge "is there an enemy in the first frame" without a browser.
	if _arg("--play") != "":
		## A debugging hook for the shots that need the hero somewhere else: --at=x,z.
		if _arg("--at") != "":
			var parts: PackedStringArray = _arg("--at").split(",")
			if parts.size() == 2:
				player.global_position = Vector3(float(parts[0]), player.global_position.y, float(parts[1]))
		if _arg("--watch") != "":
			var secs: float = float(_arg("--watch"))
			var t0: int = Time.get_ticks_msec()
			var next_log: int = 0
			while Time.get_ticks_msec() - t0 < int(secs * 1000.0):
				await get_tree().process_frame
				var el: float = float(Time.get_ticks_msec() - t0) / 1000.0
				if el >= float(next_log):
					next_log += 5
					var hs = player.get("health_system")
					var hp_now: int = int(hs.get("current_health")) if hs != null else -1
					print("[WATCH] t=%.0f hp=%d" % [el, hp_now])
		for i in 40:
			await get_tree().process_frame
		var pp := _arg("--shot")
		if pp == "":
			pp = "user://play.png"
		## Acceptance, in pixels: the hero fully inside the frame and clear of the controls, the
		## enemy clear of the controls, the two boxes not touching, and enough separation to read
		## as two bodies. Every value is measured from the real mesh bounds, not a guess.
		var cam3 := get_viewport().get_camera_3d()
		var front := find_child("EnemyFront", true, false) as Node3D
		if cam3 != null and front != null and player != null:
			var vs2: Vector2 = get_viewport().get_visible_rect().size
			var tc := get_tree().root.find_child("TouchControls", true, false)
			var btn_left := vs2.x * 0.79 - 12.0
			if tc != null:
				for c in tc.find_children("*", "Control", true, false):
					var cc := c as Control
					if cc != null and cc.visible and cc.size.x > 30.0 and cc.size.y > 30.0:
						btn_left = minf(btn_left, cc.global_position.x)
			var hb: Rect2 = _node_screen_box(cam3, player as Node3D)
			var eb: Rect2 = _node_screen_box(cam3, front)
			var hero_w: float = hb.size.x
			var sep: float = absf((eb.position.x + eb.size.x * 0.5) - (hb.position.x + hero_w * 0.5))
			var clipped: bool = hb.position.x < 8.0 or hb.end.x > vs2.x - 8.0
			var under: bool = hb.end.x > btn_left - 8.0
			var eclear: bool = eb.end.x <= btn_left - 12.0
			var overlap: bool = hb.intersects(eb)
			var good: bool = (not clipped) and (not under) and eclear and (not overlap) and sep >= hero_w * 0.8
			print("[SHOT] hero_box=(%.0f..%.0f) vp_x=%.0f clipped=%s under_buttons=%s | enemy_box=(%.0f..%.0f) clear_of_buttons=%s | overlap=%s sep=%.1f hero_w=%.1f ok=%s spring=%.2f h_offset=%.2f buttons_left_edge=%.0f" % [hb.position.x, hb.end.x, vs2.x, str(clipped), str(under), eb.position.x, eb.end.x, str(eclear), str(overlap), sep, hero_w, str(good), spring_of_cam(), cam3.h_offset, btn_left])
		var pimg := get_viewport().get_texture().get_image()
		var perr := pimg.save_png(pp)
		print("[VILLAGE] play shot=%s err=%d size=%dx%d" % [pp, perr, pimg.get_width(), pimg.get_height()])
		get_tree().quit(0)
		return
	await get_tree().create_timer(0.6).timeout
	if _arg("--shield") != "":
		var sh := find_child("Shield", true, false) as Node3D
		if sh != null:
			var cs := Camera3D.new()
			cs.fov = 45.0
			cs.far = 400.0
			add_child(cs)
			var out: Vector3 = player.global_transform.basis.x.normalized()
			cs.global_position = sh.global_position + out * 1.9 + Vector3.UP * 0.30
			cs.look_at(sh.global_position, Vector3.UP)
			cs.make_current()
			for i in 30:
				await get_tree().process_frame
			var si := get_viewport().get_texture().get_image()
			var serr := si.save_png(_arg("--shot") if _arg("--shot") != "" else "user://shield.png")
			print("[VILLAGE] shield shot err=%d" % serr)
			get_tree().quit(0)
			return
	if _arg("--villager") != "":
		var vn := "Villager_%s" % (_arg("--villager") if _arg("--villager") != "1" else "0")
		var v0 := find_child(vn, true, false) as Node3D
		if v0 != null:
			var c0 := Camera3D.new()
			c0.name = "VillagerCam"
			c0.fov = 50.0
			c0.far = 400.0
			add_child(c0)
			var eye: Vector3 = v0.global_position + Vector3(3.2, 1.45, -3.6)
			c0.global_position = eye
			c0.look_at(v0.global_position + Vector3(0, 0.85, 0), Vector3.UP)
			c0.make_current()
			for i in 30:
				await get_tree().process_frame
			var vi := get_viewport().get_texture().get_image()
			var verr := vi.save_png(_arg("--shot") if _arg("--shot") != "" else "user://villager.png")
			print("[VILLAGE] villager shot err=%d" % verr)
			get_tree().quit(0)
			return
	var base := player.global_position
	var cam := Camera3D.new()
	cam.name = "ShotCamera"
	cam.fov = 64.0
	cam.far = 600.0
	add_child(cam)
	if _arg("--guard") != "":
		# the game's own camera, not a shot camera: measure the spring before and while guarding
		var fc := get_tree().root.find_child("FollowCam", true, false)
		var before := 0.0
		var cam3 := get_viewport().get_camera_3d()
		if fc != null:
			before = float(fc.get("spring_length"))
			var c := fc.get_node_or_null("Camera3D") as Camera3D
			if c != null:
				cam3 = c
		if OS.get_environment("RAAD_NOGUARD") == "" and player.has_method("start_guard"):
			player.call("start_guard")
		for i in 45:
			await get_tree().process_frame
		var after := 0.0
		if fc != null:
			after = float(fc.get("spring_length"))
		var in_frame := false
		if cam3 != null and cam3.is_current():
			var sp := cam3.unproject_position(player.global_position + Vector3(0, 1.0, 0))
			var vs := get_viewport().get_visible_rect().size
			in_frame = sp.x > 0.0 and sp.x < vs.x and sp.y > 0.0 and sp.y < vs.y
			print("[GUARD] hero_screen=%s viewport=%s in_frame=%s" % [str(sp), str(vs), str(in_frame)])
		print("[GUARD] guarding=%s spring_before=%.3f spring_after_45f=%.3f camera=%s" % [str(player.get("guarding")), before, after, cam3.name if cam3 != null else "none"])
	elif _arg("--roof") != "":
		# rooftops from above the street: where the silhouettes and the additions show
		cam.global_position = base + Vector3(-14.0, 9.0, -10.0)
		cam.look_at(base + Vector3(10.0, 4.0, 6.0), Vector3.UP)
	elif _arg("--torch") != "":
		# close on the nearest torch: the fire is the thing being judged, not the street
		# a clean stand-alone brazier on the open street, so the flame itself is what the shot shows
		var target := base + Vector3(-1.2, 0.0, -2.2)
		RaadFire.spawn(self, target, 1.0)
		cam.global_position = target + Vector3(-2.2, 1.9, -2.2)
		cam.look_at(target + Vector3(0.0, 1.0, 0.0), Vector3.UP)
	elif _arg("--anim") != "":
		# One animation, held at a chosen moment, from the game's own camera: the only way to judge a
		# retarget is to see the limbs move under a real clip.
		var ap := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var tree := player.find_child("AnimStateTree", true, false) as AnimationTree
		if tree != null:
			tree.active = false
		if ap != null:
			print("[ANIM] names=", ap.get_animation_list())
			var nm := _arg("--anim")
			if ap.has_animation(nm):
				ap.play(nm)
			else:
				print("[ANIM] missing ", nm)
		cam.global_position = base + Vector3(-3.5, 1.85, 1.1)
		cam.look_at(base + Vector3(0.5, 1.05, 0.0), Vector3.UP)
	elif _arg("--gate") != "":
		# the gate the main street runs through, from nine metres inside the town and a step off the
		# axis, so the arch fills the frame and the near fire stands in it rather than behind the lens
		cam.global_position = Vector3(-13.0, 5.2, 3.2)
		cam.look_at(Vector3(-29.5, 4.0, 0.0), Vector3.UP)
		if OS.get_environment("RAAD_GATEPROBE") != "":
			_gate_probe(cam)
	elif _arg("--arcade") != "":
		# the arcade with no roof behind it, from the street side
		cam.global_position = Vector3(7.0, 2.4, -6.0)
		cam.look_at(Vector3(20.0, 3.4, -12.4), Vector3.UP)
	elif _arg("--hero") != "":
		cam.global_position = base + Vector3(-6.5, 2.6, 0.2)
		cam.look_at(base + Vector3(1.2, 1.1, 0.0), Vector3.UP)
	else:
		cam.global_position = base + Vector3(-6.2, 2.6, -1.6)
		cam.look_at(base + Vector3(6.0, 1.5, 1.6), Vector3.UP)
	cam.current = true
	await get_tree().create_timer(0.5).timeout
	if _arg("--anim") != "":
		# hold the clip where the pose reads: a third of the way in
		var ap2 := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var hold := 0.32
		if ap2 != null and ap2.has_animation(_arg("--anim")):
			hold = maxf(ap2.get_animation(_arg("--anim")).length * 0.35, 0.05)
			ap2.play(_arg("--anim"))
			ap2.seek(hold, true)
		await get_tree().create_timer(hold).timeout
	var path := _arg("--shot")
	if path == "":
		path = "user://village.png"
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("[VILLAGE] shot=%s err=%d size=%dx%d" % [path, err, img.get_width(), img.get_height()])
	get_tree().quit(0 if err == OK else 1)


## Every green thing in the level gets a floor under it. The art director kept sampling bushes at
## (9,18,0) even after the shrub material was fixed, because the materials the level actually draws
## are copies made by a later tint pass: the emission set in vegetation.gd never reaches them. This
## runs last, lifts any material wearing a plant texture, and prints every one it touched by name.
## The floor is an albedo floor, not emission: emissive foliage feeds the glow pass and glow spreads
## over the whole frame, which lifted every black pixel in the game, sky included, to a flat grey.
const PLANT_TEX := ["grass", "shrub", "leaf", "leaves", "plant", "moss", "ivy", "bush", "tree", "vine", "fern"]


func _lift_plant_materials() -> void:
	var stack: Array = [self]
	var seen := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n.get_class() == "WorldEnvironment":
			continue
		var mi := n as GeometryInstance3D
		if mi == null:
			continue
		var mats: Array = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		if mi is MultiMeshInstance3D:
			var mm := (mi as MultiMeshInstance3D).multimesh
			if mm != null and mm.mesh != null:
				for i in mm.mesh.get_surface_count():
					mats.append(mm.mesh.surface_get_material(i))
		var m3 := mi as MeshInstance3D
		if m3 != null and m3.mesh != null:
			for i in m3.mesh.get_surface_count():
				mats.append(m3.get_active_material(i))
		for mat in mats:
			var sm := mat as StandardMaterial3D
			if sm == null or sm.albedo_texture == null:
				continue
			var tex_name := String(sm.albedo_texture.resource_path).get_file().to_lower()
			if tex_name.contains("sky"):
				continue
			var plant := false
			for k in PLANT_TEX:
				if tex_name.contains(k):
					plant = true
					break
			if not plant:
				continue
			var key := tex_name + "|" + str(sm.albedo_color)
			if not seen.has(key):
				seen[key] = true
				print("[PLANTMAT] node=%s tex=%s albedo=%.2f/%.2f/%.2f emission_was=%s" % [mi.name, tex_name, sm.albedo_color.r, sm.albedo_color.g, sm.albedo_color.b, str(sm.emission_enabled)])
			var floor_col := Color(0.280, 0.333, 0.243)
			sm.albedo_color = Color(maxf(sm.albedo_color.r, floor_col.r), maxf(sm.albedo_color.g, floor_col.g), maxf(sm.albedo_color.b, floor_col.b))
			sm.emission_enabled = false
	print("[PLANTMAT] materials lifted=%d" % seen.size())


## A night street should have one thing above luma 200: the fire. Everything else that reaches it
## is a prop wearing a pale albedo or a tight specular, and there is no list of them to fix one by
## one. This is the class fix: every static world surface gets an albedo ceiling, a specular
## ceiling and a roughness floor. The hero, the sky quad and the fires are left alone, and the
## walls and the ground keep their approved values because they are already under the ceiling.
const NIGHT_ALBEDO_CEIL := 0.55
## A surface with no albedo texture is one flat colour. It has no grain to lose, and under the
## braziers it reads as a pale card: the barrel by the bench sat at (170,164,206), twice the ground
## it stands on, and the coarse ceiling never touched it because 0.35 was already under 0.55.
const NIGHT_FLAT_CEIL := 0.22
const NIGHT_SPEC_CEIL := 0.15
const NIGHT_ROUGH_FLOOR := 0.80
## Node names, not texture families. A texture whitelist exempts every other prop that happens to
## share an atlas, and the village kit packs every wall into one stone atlas: the list exempted 397
## meshes by accident while never exempting the things that had to be spared. A node is kept when
## its own name or any ancestor's name is on this list, so a mesh buried inside `Brazier` or
## `Villager_0` is covered by its parent.
const NIGHT_KEEP_NODES := [
	# the hero and everything he carries. The player subtree is skipped separately below; these
	# cover the weapon models if they are ever reparented off it.
	"knight_manny", "raad_herosword", "raad_kiteshield", "swordmodel", "shieldmodel",
	# light sources: the fire is the only warm thing in the frame and the bowl is iron, not stone
	"brazier", "torch", "flame", "fire", "candle", "lantern", "ember",
	# the sky quad
	"sky",
	# the ground and the streets, measured and approved
	"ground", "square", "street", "paving", "road",
	# vegetation: the albedo floor from the plant pass is the approved value
	"veg_", "tree", "bush", "shrub", "plant", "reed", "fern", "grass",
	# the villagers are hand-authored and get their own material pass
	"villager",
]


func _night_keep_node(n: Node) -> bool:
	var cur: Node = n
	while cur != null:
		var nm := str(cur.name).to_lower()
		for k in NIGHT_KEEP_NODES:
			if nm.contains(k):
				return true
		cur = cur.get_parent()
	return false


func _clamp_night_materials() -> void:
	var stack: Array = [self]
	var seen := {}
	var changed := 0
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var gi := n as GeometryInstance3D
		if gi == null:
			continue
		if player != null and (gi == player or player.is_ancestor_of(gi)):
			continue
		var nm := str(gi.name).to_lower()
		if nm.contains("sky") or nm.contains("torchfire") or nm.contains("flame") or nm.contains("fire"):
			continue
		var mats: Array = []
		if gi.material_override != null:
			mats.append(gi.material_override)
		var mmi := gi as MultiMeshInstance3D
		if mmi != null and mmi.multimesh != null and mmi.multimesh.mesh != null:
			for i in mmi.multimesh.mesh.get_surface_count():
				mats.append(mmi.multimesh.mesh.surface_get_material(i))
		var m3 := gi as MeshInstance3D
		if m3 != null and m3.mesh != null:
			for i in m3.mesh.get_surface_count():
				mats.append(m3.get_active_material(i))
		for mat in mats:
			var sm := mat as StandardMaterial3D
			if sm == null or sm.emission_enabled:
				continue
			var key := sm.get_instance_id()
			if seen.has(key):
				continue
			seen[key] = true
			if _night_keep_node(gi):
				continue
			var before := sm.albedo_color
			var ceil_v := NIGHT_ALBEDO_CEIL
			if sm.albedo_texture == null:
				ceil_v = NIGHT_FLAT_CEIL
			var after := Color(minf(before.r, ceil_v), minf(before.g, ceil_v), minf(before.b, ceil_v), before.a)
			var spec_before := sm.metallic_specular
			var rough_before := sm.roughness
			sm.albedo_color = after
			sm.metallic_specular = minf(sm.metallic_specular, NIGHT_SPEC_CEIL)
			sm.roughness = maxf(sm.roughness, NIGHT_ROUGH_FLOOR)
			# A forced metallic of zero turns a semi-metallic prop into a diffuse one: it stops
			# reflecting the dark sky and starts taking all the direct light, so it comes out
			# brighter than it started and reads orange under the torches. Only materials that
			# were already effectively non-metal get flattened; real metal keeps its metallic and
			# is darkened through roughness instead.
			if sm.metallic < 0.2:
				sm.metallic = 0.0
			if before != after or spec_before != sm.metallic_specular or rough_before != sm.roughness:
				changed += 1
				print("[NIGHTCLAMP] node=%s tex=%s albedo=%.2f/%.2f/%.2f -> %.2f/%.2f/%.2f spec=%.2f->%.2f rough=%.2f->%.2f" % [gi.name, (String(sm.albedo_texture.resource_path).get_file() if sm.albedo_texture != null else "none"), before.r, before.g, before.b, after.r, after.g, after.b, spec_before, sm.metallic_specular, rough_before, sm.roughness])
	print("[NIGHTCLAMP] materials clamped=%d" % changed)


## The ground and the streets read a shade bright for a night street: fifteen per cent off them,
## nothing off the walls and roofs, because the strip of sky over the roofline is what makes the
## hero silhouette work. Applied once per material instance, so a material shared by several meshes
## is not multiplied twice.
const GROUND_DARKEN := 0.85
const GROUND_TEX := ["grass_ground", "cobblestone"]


func _darken_ground_materials() -> void:
	var stack: Array = [self]
	var seen := {}
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as GeometryInstance3D
		if mi == null:
			continue
		var mats: Array = []
		if mi.material_override != null:
			mats.append(mi.material_override)
		if mi is MultiMeshInstance3D:
			var mm := (mi as MultiMeshInstance3D).multimesh
			if mm != null and mm.mesh != null:
				for i in mm.mesh.get_surface_count():
					mats.append(mm.mesh.surface_get_material(i))
		var m3 := mi as MeshInstance3D
		if m3 != null and m3.mesh != null:
			for i in m3.mesh.get_surface_count():
				mats.append(m3.get_active_material(i))
		for mat in mats:
			var sm := mat as StandardMaterial3D
			if sm == null or sm.albedo_texture == null:
				continue
			var key := sm.get_instance_id()
			if seen.has(key):
				continue
			var tex_name := String(sm.albedo_texture.resource_path).to_lower()
			var ground := false
			for k in GROUND_TEX:
				if tex_name.contains(k):
					ground = true
					break
			if not ground:
				continue
			seen[key] = true
			var before := sm.albedo_color
			sm.albedo_color = Color(before.r * GROUND_DARKEN, before.g * GROUND_DARKEN, before.b * GROUND_DARKEN)
			print("[GROUND] node=%s tex=%s %.2f/%.2f/%.2f -> %.2f/%.2f/%.2f" % [mi.name, tex_name, before.r, before.g, before.b, sm.albedo_color.r, sm.albedo_color.g, sm.albedo_color.b])
	print("[GROUND] materials darkened=%d" % seen.size())


## The sky is drawn as ordinary geometry. The environment's sky did not reach the art director's
## canvas at all — 33% of the frame was exactly (0,0,0) — so the gradient is a quad parented to the
## camera at 120 m, unshaded, behind everything. Whatever the renderer does with the sky pass, this
## still draws. The two colours live here and nowhere else.
## The gradient itself, in a shader: no texture to generate, so nothing can be null at draw time.
## uv.y = 1 at the top of the quad, 0 at the bottom. Above `horizon_at` it runs to the top colour,
## below it stays at the horizon colour, which is where the world covers it anyway.


const SKY_BACK_TOP := Color(0.0450, 0.0980, 0.1700)
const SKY_BACK_HORIZON := Color(0.1360, 0.1610, 0.2420)
const SKY_BACK_HAZE := Color(0.1500, 0.1780, 0.2650)
var _sky_backdrop: MeshInstance3D = null


func _make_sky_backdrop() -> void:
	var grad := Gradient.new()
	grad.set_color(0, SKY_BACK_HORIZON)
	grad.set_color(1, SKY_BACK_TOP)
	grad.add_point(0.50, SKY_BACK_HORIZON)
	grad.add_point(0.56, SKY_BACK_HAZE)
	grad.add_point(0.75, SKY_BACK_TOP)
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 8
	tex.height = 512
	tex.fill_from = Vector2(0.0, 1.0)
	tex.fill_to = Vector2(0.0, 0.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	var q := QuadMesh.new()
	q.size = Vector2(700.0, 268.0)
	_sky_backdrop = MeshInstance3D.new()
	_sky_backdrop.name = "SkyBackdrop"
	_sky_backdrop.mesh = q
	_sky_backdrop.material_override = m
	_sky_backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sky_backdrop.extra_cull_margin = 2000.0
	add_child(_sky_backdrop)
	print("[SKY] backdrop quad added")


func _keep_sky_backdrop() -> void:
	if _sky_backdrop == null:
		return
	var c := get_viewport().get_camera_3d()
	if c == null:
		return
	_sky_backdrop.global_transform = c.global_transform.translated_local(Vector3(0.0, 0.0, -120.0))



## Capture run for the hero: the real level, the game's own camera, the real animation, and the body
## travelling at the clip's own ground speed so the planted foot stays put. Writes numbered frames;
## ffmpeg turns them into the review video. Args: speed,clip,seconds,prefix
func _demo_capture() -> void:
	var spec: PackedStringArray = _arg("--demo").split(",")
	var spd := float(spec[0])
	var clip := String(spec[1]) if spec.size() > 1 else "walk"
	var secs := float(spec[2]) if spec.size() > 2 else 2.0
	var prefix := String(spec[3]) if spec.size() > 3 else "/downloads/mx/d"
	var fps := 30.0
	player.set("demo_speed", spd)
	var hb := player.get_node_or_null("HeroBind")
	if hb != null:
		hb.set("_hero_clip", clip)
		hb.set("_hero_at", -1.0)
	var tc := get_tree().root.find_child("TouchControls", true, false)
	if tc != null:
		(tc as CanvasItem).visible = false
	## Let the level's own opening flash / exposure settle: capturing straight away caught it.
	for i in 48:
		await get_tree().process_frame
	var dir := Vector3(1.0, 0.0, 0.0)
	if spec.size() > 4:
		var dp: PackedStringArray = String(spec[4]).split(":")
		if dp.size() == 3:
			dir = Vector3(float(dp[0]), 0.0, float(dp[2])).normalized()
	player.set("demo_dir", dir)
	player.rotation.y = atan2(-dir.x, -dir.z)
	## A camera of our own: the game's follow cam keeps overriding any position we set on it.
	var cam := Camera3D.new()
	cam.name = "DemoCam"
	cam.fov = 64.0
	add_child(cam)
	cam.current = true
	var side := dir.cross(Vector3.UP).normalized()
	var cam_off := -side * 3.8 + dir * -2.9 + Vector3.UP * 2.15
	if spec.size() > 5:
		var cp: PackedStringArray = String(spec[5]).split(":")
		if cp.size() == 3:
			cam_off = Vector3(float(cp[0]), float(cp[1]), float(cp[2]))
	var aim_off := Vector3.UP * 1.18
	var p0 := player.global_position
	cam.global_position = p0 + cam_off
	cam.look_at(p0 + aim_off, Vector3.UP)
	var fixed_basis := cam.global_transform.basis
	var total := int(round(secs * fps))
	var shot := 0
	while shot < total:
		await get_tree().process_frame
		cam.global_transform = Transform3D(fixed_basis, player.global_position + cam_off)
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s_%04d.png" % [prefix, shot])
		if shot % 15 == 0:
			var vc := get_viewport().get_camera_3d()
			print("[DEMO] f=", shot, " active=", vc.name if vc != null else "none", " pos=", vc.global_position if vc != null else Vector3.ZERO, " player=", player.global_position, " herobox=", (hb.call("_hero_box", player.get_node("knight_manny")) if hb != null else AABB()))
		shot += 1
	player.set("demo_speed", 0.0)
	player.set("demo_dir", Vector3.ZERO)
	print("[DEMO] clip=", clip, " speed=", spd, " frames=", shot, " fps=", fps, " player=", player.global_position)
