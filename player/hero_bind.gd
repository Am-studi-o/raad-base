extends Node
## Rebind the dark-fantasy knight rig to the player's animation system and weapon attachments.
## The shipped rig (knight_manny) and this one have different skeletons and clip names,
## so the clip library is rebuilt from the hero's own clips at load and installed both on the
## AnimationPlayer (the active owner) and on the tree (kept resolvable, currently inactive).

const MAP := {
	"LightIdle": "idle",
	"HeavyIdle": "idle_combat",
	"LightWalking": "walk",
	"LightRunning": "run",
	"Sprint": "sprint",
	"root-LightStrafeL": "walk",
	"root-LightStrafeR": "walk",
	"root-LightStrafeLwalk": "walk",
	"root-LightStrafeRwalk": "walk",
	"root-LightStrafe45L": "walk",
	"root-LightStrafe45R": "walk",
	"root-HeavyStrafeL": "walk",
	"root-HeavyStrafeR": "walk",
	"root-HeavyStrafeLWalk": "walk",
	"root-HeavyStrafeRWalk": "walk",
	"root-HeavyStrafe45L": "walk",
	"root-HeavyStrafe45R": "walk",
	"LightStrafeL": "walk",
	"LightStrafeR": "walk",
	"LightStrafeLwalk": "walk",
	"LightStrafeRwalk": "walk",
	"LightStrafe45L": "walk",
	"LightStrafe45R": "walk",
	"HeavyStrafeL": "walk",
	"HeavyStrafeR": "walk",
	"HeavyStrafeLWalk": "walk",
	"HeavyStrafeRWalk": "walk",
	"HeavyStrafe45L": "walk",
	"HeavyStrafe45R": "walk",
	"HeavyWalking": "walk",
	"HeavyRunning": "run",
	"root-HeavyWalking": "walk",
	"root-HeavyRunning": "run",
	"root-LightWalking": "walk",
	"root-LightRunning": "run",
	"root-Sprint": "sprint",
	"root-Slash1": "attack_slash",
	"root-Slash2": "attack_combo",
	"root-Slash3": "attack_combo_2",
	"root-Stab1": "attack_thrust",
	"root-Heavy1": "attack_overhead",
	"root-Heavy2": "attack_heavy",
	"root-HeavyUppercut": "attack_overhead",
	"root-HeavySpin": "attack_combo_2",
	"root-HeaveyRelease": "attack_heavy",
	"root-SlashL1": "attack_slash",
	"root-SlashUppercut": "attack_overhead",
	"root-SlashRelease": "attack_heavy",
	"Slash1": "attack_slash",
	"Slash2": "attack_combo",
	"Slash3": "attack_combo_2",
	"SlashL1": "attack_slash",
	"SlashUppercut": "attack_overhead",
	"SlashCharge": "guard",
	"SlashRelease": "attack_heavy",
	"Heavy1": "attack_overhead",
	"Heavy2": "attack_heavy",
	"HeavySpin": "attack_combo_2",
	"HeavyUppercut": "attack_overhead",
	"HeavyCharge": "guard",
	"HeavyRelease": "attack_heavy",
	"Stab1": "attack_thrust",
	"ShieldBash": "attack_heavy",
	"LightJumpAttack": "attack_slash",
	"HeavyJumpAttack": "attack_overhead",
	"root-Roll": "roll",
	"root-Roll45L": "roll",
	"root-Roll45R": "roll",
	"root-RollBarrelL": "roll",
	"root-RollBarrelR": "roll",
	"Roll": "roll",
	"Roll45L": "roll",
	"Roll45R": "roll",
	"RollBarrelL": "roll",
	"RollBarrelR": "roll",
	"root-Retreat": "dodge_back",
	"Retreat": "dodge_back",
	"Jump": "jump",
	"root-Jump": "jump",
	"LightFalling": "jump",
	"HeavyFalling": "jump",
	"LandSoft": "idle",
	"LandHard": "idle",
	"Die1": "death",
	"Hurt1": "hit_01",
	"Hurt2": "hit_02",
	"HurtIdle": "hit_01",
	"root-Hurt1": "hit_01",
	"root-Hurt2": "hit_02",
	"Parried": "stagger",
	"root-Parried": "stagger",
	"LadderHurt1": "hit_01",
	"Guarding": "guard",
	"GuardBlocked": "block_react",
	"GuardParry": "parry",
	"UsePotion": "idle",
	"ItemUseFail": "idle",
	"OpenChest": "idle",
	"OpenDoor": "idle",
	"OpenGate": "idle",
	"OpenGeneric": "idle",
	"OpenLeverFloor30Deg": "idle",
	"Spawn": "idle",
	"ThrowLTopOnly": "attack_thrust",
	"ThrowL": "attack_thrust",
	"ThrowR": "attack_thrust",
	"WeaponChange_back": "idle",
	"WeaponChange_hip": "idle",
	"GadgetChange_back": "idle",
	"root-LadderClimbing": "idle",
	"LadderClimbing": "idle",
	"Ladder_idle": "idle",
	"LadderBottom_mount": "idle",
	"LadderTop_dismount": "idle",
	"LadderTop_dismount-jump": "jump",
	"TPose": "idle",
	"Armature|mixamo_com|Layer0": "idle",
}

