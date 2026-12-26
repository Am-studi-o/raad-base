extends SceneTree
## Build the name bridge: an AnimationLibrary called MeleeLib whose entries are hero_strong's own 24
## clips renamed onto the 55 slots the player's AnimationTree asks for. Nothing in the game changes
## until the scene points at this file.

const BODY := "res://assets/catalog/strong/hero_strong.glb"
const OUT := "res://player/animation_libraries/MeleeLib_bridge.res"

const SLOTS := ["Die1", "GadgetChange_back", "GuardBlocked", "GuardParry", "Guarding", "HeavyFalling",
	"HeavyIdle", "HeavyJumpAttack", "Hurt1", "ItemUseFail", "Jump", "LadderHurt1", "LandHard", "LandSoft",
	"LightFalling", "LightIdle", "LightJumpAttack", "LightRunning", "LightWalking", "OpenChest", "OpenDoor",
	"OpenGate", "OpenGeneric", "OpenLeverFloor30Deg", "ShieldBash", "SlashL1", "Spawn", "Sprint",
	"ThrowLTopOnly", "UsePotion", "WeaponChange_back", "root-Heavy1", "root-Heavy2", "root-HeavyRunning",
	"root-HeavyStrafe45L", "root-HeavyStrafe45R", "root-HeavyStrafeL", "root-HeavyStrafeLWalk",
	"root-HeavyStrafeR", "root-HeavyStrafeRWalk", "root-HeavyStrafeRWalk45L", "root-HeavyStrafeRWalk45R",
	"root-HeavyWalk", "root-Light1", "root-Light2", "root-LightRunning", "root-LightStrafe45L",
	"root-LightStrafe45R", "root-LightStrafeL", "root-LightStrafeR", "root-LightStrafeRWalk",
	"root-LightWalk", "root-LightWalk45L", "root-LightWalk45R"]


func _initialize() -> void:
	var n: Node = load(BODY).instantiate()
	get_root().add_child(n)
	var ap: AnimationPlayer = n.find_children("*", "AnimationPlayer", true, false)[0]
	var src := AnimationLibrary.new()
	for nm in ap.get_animation_list():
		src.add_animation(String(nm), ap.get_animation(nm))
	print("[BR] source clips=%d" % src.get_animation_list().size())
	var out := AnimationLibrary.new()
	var used: Dictionary = {}
	for slot in SLOTS:
		var pick := _pick(String(slot), src.get_animation_list())
		if pick == "":
			continue
		out.add_animation(String(slot), src.get_animation(pick))
		used[pick] = true
	var err := ResourceSaver.save(out, OUT)
	print("[BR] saved %s err=%d slots=%d of %d" % [OUT, err, out.get_animation_list().size(), SLOTS.size()])
	var unused: Array = []
	for nm2 in src.get_animation_list():
		if not used.has(String(nm2)):
			unused.append(String(nm2))
	print("[BR] source clips not used: %s" % str(unused))
	quit(0)


func _pick(slot: String, have: PackedStringArray) -> String:
	var base := slot.trim_prefix("root-")
	var want := ""
	if base.contains("Idle"):
		want = "idle_combat" if base.begins_with("Heavy") else "idle"
	elif base.contains("Walking") or base.contains("Walk"):
		want = "walk"
	elif base.contains("Sprint"):
		want = "sprint"
	elif base.contains("Running"):
		want = "run"
	elif base.contains("JumpAttack") or base.contains("Jump"):
		want = "jump"
	elif base.contains("Falling"):
		want = "jump"
	elif base.contains("Die"):
		want = "death"
	elif base.contains("Hurt"):
		want = "hit_01"
	elif base.contains("Parry"):
		want = "parry"
	elif base.contains("Blocked"):
		want = "block_react"
	elif base.contains("Guard"):
		want = "guard"
	elif base.contains("Heavy1") or base.contains("Light1"):
		want = "attack_heavy"
	elif base.contains("Heavy2") or base.contains("Light2"):
		want = "attack_combo_2"
	elif base.contains("Slash"):
		want = "attack_slash"
	elif base.contains("Land"):
		want = "roll"
	elif base.contains("ShieldBash"):
		want = "attack_thrust"
	elif base.contains("Strafe"):
		want = "walk"
	else:
		want = "idle"
	if have.has(want):
		return want
	if have.has("idle"):
		return "idle"
	return ""
