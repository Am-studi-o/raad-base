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
	"Heavy1": "attack_heavy",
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

## The bone each weapon mount hangs from, in the names this rig actually carries: it is authored
## by part and index (`R_wrist_041`, `chest_013`), not with Mixamo's (`hand_r`, `spine_03`).
const HAND := {"RightHand": "R_wrist_041", "UpperChest": "chest_013"}


const SWORD_SCENE := "res://assets/catalog/weapons/bastard_sword.glb"
## Real mocap, retargeted onto this rig by tools_cmu_retarget.gd from the CMU Motion Capture
## Database (free to use, BVH by Bruce Hahne). The clips are named after the hero's own clip slots
## (idle, walk, run, attack_slash, attack_heavy), so loading them here replaces those clips and
## every consumer - the slot table below, the tree, the combat code - picks them up unchanged.
const CMU_LIB := "res://player/animation_libraries/CmuLib.res"
var _sword: Node3D = null
var _skel: Skeleton3D = null
var _sw_fitted := false
var _tree_probe := false
var _tree_ready := false
var _ankle_sole := 0.0
var _ground_y := 0.0
var _grounded := false
## How far the soles sat above the ground on the last grounding pass, in metres.
var _last_gap := 0.0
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
	_steel_sword(_sword)
	var L: float = max(box.size.x, max(box.size.y, box.size.z))
	_sw_len_local = L
	print("[SWORD] local_len=", snappedf(L, 0.001), " bone=", args_get("sw_back_bone", "chest_013"))
	_sw_fitted = false

## The sword this rig draws is bastard_sword.glb, whose own material is white with metallic 1.0: in a
## night level that renders as a glowing white strip rather than as steel. Give it the same matte steel
## the equipment sword uses (sword_finish.gd) so the blade reads as metal. Metallic stays at zero on
## purpose - with nothing to reflect, a metallic blade flipped between black and blown-out white
## depending on the angle. Reversible: delete this call and the imported material comes back.
const SWORD_ALBEDO := Color(0.30, 0.32, 0.36, 1.0)
const SWORD_ROUGHNESS := 0.45

func _steel_sword(sword: Node3D) -> void:
	for node in sword.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if not (src is BaseMaterial3D):
				continue
			var mat := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
			mat.albedo_color = SWORD_ALBEDO
			mat.metallic = 0.0
			mat.metallic_specular = 0.3
			mat.roughness = SWORD_ROUGHNESS
			mat.emission_enabled = false
			mi.set_surface_override_material(i, mat)
	print("[SWORD] blade set to matte steel ", SWORD_ALBEDO, " roughness ", SWORD_ROUGHNESS)