const HAND := {"RightHand": "hand_r", "UpperChest": "spine_03"}


const SWORD_SCENE := "res://assets/catalog/weapons/bastard_sword.glb"
var _sword: Node3D = null
var _skel: Skeleton3D = null
var _sw_fitted := false
var _tree_drive := false
var _tree_probe := false
var _tree_ready := false
var _ankle_sole := 0.0
var _ground_y := 0.0
var _grounded := false
var _sw_len_local := 0.0
var _sw_scale := 0.0
var _args: Dictionary = {}

func _v3(s: String, d: Vector3) -> Vector3:
	if s == "":
		return d
	var p: PackedStringArray = s.split(",")
	if p.size() < 3:
		return d
	return Vector3(float(p[0]), float(p[1]), float(p[2]))

func _setup_sword(hero: Node3D, skel: Skeleton3D) -> void:
	for mi in hero.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if String(m.name).contains("weapons_0"):
			m.visible = false
			print("[SWORD] hid old weapon mesh ", m.name)
	var ps: PackedScene = load(SWORD_SCENE)
	if ps == null:
		print("[SWORD] missing scene")
		return
	_skel = skel
	_sword = ps.instantiate() as Node3D
	skel.add_child(_sword)
	# The sword is authored in its own units (54.7 long, hilt at +X, tip at -X). Size it against the
	# world scale of the skeleton it hangs from, not against its own local units, or it comes out
	# a centimetre long under a rig that is authored in centimetres.
	var box := AABB(); var first := true
	for mi in _sword.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null: continue
		var b: AABB = m.get_aabb()
		box = b if first else box.merge(b); first = false
	var L: float = max(box.size.x, max(box.size.y, box.size.z))
	_sw_len_local = L
	print("[SWORD] local_len=", snappedf(L, 0.001), " bone=", args_get("sw_back_bone", "chest_013"))
	_sw_fitted = false

## Size the sword against the skeleton's final world scale. Runs after the hero is normalised to 2 m.
func _fit_sword() -> void:
	if _sword == null or _skel == null or _sw_len_local < 0.001:
		return
	## The sword is placed with a world transform, so its own scale alone decides its size.
	var want := float(args_get("sw_len", "1.10"))
	_sw_scale = want / _sw_len_local
	print("[SWORD] fitted local_len=", snappedf(_sw_len_local, 0.001),
		" scale=", snappedf(_sw_scale, 0.00001), " world_len=", snappedf(_sw_len_local * _sw_scale, 0.001))

