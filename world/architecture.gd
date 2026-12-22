class_name RaadArchitecture
extends RefCounted
## Ruined gothic stonework: a pointed gate, an arcade with its roof long gone, wall stumps and
## snapped columns.
##
## Every piece is a box wearing the same world-triplanar stone the houses wear, so the new work has
## the houses' grain and its albedo moves with theirs when the night tint changes. The builders
## return the world-space AABBs that should become colliders, because the caller owns the physics
## body; a ruin you can walk through is a ruin that is not there.

const STONE := "old_stone_wall"


## The ruins wear their own copy of the stone, a shade darker and cooler than the rampart they stand
## against: same grain, different block, so a wall and a ruin do not read as one repeated surface.
static var _variant: StandardMaterial3D = null

static func _stone_mat() -> StandardMaterial3D:
	if _variant == null:
		_variant = RaadBuildings.pbr_world(STONE).duplicate() as StandardMaterial3D
		if _variant != null:
			_variant.albedo_color = Color(0.42, 0.44, 0.49)
	return _variant if _variant != null else RaadBuildings.pbr_world(STONE)


static func _world(origin: Vector3, yaw: float, p: Vector3) -> Vector3:
	return origin + Basis(Vector3.UP, yaw) * p


## Place one box in a piece's local frame: `local` is where it sits before the piece's yaw is
## applied, `roll` is a rotation about the piece's own forward axis (the arch voussoirs need it).
static func _put(parent: Node3D, origin: Vector3, yaw: float, size: Vector3, local: Vector3, roll := 0.0) -> void:
	var mi := RaadBuildings.box(parent, size, Vector3.ZERO, _stone_mat(), yaw, Vector3(0.0, 0.0, roll))
	mi.position = _world(origin, yaw, local)


static func _aabb(origin: Vector3, yaw: float, size: Vector3, local: Vector3, roll := 0.0) -> AABB:
	var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, roll)
	var centre := _world(origin, yaw, local)
	var h := size * 0.5
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for i in 8:
		var corner := Vector3(
			h.x if (i & 1) != 0 else -h.x,
			h.y if (i & 2) != 0 else -h.y,
			h.z if (i & 4) != 0 else -h.z)
		var p := centre + basis * corner
		lo = lo.min(p)
		hi = hi.max(p)
	return AABB(lo, hi - lo)


## Height of the pointed arch's intrados at local x, measured from the springing line. Two arcs of
## radius `span`, each centred on the opposite springer: that is what makes the arch pointed rather
## than a half circle, and the point is the whole silhouette.
static func _arch_rise(x: float, span: float) -> float:
	var half := span * 0.5
	if absf(x) >= half:
		return 0.0
	var centre := half if x < 0.0 else -half
	var d := x - centre
	return sqrt(maxf(span * span - d * d, 0.0))


## One bay: two piers, the voussoir ring between them, the wall above it and merlons on the crown.
## `half_bay` is the pier spacing so a run of arches shares its piers.
static func _arch_unit(parent: Node3D, origin: Vector3, yaw: float, cx: float, span: float, spring: float, depth: float, crown: float, pier: float, boxes: Array) -> void:
	for sx in [-1.0, 1.0]:
		var x: float = cx + sx * (span * 0.5 + pier * 0.5)
		var body := Vector3(pier, spring, depth)
		_put(parent, origin, yaw, body, Vector3(x, spring * 0.5, 0.0))
		boxes.append(_aabb(origin, yaw, body, Vector3(x, spring * 0.5, 0.0)))
		# splayed foot: a pier that goes straight into the ground reads as a stick
		_put(parent, origin, yaw, Vector3(pier * 1.6, 0.9, depth * 1.3), Vector3(x, 0.45, 0.0))
		_put(parent, origin, yaw, Vector3(pier * 1.25, 0.45, depth * 1.15), Vector3(x, 1.12, 0.0))

	# voussoirs: seven blocks a side, each one tangent to the arc it sits on
	var seg := 7
	var radius := span
	for sx in [-1.0, 1.0]:
		var centre_x: float = cx - sx * span * 0.5
		var start := PI if sx < 0.0 else 0.0
		var step := (PI / 3.0) / float(seg) * (-1.0 if sx < 0.0 else 1.0)
		for k in seg:
			var a0 := start + step * float(k)
			var a1 := start + step * float(k + 1)
			var p0 := Vector3(centre_x + radius * cos(a0), spring + radius * sin(a0), 0.0)
			var p1 := Vector3(centre_x + radius * cos(a1), spring + radius * sin(a1), 0.0)
			var mid := (p0 + p1) * 0.5
			var span_len := p0.distance_to(p1)
			var angle := atan2(p1.y - p0.y, p1.x - p0.x)
			_put(parent, origin, yaw, Vector3(span_len * 1.22, 0.62, depth * 1.06), Vector3(cx, 0.0, 0.0) + mid, angle)

	# spandrel: fill from the arch curve up to the crown, column by column, so there is no hole
	# between the ring and the wall it carries
	var cols := 40
	var col_w := (span + pier * 2.0) / float(cols)
	for i in cols:
		var x := cx - (span + pier * 2.0) * 0.5 + col_w * (float(i) + 0.5)
		var base := spring + _arch_rise(x - cx, span)
		var h := crown - base
		if h <= 0.05:
			continue
		_put(parent, origin, yaw, Vector3(col_w * 1.02, h, depth), Vector3(x, base + h * 0.5, 0.0))

	# merlons: the crown is broken in places, which is what makes it a ruin and not a wall
	var merlon := 0.9
	var gap := 0.8
	var mx := cx - (span + pier * 2.0) * 0.5
	var k := 0
	while mx < cx + (span + pier * 2.0) * 0.5 - merlon:
		if (k % 3) != 2:
			var mh := 0.9 if (k % 2) == 0 else 0.6
			_put(parent, origin, yaw, Vector3(merlon, mh, depth * 1.1), Vector3(mx + merlon * 0.5, crown + mh * 0.5, 0.0))
		mx += merlon + gap
		k += 1