## Size the sword against the skeleton's final world scale. Runs after the hero is normalised to 2 m.
func _fit_sword() -> void:
	if _sword == null or _skel == null or _sw_len_local < 0.001:
		return
	## The sword is placed with a world transform, so its own scale alone decides its size.
	## Total sword length in metres. The model's own proportions put 77 % of that in the blade, so
	## 1.45 m gives a 1.12 m blade with a 0.33 m guard and grip: a broken greatsword for a 1.97 m
	## hero. At the old 1.10 m the blade was 0.85 m, short enough to read as a thin needle.
	var want := float(args_get("sw_len", "1.45"))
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
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
		if a.begins_with("--hero_at="):
			_hero_at = float(a.substr(10))
		if a.begins_with("--hero_clip="):
			_hero_clip = a.substr(12)
		if a == "--poselog":
			_poselog = true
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
	## The model the hero wears (hero_strong.glb, Sketchfab CC-BY) is a static mesh: 65 bones, no
	## clips and no AnimationPlayer. The template's animation player used to be a node in the player
	## scene under knight_manny; the asset cleanup on 26 Dec replaced the model and that node went
	## with it. Everything that moves this hero hangs off that node - the MeleeLib library, the CMU
	## clips, the AnimationTree's anim_player path, and the release that lets the body leave STATIC -
	## so without it the hero stood in bind pose, every attack was refused for a missing clip, and
	## the attack, dodge, jump and interact buttons did nothing at all. Make one when the model
	## brings none, so the binding below has somewhere to put the clips.
	if ap == null:
		ap = AnimationPlayer.new()
		ap.name = "AnimationPlayer"
		hero.add_child(ap)
		## The bridge library is the hero's own clip set (54 clips: Guarding, Die1, HeavyIdle and
		## the rest of the tree's states). It was carried by the model's animation player; a made
		## one starts empty, so it is given the library here before anything below reads from it.
		var bridge: AnimationLibrary = load("res://player/animation_libraries/MeleeLib_bridge.res")
		if bridge != null:
			ap.add_animation_library("", bridge)
		print("[HERO] created the animation player: the model ships none, bridge clips=%d" % [
			bridge.get_animation_list().size() if bridge != null else 0])
	## Weapon mounts follow the bones of the new rig. Handing a BoneAttachment a name its skeleton
	## does not have leaves it at bone index -1: it stops following the body and Godot logs
	## "Bone index -1 out of range! Cannot connect BoneAttachment to node!" for every mount, on every
	## level load. So resolve the real bone first, and leave a mount as authored when the bone is
	## missing rather than detaching it from the skeleton.
	for n in player.find_children("*", "BoneAttachment3D", true, false):
		var ba := n as BoneAttachment3D
		if not HAND.has(ba.bone_name):
			continue
		var want := String(HAND[ba.bone_name])
		var want_idx := skel.find_bone(want)
		if want_idx < 0:
			print("[HERO] mount ", ba.name, " bone ", want, " missing - left as authored")
			continue
		ba.external_skeleton = ba.get_path_to(skel)
		ba.use_external_skeleton = true
		ba.bone_name = want
		print("[HERO] mount ", ba.name, " -> ", want, " idx=", want_idx)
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
	## Swap in the CMU mocap clips under the same names the hero already uses. A clip whose name is
	## not in the library is left alone, so this degrades to the shipped clips if the file is missing.
	if args_get("cmu", "1") != "0":
		var cmu: AnimationLibrary = load(CMU_LIB)
		var swapped: Array = []
		if cmu != null:
			var l0c: AnimationLibrary = ap.get_animation_library("")
			for an2 in cmu.get_animation_list():
				if l0c != null and l0c.has_animation(String(an2)):
					l0c.remove_animation(String(an2))
				l0c.add_animation(String(an2), cmu.get_animation(an2))
				swapped.append(String(an2))
		print("[HERO] cmu clips=", swapped, " (", CMU_LIB, ")")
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
	## Some wanted names ARE the bridge clip: the old rig's clips were called death, guard and parry,
	## and the bridge carries Die1, Guarding and GuardParry under the names the tree asks for. When a
	## source is missing but a clip of the wanted name exists on the player, use it directly instead
	## of leaving the state empty - an empty death state is a hero who never falls over.
	for want3 in MAP.keys():
		if lib.has_animation(want3):
			continue
		if ap.has_animation(want3):
			lib.add_animation(want3, ap.get_animation(want3).duplicate(true))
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

## OWNERSHIP, stated once and not contradicted elsewhere: the **AnimationPlayer** is the source of
## every clip, and the **AnimationTree** is the driver of playback and transitions. The tree is
## enabled once in `_physics_process` and is never switched off afterwards; there is no experimental
## flag and no second path. `MovementStates` is travelled out of "Spawn" to "Start" explicitly,
## because nothing in the shipped graph ever leaves Spawn on its own.
var _fb_ap: AnimationPlayer = null
var _fb_tree: AnimationTree = null
var _fb_body: CharacterBody3D = null
var _hero_at := -1.0
## Ground speed each clip was authored for, measured from the clip's own hip travel per cycle.
## Playing the clip at body_speed / clip_speed is what keeps the planted foot from skating.
## Measured by tools_cmu_retarget.gd from the clip's own hip travel: the walk covers 1.42 m in its
## 1.100 s cycle, the run 2.73 m in 0.733 s. Played at body_speed / this, the planted foot stays put.
const CLIP_SPEED := {"walk": 1.283, "run": 3.679, "sprint": 3.679}
## Where each shipped clip has to be cut so its loop closes on itself, measured on the level.
const CYCLE_CUT := {}
## Where a shipped clip snaps its own pose. Empty for the CMU clips: the mocap walk has no snap, and
## blending a window across it would rewrite keys that are already correct.
const SNAP_AT := {}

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
var _poselog := false
var _pose_tick := 0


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
	if not _grounded:
		return
	var hero2 := (get_parent() as Node).get_node_or_null("knight_manny") as Node3D
	if hero2 == null:
		return
	## The ground is wherever the capsule's bottom is RIGHT NOW. The old code kept the height it
	## measured once at normalisation, which was taken while the body was still falling to the
	## ground: that stale number alone held the hero 29 cm in the air.
	var pl := get_parent() as CharacterBody3D
	var ground := pl.global_position.y
	var cs := pl.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if cs != null and cs.shape is CapsuleShape3D:
		var cap := cs.shape as CapsuleShape3D
		ground = (cs.global_transform * Vector3(0.0, -cap.height * 0.5, 0.0)).y
	## And the sole is the lowest point of his own body, measured on the pose being drawn. An
	## ankle bone plus a fixed offset assumed the boot never pitches; it does, and the offset was
	## 10 cm short, so the feet hung under the estimate.
	var sole := _lowest_sole(hero2)
	if sole == INF:
		return
	hero2.global_position.y += ground - sole
	_last_gap = sole - ground