## Seat the sword from the bone's CURRENT pose and the hero's own axes, every frame. The rig's rest
## pose is not the standing pose (its bones sit at the origin), so a socket computed from the rest
## transform points the blade sideways. Working from the live pose keeps it on the back.
func _sword_tick() -> void:
	if _sword == null or _skel == null or _sw_scale <= 0.0:
		return
	var mode := String(args_get("hero_sword", "auto"))
	var in_hand := mode == "hand" or (mode == "auto" and (_fb_cur.begins_with("attack") or _fb_cur == "guard" or _fb_cur == "idle_combat" or _fb_cur == "parry" or _fb_cur == "block_react"))
	var bn := String(args_get("sw_hand_bone", "R_wrist_041")) if in_hand else String(args_get("sw_back_bone", "chest_013"))
	var bi := _skel.find_bone(bn)
	if bi < 0:
		return
	var bpose: Transform3D = _skel.get_bone_global_pose(bi)
	var skel_xf := _skel.global_transform
	var ax := skel_xf.basis.x.normalized()
	var ay := skel_xf.basis.y.normalized()
	var az := skel_xf.basis.z.normalized()
	var bone_world: Vector3 = skel_xf * bpose.origin
	var want_basis: Basis
	var pos_world: Vector3
	if in_hand:
		## The hand bone's own Y runs wrist -> fingers, so the blade follows it and the grip sits in
		## the palm; the flat of the blade is squared to the hand's Z.
		var hy := (skel_xf.basis * bpose.basis.y).normalized()
		var hz := (skel_xf.basis * bpose.basis.z).normalized()
		var flat := (hz - hy * hz.dot(hy)).normalized()
		want_basis = Basis()
		want_basis.x = -hy
		want_basis.z = flat
		want_basis.y = flat.cross(want_basis.x).normalized()
		pos_world = bone_world + hy * float(args_get("sw_hand_slide", "0.09"))
		var go := _v3(String(args_get("sw_hand_off", "0,0,0")), Vector3.ZERO)
		pos_world += ax * go.x + ay * go.y + az * go.z
	else:
		var up_dir := (ay + ax * 0.12 + az * 0.06).normalized()
		if args_get("sw_back_up", "") != "":
			up_dir = _v3(String(args_get("sw_back_up", "0,1,0")), Vector3.UP).normalized()
		var flat2 := (-az - up_dir * (-az).dot(up_dir)).normalized()
		want_basis = Basis()
		want_basis.x = up_dir
		want_basis.y = flat2.cross(up_dir).normalized()
		want_basis.z = flat2
		var o := _v3(String(args_get("sw_back_off", "0.0,0.30,-0.16")), Vector3(0.0, 0.30, -0.16))
		pos_world = bone_world + ay * o.y + az * o.z + ax * o.x
	_sword.global_transform = Transform3D(want_basis.scaled(Vector3.ONE * _sw_scale), pos_world)


func args_get(k: String, d: String) -> String:
	if _args.has(k):
		return String(_args[k])
	return d

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hero_tree="):
			_tree_drive = a.substr(12) == "1"
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
		if a.begins_with("--hero_at="):
			_hero_at = float(a.substr(10))
		if a.begins_with("--hero_clip="):
			_hero_clip = a.substr(12)
	call_deferred("_bind")