## A gate the street runs through: one tall bay, deep enough to read as a passage.
static func gate_arch(parent: Node3D, origin: Vector3, yaw: float, span: float, spring: float, depth: float, crown: float) -> Array:
	var boxes: Array = []
	_arch_unit(parent, origin, yaw, 0.0, span, spring, depth, crown, 1.15, boxes)
	return boxes


## A run of arches with no roof behind them: the ruin the street turns a corner around.
static func arcade(parent: Node3D, origin: Vector3, yaw: float, bays: int, bay: float, spring: float, depth: float, crown: float, fallen := 1) -> Array:
	var boxes: Array = []
	for i in bays:
		var cx := (float(i) - float(bays - 1) * 0.5) * bay
		if i >= bays - fallen:
			# the last bays came down: piers only, snapped off at knee height
			for sx in [-1.0, 1.0]:
				var x: float = cx + sx * bay * 0.5
				var h := spring * (0.35 + 0.25 * float(i % 2))
				_put(parent, origin, yaw, Vector3(0.9, h, depth), Vector3(x, h * 0.5, 0.0))
				boxes.append(_aabb(origin, yaw, Vector3(0.9, h, depth), Vector3(x, h * 0.5, 0.0)))
			continue
		_arch_unit(parent, origin, yaw, cx, bay - 0.9, spring, depth, crown, 0.9, boxes)
	return boxes


## A wall that has been coming down for a hundred years: a tall end that crumbles away, stubs where
## it fell through, and its own rubble at the foot.
static func broken_wall(parent: Node3D, origin: Vector3, yaw: float, length: float, height: float, depth: float, seed_value: int) -> Array:
	var boxes: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var seg := 1.25
	var n := maxi(int(length / seg), 3)
	var x := -length * 0.5
	for i in n:
		var f := float(i) / float(n - 1)
		var h := height * (1.0 - 0.62 * f) + rng.randf_range(-0.45, 0.35)
		if rng.randf() < 0.13:
			h = rng.randf_range(0.3, 0.7)
		h = maxf(h, 0.3)
		var size := Vector3(seg * 1.03, h, depth)
		var local := Vector3(x + seg * 0.5, h * 0.5, rng.randf_range(-0.07, 0.07))
		_put(parent, origin, yaw, size, local, rng.randf_range(-0.035, 0.035))
		boxes.append(_aabb(origin, yaw, size, local))
		x += seg
	# rubble: blocks that came off the top and stayed where they landed
	for k in 4:
		var size := Vector3(rng.randf_range(0.5, 1.1), rng.randf_range(0.3, 0.6), rng.randf_range(0.4, 0.9))
		var local := Vector3(rng.randf_range(-length * 0.5, length * 0.5), size.y * 0.5, depth * 0.5 + rng.randf_range(0.5, 2.2))
		_put(parent, origin, yaw, size, local, rng.randf_range(-0.25, 0.25))
	return boxes


## A column broken off partway up, its drums slipped, one of them on the ground beside it.
static func column(parent: Node3D, origin: Vector3, yaw: float, height: float, radius: float, seed_value: int) -> Array:
	var boxes: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var drum := 0.85
	var n := maxi(int(height / drum), 2)
	var y := 0.0
	for i in n:
		var size := Vector3(radius * 2.0, drum * 0.96, radius * 2.0)
		var local := Vector3(rng.randf_range(-0.05, 0.05), y + drum * 0.5, rng.randf_range(-0.05, 0.05))
		_put(parent, origin, yaw, size, local, rng.randf_range(-0.02, 0.02))
		boxes.append(_aabb(origin, yaw, size, local))
		y += drum
	# the capital-less stump the last drum left behind
	_put(parent, origin, yaw, Vector3(radius * 2.1, 0.25, radius * 2.1), Vector3(0.0, y, 0.0), rng.randf_range(-0.12, 0.12))
	# fallen drum, lying on its side
	_put(parent, origin, yaw, Vector3(drum, radius * 2.0, radius * 2.0), Vector3(radius * 2.6, radius, radius * 1.4), 0.0)
	boxes.append(_aabb(origin, yaw, Vector3(drum, radius * 2.0, radius * 2.0), Vector3(radius * 2.6, radius, radius * 1.4)))
	return boxes