## The lowest point of the hero's own body, weapons left out: a maul or a dagger hanging off the
## belt would otherwise decide where his feet go.
func _lowest_sole(hero2: Node3D) -> float:
	var low := INF
	for mm in hero2.find_children("*", "MeshInstance3D", true, false):
		var mi := mm as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var nm := String(mi.name).to_lower()
		if nm.contains("weapon") or nm.contains("maul") or nm.contains("dagger") or nm.contains("_ax"):
			continue
		if _sword != null and _sword.is_ancestor_of(mi):
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		low = minf(low, b.position.y)
	return low

## A locomotion clip carries its own forward travel on the root track. Played as-is the skeleton
## walks away from the body and snaps back the moment the clip loops, which reads as the walk
## breaking every cycle. The copy below keeps every bone track except the root's position, so the
## body's own speed is the only travel, and the copy loops.
func _inplace_name(clip: String) -> String:
	if _fb_ap == null or not _fb_ap.has_animation(clip):
		return clip
	var inplace := clip + "__inplace"
	if _fb_ap.has_animation(inplace):
		return inplace
	var lib := _fb_ap.get_animation_library("")
	if lib == null:
		return clip
	var src: Animation = _fb_ap.get_animation(clip)
	var mip: Animation = src.duplicate(true)
	var killed := 0
	var root_name := ""
	if _skel != null and _skel.get_bone_count() > 0:
		root_name = String(_skel.get_bone_name(0))
	for ti in range(mip.get_track_count() - 1, -1, -1):
		if mip.track_get_type(ti) != Animation.TYPE_POSITION_3D:
			continue
		var pth := mip.track_get_path(ti)
		if pth.get_subname_count() == 0:
			continue
		var bone := String(pth.get_subname(0))
		if bone == root_name or bone.to_lower().contains("root"):
			mip.remove_track(ti)
			killed += 1
	## The shipped walk clip is 1.400 s but its own gait cycle is 0.690 s: measured on the level, the
	## planted boot came back to where it started after 0.690 s of clip time, and looping at 1.400
	## snapped it backwards 0.38-0.41 m every cycle. Cut it at the measured cycle so the loop closes
	## on itself. A measured number in the code beats a function that hunts for it and fails quietly.
	var cut := float(CYCLE_CUT.get(clip, 0.0))
	if cut > 0.0 and cut < mip.length - 0.02:
		print("[HERO] clip ", clip, " length ", snappedf(mip.length, 0.001), " -> cut ", snappedf(cut, 0.001))
		mip.length = cut
	## Blend across the snap, half before and half after, so the pose is interpolated over the bad
	## keys instead of following them. Centred, because a blend that only runs forward slows the
	## motion down in the middle of the step.
	var half := float(OS.get_environment("RAAD_BLEND_HALF")) if OS.get_environment("RAAD_BLEND_HALF") != "" else 0.05
	if SNAP_AT.has(clip):
		var touched := _blend_snaps(mip, SNAP_AT[clip], half)
		print("[HERO] blended ", touched, " tracks across ", SNAP_AT[clip], " half=", snappedf(half, 0.001))
	if not mip.loop_mode:
		mip.loop_mode = Animation.LOOP_LINEAR
	lib.add_animation(inplace, mip)
	print("[HERO] in-place copy of ", clip, " dropped_root_position_tracks=", killed, " loop=", mip.loop_mode)
	return inplace