func _bind() -> void:
	var player := get_parent()
	var hero: Node = player.get_node_or_null("knight_manny")
	if hero == null:
		push_warning("[HERO] no hero node")
		return
	var skel: Skeleton3D = null
	for c in hero.find_children("*", "Skeleton3D", true, false):
		skel = c
		break
	if skel == null:
		push_warning("[HERO] no skeleton")
		return
	var ap: AnimationPlayer = null
	for c in hero.find_children("*", "AnimationPlayer", true, false):
		ap = c
		break
	if ap == null:
		push_warning("[HERO] no animation player")
		return
	## weapon mounts follow bones of the new rig
	for n in player.find_children("*", "BoneAttachment3D", true, false):
		var ba := n as BoneAttachment3D
		if not HAND.has(ba.bone_name):
			continue
		ba.external_skeleton = ba.get_path_to(skel)
		ba.use_external_skeleton = true
		ba.bone_name = HAND[ba.bone_name]
		ba.bone_idx = -1
	var body_node := player.get_node_or_null("knight_manny")
	var skel_rel := ""
	if body_node != null:
		skel_rel = String(body_node.get_path_to(skel))
	## skinned meshes must point at the live skeleton
	var fixed := 0
	for mi in player.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.skin != null:
			m.skeleton = m.get_path_to(skel)
			fixed += 1
	print("[HERO] skinned_meshes_fixed=", fixed, " skel=", skel.get_path())
	print("[HERO] body=", body_node, " skel_rel=", skel_rel, " skelpath=", skel.get_path())
	## retarget the hero player's own libraries in place
	if skel_rel != "":
		for ln in ap.get_animation_library_list():
			var l2: AnimationLibrary = ap.get_animation_library(ln)
			for an in l2.get_animation_list():
				var a2: Animation = l2.get_animation(an)
				if a2 == null:
					continue
				for ti2 in a2.get_track_count():
					var tp2: NodePath = a2.track_get_path(ti2)
					var sub2 := String(tp2.get_concatenated_subnames())
					if sub2 != "":
						a2.track_set_path(ti2, NodePath(skel_rel + ":" + sub2))
				if an == "km_walk_forward":
					print("[HERO] track0=", a2.track_get_path(0), " n=", a2.get_track_count(), " len=", a2.length)
	## rebuild the tree's clip library from the hero's own clips
	var lib := AnimationLibrary.new()
	var missing := []
	for want in MAP.keys():
		var src: String = MAP[want]
		if ap.has_animation(src):
			var anim: Animation = ap.get_animation(src).duplicate(true)
			## glTF clips address "Knight_Rig/Skeleton3D:bone"; retarget to the live rig
			for ti in anim.get_track_count():
				var tp: NodePath = anim.track_get_path(ti)
				if String(tp.get_concatenated_subnames()) != "":
					anim.track_set_path(ti, NodePath(skel_rel + ":" + String(tp.get_concatenated_subnames())))
			lib.add_animation(want, anim)
		else:
			missing.append(src)
	## The combat code plays clips by their library path ("MeleeLib/SlashL1"), so the hero library has
	## to sit on the AnimationPlayer under that exact name, not only on the tree.
	var lib2 := AnimationLibrary.new()
	for want2 in lib.get_animation_list():
		lib2.add_animation(want2, lib.get_animation(want2))
	if ap.has_animation_library("MeleeLib"):
		ap.remove_animation_library("MeleeLib")
	var lerr := ap.add_animation_library("MeleeLib", lib2)
	print("[HERO] ap libraries=", ap.get_animation_library_list(), " err=", lerr, " has SlashL1=", ap.has_animation("MeleeLib/SlashL1"))
	var tree := player.get_node_or_null("AnimStateTree") as AnimationTree
	if tree != null:
		tree.root_motion_track = NodePath("")
		if tree.has_animation_library("MeleeLib"):
			tree.remove_animation_library("MeleeLib")
		tree.add_animation_library("MeleeLib", lib)
		## the tree's anim_player/root_node paths were authored for the old rig
		tree.anim_player = tree.get_path_to(ap)
		var body := player.get_node_or_null("knight_manny")
		if body != null:
			tree.root_node = tree.get_path_to(body)
		tree.active = false
		tree.active = true
	var solo := ""
	var l0: AnimationLibrary = null
	for ln0 in ap.get_animation_library_list():
		if String(ln0) == "":
			l0 = ap.get_animation_library(ln0)
	if l0 != null:
		for an0 in l0.get_animation_list():
			if String(an0).ends_with("__inplace"):
				continue
			solo = String(an0)
			break
	if solo != "" and l0 != null and not ap.has_animation(solo + "__inplace"):
		var mip: Animation = ap.get_animation(solo).duplicate(true)
		var killed := 0
		for ti3 in range(mip.get_track_count() - 1, -1, -1):
			if mip.track_get_type(ti3) == Animation.TYPE_POSITION_3D:
				mip.remove_track(ti3)
				killed += 1
		l0.add_animation(solo + "__inplace", mip)
		_solo_clip = solo + "__inplace"
		print("[HERO] solo clip=", solo, " len=", snappedf(mip.length, 0.01), " dropped_position_tracks=", killed)
	_setup_sword(body_node, skel)
	## The player's _ready waits for animation_tree.animation_measured before it unlocks the FREE
	## state. That signal never comes once the hero drives its own clips, so the body stayed STATIC
	## forever and every action button was dead. Release it here.
	_release_static.call_deferred(player)
	_fb_ap = ap
	_fb_tree = tree
	var pb := player as CharacterBody3D
	_fb_body = pb
	print("[HERO] fallback body=", _fb_body)
	print("[HERO] bound clips=", lib.get_animation_list().size(), " missing=", missing, " skel=", skel.name, " ap=", tree.anim_player if tree != null else "-")

