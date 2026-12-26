class_name CrowUnits
extends RefCounted
## جيش الغربان — the four crow units, on the same production line as the rest of the enemy work:
## one base scene (its own root-motion animation tree, senses, health, hurt lock, death), one stats
## resource per unit, and one body height per unit. What differs is the numbers and the size, and
## the capsule is rebuilt from the height every time, because a capsule smaller than the body is how
## the player ends up standing inside a creature's legs.

const BASE := preload("res://enemy/enemy_base_root_motion.tscn")

## Heights are measured from the crow files themselves: crow-scout and crow-archer are 1.74 m,
## crow-mystic 2.14 m, crow-vanguard 2.30 m. The body in the base scene is the 1.80 m rig, so the
## visual is scaled to the unit's height and the capsule is rebuilt to match.
const UNITS := [
	{"id": "scout", "title": "Crow Scout", "height": 1.74, "stats": "res://enemy/stats_crow_scout.tres", "weapon": 0.85, "armour": Color(0.30, 0.34, 0.30), "prop": "quiver"},
	{"id": "archer", "title": "Crow Archer", "height": 1.74, "stats": "res://enemy/stats_crow_archer.tres", "weapon": 0.70, "armour": Color(0.34, 0.30, 0.22), "prop": "bow"},
	{"id": "mystic", "title": "Crow Mystic", "height": 2.14, "stats": "res://enemy/stats_crow_mystic.tres", "weapon": 1.10, "armour": Color(0.24, 0.22, 0.34), "prop": "staff"},
	{"id": "vanguard", "title": "Crow Vanguard", "height": 2.30, "stats": "res://enemy/stats_crow_vanguard.tres", "weapon": 1.55, "armour": Color(0.42, 0.20, 0.18), "prop": "pauldrons"},
]
const BASE_BODY_HEIGHT := 1.80


static func spawn(parent: Node3D, index: int, pos: Vector3, yaw := 0.0) -> Node3D:
	var unit: Dictionary = UNITS[index % UNITS.size()]
	var e := BASE.instantiate()
	var nm := "Crow_%s" % String(unit["id"])
	e.name = nm
	parent.add_child(e)
	e.global_position = pos
	e.rotation.y = yaw
	var h: float = float(unit["height"])
	if "body_height" in e:
		e.body_height = h
	var st := load(String(unit["stats"])) as EnemyStats
	if st != null and "stats" in e:
		e.stats = st
		if e.get("health_system") != null:
			(e.get("health_system") as Node).set("total_health", st.max_health)
		if "speed" in e:
			e.speed = st.move_speed
		if "detect_range" in e:
			e.detect_range = st.detect_range
		if "combat_range" in e:
			e.combat_range = st.attack_range
		if "attack_cooldown" in e:
			e.attack_cooldown = st.attack_cooldown
	## The visual body is scaled to the unit's real height, and the capsule is rebuilt from the same
	## number: one source of truth for how big the creature is.
	var body := e.get_node_or_null("mannyquin") as Node3D
	if body != null:
		var s: float = h / BASE_BODY_HEIGHT
		body.scale = Vector3(s, s, s)
	## The weapon is the clearest read at range, so its size is the unit's own number.
	var sword := e.get_node_or_null("EquipmentSystem/BoneAttachment3D/HandPivot/Sword") as Node3D
	if sword != null:
		sword.scale = Vector3.ONE * float(unit["weapon"])
	## Each unit wears its own armour colour: the four silhouettes are the same body, so colour is
	## what separates them on a dark courtyard.
	_tint_body(body, unit["armour"] as Color)
	_prop(body, String(unit["prop"]), h)
	var cs := e.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var cap_h := -1.0
	var cap_r := -1.0
	if cs != null:
		var cap := CapsuleShape3D.new()
		cap.radius = maxf(0.32, h * 0.22)
		cap.height = h
		cap_h = cap.height
		cap_r = cap.radius
		cs.shape = cap
		cs.position = Vector3(0.0, h * 0.5, 0.0)
	print("[CROWS] %s height=%.2f capsule=%.2f/%.2f hp=%d dmg=%d speed=%.1f" % [
		nm, h, cap_h, cap_r,
		st.max_health if st != null else -1, st.damage_per_hit if st != null else -1,
		st.move_speed if st != null else -1.0])
	return e