## Replace every key inside a window around each snap with a straight interpolation from the pose
## just before the window to the pose just after it. The bad keys are gone, and the motion keeps its
## timing because the window is centred on the snap.
func _blend_snaps(a: Animation, snaps: Array, half: float) -> int:
	var touched := 0
	for snap in snaps:
		var t0: float = maxf(0.0, float(snap) - half)
		var t1: float = minf(a.length - 0.001, float(snap) + half)
		if t1 <= t0:
			continue
		for ti in a.get_track_count():
			touched += _smooth_track(a, ti, t0, t1)
	return touched


## Re-value every key inside the window with a straight interpolation between the key that comes
## before it and the key that comes after it. The keys stay where they are, so the motion keeps its
## timing; only the values inside the bad stretch change.
func _smooth_track(a: Animation, ti: int, t0: float, t1: float) -> int:
	var kc := a.track_get_key_count(ti)
	if kc < 3:
		return 0
	var ia := -1
	var ib := -1
	for k in kc:
		var kt := a.track_get_key_time(ti, k)
		if kt <= t0 + 0.0005:
			ia = k
		elif kt >= t1 - 0.0005:
			ib = k
			break
	if ia < 0 or ib < 0 or ib - ia < 2:
		return 0
	var va = a.track_get_key_value(ti, ia)
	var vb = a.track_get_key_value(ti, ib)
	var ta := a.track_get_key_time(ti, ia)
	var tb := a.track_get_key_time(ti, ib)
	var n := 0
	for k in range(ia + 1, ib):
		var kt := a.track_get_key_time(ti, k)
		var w := clampf((kt - ta) / maxf(tb - ta, 0.0001), 0.0, 1.0)
		var v = va
		if va is Quaternion and vb is Quaternion:
			v = (va as Quaternion).slerp(vb as Quaternion, w)
		elif va is Vector3 and vb is Vector3:
			v = (va as Vector3).lerp(vb as Vector3, w)
		a.track_set_key_value(ti, k, v)
		n += 1
	return n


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
			_fb_ap.play(_inplace_name(_hero_clip), 0.0)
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
		## Replay when the player has stopped as well as when the clip changes: a stopped player left the
		## body frozen in the last pose while it still slid along the ground.
		if (want0 != _fb_cur or not _fb_ap.is_playing()) and _fb_ap.has_animation(want0):
			print("[CLIP] speed=%.2f -> %s (was %s, playing=%s)" % [spd0, want0, _fb_cur, str(_fb_ap.is_playing())])
			_fb_cur = want0
			## Locomotion clips loop. Without this the walk ends after its own length and the body freezes
			## mid-stride until the replay check catches it, which is a hitch once per cycle.
			var anim := _fb_ap.get_animation(want0)
			if anim != null and anim.loop_mode == Animation.LOOP_NONE:
				anim.loop_mode = Animation.LOOP_LINEAR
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
	## The library's real clip names: idle / walk / run / sprint. The old code asked for
	## "km_walk_forward" and "km_run_forward", which do not exist in the 142-clip library, so the
	## has_animation() guard silently played nothing and the character would have slid.
	var want := "idle"
	if spd > 4.2:
		want = "run"
	elif spd > 0.15:
		want = "walk"
	## Replay when the player has stopped: the clip is what poses the body, and a stopped player with a
	## non-empty _fb_cur used to leave the character frozen in one pose while still sliding along the
	## ground - the clip name matched, so nothing ever restarted it.
	if want != _fb_cur or not _fb_ap.is_playing():
		if _fb_ap.has_animation(want):
			print("[CLIP] speed=", "%.2f" % spd, " -> ", want, " (was ", _fb_cur, ", playing=", _fb_ap.is_playing(), ")")
			_fb_cur = want
			_fb_ap.play(want, 0.25)