## OWNERSHIP, stated once and not contradicted elsewhere: the **AnimationPlayer** is the single owner
## of locomotion and combat. hero_bind chooses the locomotion clip from body speed, player_charbody3D
## plays action clips by name, and the AnimationTree is switched off at exactly one point
## (`_tree_drive`, used by `_physics_process`). The tree is NOT a second source of truth and must not
## be enabled alongside this path. Diagnosis of why the tree cannot take over yet is in
## BRANCH_NOTES.md: all 41 of its animation nodes resolve, but its MovementStates machine parks on
## "Spawn" and a travel() out of it does not move the playback.
var _fb_ap: AnimationPlayer = null
var _fb_tree: AnimationTree = null
var _fb_body: CharacterBody3D = null
var _hero_at := -1.0
## Ground speed each clip was authored for, measured from the Mixamo clip's own hip travel per
## cycle. Playing the clip at body_speed / clip_speed is what keeps the planted foot from skating.
const CLIP_SPEED := {"walk": 1.07, "run": 3.27, "sprint": 5.43}

func _sync_rate(clip: String) -> void:
	if _fb_ap == null:
		return
	var cs: float = CLIP_SPEED.get(clip, 0.0)
	var spd := 0.0
	if _fb_body != null:
		spd = Vector2(_fb_body.velocity.x, _fb_body.velocity.z).length()
		if spd < 0.05:
			spd = float(_fb_body.get("demo_speed"))
	if cs <= 0.0 or spd <= 0.05:
		_fb_ap.speed_scale = 1.0
	else:
		_fb_ap.speed_scale = clampf(spd / cs, 0.35, 2.2)
var _solo_clip := ""
var _hero_clip := ""
var _hero_yaw := 0.0
var _dbg_done := false
var _norm_done := false
var _fb_cur := ""
var _fb_ticks := 0