## The crow body is one shared rig, so a per-unit colour is applied to a duplicate of its material:
## tinting the shared one would repaint the whole army in whichever unit spawned last.
static func _tint_body(body: Node3D, col: Color) -> void:
	if body == null:
		return
	var stack: Array = [body]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		var mi := n as MeshInstance3D
		if mi == null:
			continue
		var src := mi.get_active_material(0) as StandardMaterial3D
		if src == null:
			continue
		var m := src.duplicate() as StandardMaterial3D
		m.albedo_color = col
		m.roughness = 0.85
		m.metallic = 0.25
		mi.material_override = m


## One prop per unit, built from primitives and parented to the body so it inherits the unit's
## scale: a quiver on the scout's back, a bow across the archer's, a staff in the mystic's hand and
## heavy pauldrons on the vanguard.
static func _prop(body: Node3D, kind: String, h: float) -> void:
	if body == null or kind == "":
		return
	var root := Node3D.new()
	root.name = "Prop"
	body.add_child(root)
	match kind:
		"quiver":
			root.position = Vector3(-0.18, 1.05, -0.16)
			root.rotation_degrees = Vector3(18.0, 0.0, -12.0)
			_cyl(root, 0.075, 0.42, Vector3.ZERO, Color(0.22, 0.16, 0.10))
			for i in 3:
				_cyl(root, 0.018, 0.30, Vector3(-0.05 + 0.05 * i, 0.36, 0.0), Color(0.55, 0.48, 0.38))
		"bow":
			## A bow has to read as a bow from the front: a real arc, a straight string across its
			## two tips, and a grip at the belly. Held upright beside the archer so its curve is
			## clear of his own silhouette instead of crossing it.
			root.position = Vector3(0.32, 1.34, 0.16)
			var wood := Color(0.32, 0.21, 0.11)
			var radius := 0.62
			var segs := 13
			var span := deg_to_rad(138.0)
			var lift := radius * cos(span * 0.5)
			var tips: Array[Vector3] = []
			for i in segs:
				var th := span * (float(i) / float(segs - 1))
				var pos := Vector3(sin(th) * radius, cos(th) * radius - lift, 0.0)
				var seg_len := radius * span / float(segs - 1) * 1.12
				_cyl(root, 0.024, seg_len, pos, wood).rotation_degrees = Vector3(0.0, 0.0, -(rad_to_deg(th) + 90.0))
				if i == 0 or i == segs - 1:
					tips.append(pos)
			if tips.size() == 2:
				var d := tips[1] - tips[0]
				var mid := (tips[0] + tips[1]) * 0.5
				_cyl(root, 0.006, d.length(), mid, Color(0.86, 0.84, 0.76)).rotation_degrees = Vector3(0.0, 0.0, rad_to_deg(atan2(-d.x, d.y)))
			var belly := Vector3(sin(span * 0.5) * radius, cos(span * 0.5) * radius - lift, 0.0)
			var grip := _cyl(root, 0.036, 0.26, belly, Color(0.20, 0.13, 0.07))
			grip.rotation_degrees = Vector3(0.0, 0.0, -(rad_to_deg(span * 0.5) + 90.0))
		"staff":
			root.position = Vector3(0.34, 0.95, 0.10)
			root.rotation_degrees = Vector3(0.0, 0.0, 6.0)
			_cyl(root, 0.045, 2.05, Vector3.ZERO, Color(0.24, 0.18, 0.14))
			var orb := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.13
			sm.height = 0.26
			orb.mesh = sm
			orb.position = Vector3(0.0, 1.10, 0.0)
			var gm := StandardMaterial3D.new()
			gm.albedo_color = Color(0.35, 0.55, 0.95)
			gm.emission_enabled = true
			gm.emission = Color(0.30, 0.55, 1.0)
			gm.emission_energy_multiplier = 2.4
			orb.material_override = gm
			root.add_child(orb)
		"pauldrons":
			for sx in [-1.0, 1.0]:
				var pl := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.26, 0.20, 0.34)
				pl.mesh = bm
				pl.position = Vector3(0.30 * sx, 1.34, 0.0)
				pl.rotation_degrees = Vector3(0.0, 0.0, -18.0 * sx)
				var pm := StandardMaterial3D.new()
				pm.albedo_color = Color(0.40, 0.16, 0.14)
				pm.metallic = 0.6
				pm.roughness = 0.55
				pl.material_override = pm
				root.add_child(pl)


static func _cyl(parent: Node3D, r: float, len: float, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = len
	mi.mesh = cm
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	mi.material_override = m
	parent.add_child(mi)
	return mi