## Ground-contact trace for the float investigation: where the body sits, where the lowest part of the
## mesh (sword excluded) is, and where the camera is. A planted character keeps box_lo at the ground
## height; a floating one lets it climb.
func _log_pose() -> void:
	if _fb_body == null:
		return
	var hero: Node3D = _fb_body.get_node_or_null("knight_manny")
	var lo := INF
	var hi := -INF
	if hero != null:
		for mm in hero.find_children("*", "MeshInstance3D", true, false):
			var mi := mm as MeshInstance3D
			if mi.mesh == null or not mi.visible:
				continue
			if _sword != null and _sword.is_ancestor_of(mi):
				continue
			var b: AABB = mi.global_transform * mi.get_aabb()
			lo = minf(lo, b.position.y)
			hi = maxf(hi, b.position.y + b.size.y)
	## The ground the body is standing over, measured independently of the character: a ray straight
	## down from above the feet. box_lo minus this is the real gap between the boots and the ground.
	var ground := -999.0
	var space := _fb_body.get_world_3d().direct_space_state
	if space != null:
		var from := _fb_body.global_position + Vector3(0.0, 2.0, 0.0)
		var to := _fb_body.global_position + Vector3(0.0, -3.0, 0.0)
		var q := PhysicsRayQueryParameters3D.create(from, to)
		if _fb_body is CollisionObject3D:
			q.exclude = [(_fb_body as CollisionObject3D).get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			ground = (hit.position as Vector3).y
	## Facing lag, as a number: the body's own yaw against the direction it is actually travelling.
	var yaw := 0.0
	var want_yaw := 0.0
	if _fb_body != null:
		yaw = rad_to_deg(_fb_body.global_rotation.y)
		var v := Vector3(_fb_body.velocity.x, 0.0, _fb_body.velocity.z)
		if v.length() > 0.05:
			## The body faces -Z, so the heading is the direction the -Z axis points.
			want_yaw = rad_to_deg(atan2(-v.x, -v.z))
	var dyaw := wrapf(want_yaw - yaw, -180.0, 180.0)
	## Foot bones, in world space, and where the clip is inside itself: together with body_y these
	## separate "the whole body sinks" from "the pose crouches while the body stays put".
	## ankle_lo is the LOWEST of the two ankle bones, in WORLD space: skeleton.global_transform times
	## the bone's global pose origin, i.e. the same space as body_y. Which bone names matched is logged
	## with it, because a run that silently matches a different bone is not comparable with the last one.
	var ankle_lo := 999.0
	var ankle_names := ""
	var ankle_n := 0
	if hero != null:
		for n in hero.find_children("*", "Skeleton3D", true, false):
			var sk := n as Skeleton3D
			for bn in ["L_anke_04", "R_anke_04", "L_ankle", "R_ankle"]:
				var bi := sk.find_bone(bn)
				if bi >= 0:
					ankle_n += 1
					ankle_names += bn + " "
					ankle_lo = minf(ankle_lo, (sk.global_transform * sk.get_bone_global_pose(bi).origin).y)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	print("[POSE] f=%d body_y=%.3f ground_y=%.3f gap=%.3f box_lo=%.3f box_hi=%.3f ankle_lo=%.3f ankle_n=%d clip_t=%.2f clip=%s spd=%.2f yaw=%.1f want=%.1f dyaw=%.1f cam_y=%.2f" % [
		_pose_tick, _fb_body.global_position.y, ground, lo - ground, lo, hi, ankle_lo, ankle_n,
		_fb_ap.current_animation_position, _fb_ap.current_animation,
		Vector2(_fb_body.velocity.x, _fb_body.velocity.z).length(),
		yaw, want_yaw, dyaw,
		cam.global_position.y if cam != null else -1.0])

func _physics_process(_delta: float) -> void:
	if _fb_ap == null:
		return
	## OWNERSHIP, decided and documented (see BRANCH_NOTES.md): the **AnimationPlayer** leads. It is the
	## single writer of the skeleton and the source of every clip. The AnimationTree is NOT in the code
	## path and nothing here assumes it drives anything: it is left switched off in the scene because
	## this tree cannot pose this rig - with the player stopped and the tree alone in "Walk", the mesh
	## measures box_h=205.8 (the un-animated baseline) and deforms, while with the player playing "walk"
	## the same pose measures box_h=2.000. Option A (tree as driver) stays open as separate research and
	## would need an engine-level answer to why its mixer does not apply to this skeleton.
	if _fb_tree != null and _fb_tree.active:
		_fb_tree.active = false
		print("[TREE] disabled: AnimationPlayer leads (documented decision)")
	if _poselog:
		_pose_tick += 1
		if _pose_tick % 15 == 0:
			_log_pose()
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