func _hero_box(hero2: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mm in hero2.find_children("*", "MeshInstance3D", true, false):
		var mi2 := mm as MeshInstance3D
		if mi2.mesh == null or not mi2.visible:
			continue
		## The sword hangs from the chest and its tip reaches below the boots: including it would
		## ground the character on the sword, which is what made it float.
		if _sword != null and _sword.is_ancestor_of(mi2):
			continue
		var b2: AABB = mi2.global_transform * mi2.get_aabb()
		box = b2 if first else box.merge(b2)
		first = false
	return box

func _norm_hero() -> void:
	var hero2 := (get_parent() as Node).get_node_or_null("knight_manny") as Node3D
	if hero2 == null:
		return
	var box := _hero_box(hero2)
	if box.size.y <= 0.01:
		return
	if box.size.y > 3.0 or box.size.y < 1.0:
		hero2.scale = Vector3.ONE * (2.0 / box.size.y)
		box = _hero_box(hero2)
	var pl := get_parent() as CharacterBody3D
	var p := pl.global_position
	## The capsule is the thing that touches the ground, so the sole has to land on the capsule's
	## bottom, not on the body origin (which sits at the capsule's centre).
	var ground_y := p.y
	var cs := pl.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if cs != null and cs.shape is CapsuleShape3D:
		var cap := cs.shape as CapsuleShape3D
		ground_y = (cs.global_transform * Vector3(0.0, -cap.height * 0.5, 0.0)).y
		print("[HERO] capsule h=", snappedf(cap.height, 0.001), " r=", snappedf(cap.radius, 0.001),
			" shape_y=", snappedf(cs.global_position.y, 0.001), " bottom=", snappedf(ground_y, 0.001),
			" body_origin=", snappedf(p.y, 0.001))
	var before := box.position.y
	hero2.global_position.y += ground_y - box.position.y
	var yw := float(args_get("hero_yaw", "0"))
	if yw != 0.0:
		hero2.rotation_degrees.y = yw
	var after := _hero_box(hero2)
	_ground_y = ground_y
	var bl := _skel.find_bone("L_anke_04")
	var br := _skel.find_bone("R_anke_09")
	if bl >= 0 and br >= 0:
		var yl := (_skel.global_transform * _skel.get_bone_global_pose(bl).origin).y
		var yr := (_skel.global_transform * _skel.get_bone_global_pose(br).origin).y
		_ankle_sole = minf(yl, yr) - after.position.y
		_grounded = true
	print("[HERO] normalized scale=", hero2.scale, " height=", snappedf(after.size.y, 0.01),
		" sole_before=", snappedf(before, 0.001), " sole_after=", snappedf(after.position.y, 0.001),
		" ground=", snappedf(ground_y, 0.001), " ankle_to_sole=", snappedf(_ankle_sole, 0.001))

## Rotations-only retarget keeps the hips at the target's rest height, so the swing pose can lift the
## whole body off the ground. Every frame the visual is shifted so the LOWEST ankle sits back on the
## capsule bottom: the body follows the planted foot instead of floating above it.
func _ground_hero() -> void:
	if not _grounded or _skel == null:
		return
	var hero2 := (get_parent() as Node).get_node_or_null("knight_manny") as Node3D
	if hero2 == null:
		return
	var bl := _skel.find_bone("L_anke_04")
	var br := _skel.find_bone("R_anke_09")
	if bl < 0 or br < 0:
		return
	var yl := (_skel.global_transform * _skel.get_bone_global_pose(bl).origin).y
	var yr := (_skel.global_transform * _skel.get_bone_global_pose(br).origin).y
	var lowest := minf(yl, yr) - _ankle_sole
	hero2.global_position.y += _ground_y - lowest

func _fb_ready() -> void:
	if _fb_ap == null:
		return
	if _hero_at >= 0.0 and not _dbg_done:
		_dbg_done = true
		var hero2 := (get_parent() as Node).get_node_or_null("knight_manny") as Node3D
		var box2 := AABB()
		var first2 := true
		if hero2 != null:
			for mm in hero2.find_children("*", "MeshInstance3D", true, false):
				var mi2 := mm as MeshInstance3D
				if mi2.mesh == null:
					continue
				var b2: AABB = mi2.global_transform * mi2.get_aabb()
				box2 = b2 if first2 else box2.merge(b2)
				first2 = false
		var cam2 := get_viewport().get_camera_3d()
		print("[HERO] aabb=", box2, " hero_origin=", hero2.global_position if hero2 != null else Vector3.ZERO,
			" hero_scale=", hero2.global_transform.basis.get_scale() if hero2 != null else Vector3.ONE,
			" player=", (get_parent() as Node3D).global_position,
			" cam=", cam2.global_position if cam2 != null else Vector3.ZERO)
	if not _norm_done:
		_norm_done = true
		_norm_hero()
	if not _sw_fitted:
		_sw_fitted = true
		_fit_sword()
	_sword_tick()
	_ground_hero()
	if _hero_clip != "" and _fb_ap.has_animation(_hero_clip):
		if _fb_cur != _hero_clip:
			_fb_cur = _hero_clip
			_fb_ap.play(_hero_clip, 0.0)
		if _hero_at >= 0.0:
			_fb_ap.seek(_hero_at, true)
			_fb_ap.pause()
		else:
			_sync_rate(_hero_clip)
		return
	## While an action clip (attack, hurt, death) owns the body, the locomotion selection must not
	## stomp on it - that is what made the attack button appear to do nothing.
	if _fb_body != null and bool(_fb_body.get("busy")):
		return
	if _fb_ap.has_animation("walk"):
		var spd0 := 0.0
		if _fb_body != null:
			spd0 = Vector2(_fb_body.velocity.x, _fb_body.velocity.z).length()
		var want0 := "idle"
		if spd0 > 2.2:
			want0 = "run"
		elif spd0 > 0.15:
			want0 = "walk"
		if want0 != _fb_cur and _fb_ap.has_animation(want0):
			_fb_cur = want0
			_fb_ap.play(want0, 0.25)
		_sync_rate(_fb_cur)
		return
	if _solo_clip != "" and _fb_ap.has_animation(_solo_clip):
		if not _fb_ap.is_playing():
			_fb_ap.play(_solo_clip, 0.0)
		if _hero_at >= 0.0:
			_fb_ap.seek(_hero_at, true)
			_fb_ap.pause()
		return
	var spd := 0.0
	if _fb_body != null:
		spd = Vector2(_fb_body.velocity.x, _fb_body.velocity.z).length()
	var want := "idle"
	if spd > 4.2:
		want = "km_run_forward"
	elif spd > 0.15:
		want = "km_walk_forward"
	if want != _fb_cur and _fb_ap.has_animation(want):
		_fb_cur = want
		_fb_ap.play(want, 0.25)

func _physics_process(_delta: float) -> void:
	if _fb_ap == null:
		return
	## The hero's clip library now answers every control name, so the shipped AnimationTree drives the
	## character again instead of being detached: locomotion, blend spaces and one-shots all run
	## through the tree, which is what makes the controls and the animation agree.
	## OWNERSHIP (single owner, stated): the AnimationPlayer owns both locomotion and combat. hero_bind
	## picks the locomotion clip by body speed and player_charbody3D plays action clips by name; the
	## AnimationTree is switched OFF here and is not a second source of truth. The tree is not used
	## because its blend graph was authored for the old rig's clip set and holds a static pose with
	## this one - see BRANCH_NOTES.md. Do not layer a third path on top.
	if _fb_tree != null and _tree_drive:
		_fb_ticks += 1
		if _fb_ticks < 3:
			return
		if not _tree_ready:
			_tree_ready = true
			print("[HERO] tree active=", _fb_tree.active)
			## The state machine parks on "Spawn" and no code ever travels out of it, which is why the
			## tree looked frozen. Send it into the melee movement sub-tree once, explicitly.
			var pbm = _fb_tree.get("parameters/MovementStates/playback")
			if pbm != null:
				var want_state := String(args_get("tree_state", "SLASH_tree"))
				pbm.travel(want_state)
				print("[HERO] tree travelled to ", want_state, " current=", pbm.get_current_node())
		_housekeeping()
		return
	if _fb_tree != null:
		_fb_ticks += 1
		if _fb_ticks > 3:
			_fb_tree.active = false
		elif _fb_tree.active:
			return
	_fb_ready()


func _release_static(player: Node) -> void:
	await get_tree().create_timer(0.6).timeout
	var pl := player as CharacterBody3D
	if pl == null:
		return
	var st = pl.get("current_state")
	print("[HERO] state before release=", st)
	if int(st) != 0:
		pl.set("current_state", 0)
		print("[HERO] state forced to FREE=", pl.get("current_state"))


func _housekeeping() -> void:
	if not _norm_done:
		_norm_done = true
		_norm_hero()
	if not _sw_fitted:
		_sw_fitted = true
		_fit_sword()
	_sword_tick()
	_ground_hero()
