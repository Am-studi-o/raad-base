class_name RaadSpec
extends RefCounted
## Single source of truth, ported 1:1 from the Unity project (Am-studi-o/raad-unity, branch stage1-night).
## Combat numbers come from Assets/_Project/Scripts/Core/CombatNumbers.cs and PlaceholderNumbers.cs;
## the village grid comes from Assets/_Project/Editor/Level/VillageSpec.cs. Nothing here is invented:
## values the Unity spec marks as placeholders keep that mark here.

# ---------------- player vitals ----------------
const PLAYER_MAX_HEALTH := 100.0
const PLAYER_HITSTUN := 0.25
const PLAYER_POST_HIT_IFRAMES := 0.45

# ---------------- stamina ----------------
const STAMINA_MAX := 100.0
const STAMINA_REGEN_PER_SECOND := 25.2
const STAMINA_REGEN_DELAY := 0.6

# ---------------- light attack ----------------
const LIGHT_DAMAGE := 10.0
const LIGHT_DAMAGE_FRAME := 0.32
const LIGHT_RECOVERY := 0.39
const LIGHT_TOTAL := 0.71
const LIGHT_STAMINA := 12.0

# ---------------- heavy attack ----------------
const HEAVY_DAMAGE := 24.0
const HEAVY_DAMAGE_FRAME := 0.33
const HEAVY_RECOVERY := 0.41
const HEAVY_TOTAL := 0.74
const HEAVY_STAMINA := 30.0

# ---------------- dodge ----------------
const DODGE_TOTAL := 0.433
const DODGE_DISTANCE := 2.32
const DODGE_IFRAME_START := 0.067
const DODGE_IFRAME_END := 0.350
const DODGE_STAMINA := 18.0
const DODGE_COOLDOWN := 0.40

# ---------------- movement ----------------
const WALK_SPEED := 4.0        # placeholder: PlaceholderNumbers.WalkSpeed (the spec gives no walk speed)
const SPRINT_SPEED := 10.0     # [M] CombatNumbers.SprintSpeed
const GRAVITY := -19.62
const JUMP_VELOCITY := 5.4     # placeholder: the Unity slice has no jump, this port adds one for the touch HUD
## NOTE: declared and never read anywhere in the project. The player's turn is the slerp factor
## in player_charbody3D.rotate_player(). Kept in step with it: 12 -> 16 is the same third faster.
const TURN_RATE := 16.0

# ---------------- reach (placeholder, PlaceholderNumbers) ----------------
const ATTACK_RANGE := 2.0
const ATTACK_HALF_ANGLE_DEG := 60.0

# ---------------- enemy (placeholder, PlaceholderNumbers.EnemyHitPoints) ----------------
const ENEMY_HIT_POINTS := 30.0
const ENEMY_HITSTUN := 0.24
const ENEMY_DAMAGE := 10.0
const ENEMY_ATTACK_RANGE := 2.2
const ENEMY_ATTACK_WINDUP := 0.45
const ENEMY_ATTACK_INTERVAL := 1.6
const ENEMY_SIGHT := 18.0
const ENEMY_SPEED := 2.6

# ---------------- camera (placeholder, ThirdPersonCameraRig) ----------------
const CAM_DISTANCE := 5.6
const CAM_HEIGHT := 1.8
const CAM_MIN_DISTANCE := 0.8
const CAM_FOLLOW_SHARPNESS := 12.0
const CAM_LOOK_HEIGHT := 1.2
const CAM_LOOK_AHEAD := 0.6

# ---------------- village grid (VillageSpec.cs) ----------------
const POCKET_CLEARANCE := 4.0
const STREET_CLEARANCE := 0.8
const GROUND_SIZE := 320.0
const GROUND_CENTER := Vector3(40.0, 0.0, 20.0)
# the main street, clear of every house collider: the old origin put the player inside a building
# and the physics lifted him onto its roof
const PLAYER_START := Vector3(14.0, 0.0, 1.0)

# ---------------- the village footprint ----------------
## The walls of the world, as (x, z). The camera may not leave them: outside the walls there is no
## geometry at all, and a player who sees that void reads the game as broken. One source for both
## the walls themselves and the camera clamp.
const MAP_MIN := Vector2(-32.0, -16.0)
const MAP_MAX := Vector2(100.0, 48.0)

const STREETS := [
	{"name": "Main street", "a": Vector3(-28, 0, 0), "b": Vector3(96, 0, 0), "half": 3.2, "kind": 0},
	{"name": "Mill row", "a": Vector3(-28, 0, 13), "b": Vector3(96, 0, 13), "half": 2.4, "kind": 1},
	{"name": "Hall row", "a": Vector3(-28, 0, 26), "b": Vector3(96, 0, 26), "half": 2.0, "kind": 1},
	{"name": "Hall approach", "a": Vector3(9, 0, 39), "b": Vector3(70, 0, 39), "half": 2.6, "kind": 1},
	{"name": "East street", "a": Vector3(90, 0, -12), "b": Vector3(90, 0, 44), "half": 2.5, "kind": 1},
	{"name": "West turn", "a": Vector3(-10, 0, 13), "b": Vector3(-10, 0, 26), "half": 2.3, "kind": 1},
	{"name": "Hall turn", "a": Vector3(70, 0, 26), "b": Vector3(70, 0, 39), "half": 2.3, "kind": 1},
	{"name": "Cross street A", "a": Vector3(20, 0, -12), "b": Vector3(20, 0, 44), "half": 2.2, "kind": 1},
	{"name": "Cross street B", "a": Vector3(52, 0, -12), "b": Vector3(52, 0, 30), "half": 2.2, "kind": 1},
	{"name": "Mill alley", "a": Vector3(36, 0, 0), "b": Vector3(36, 0, 26), "half": 1.5, "kind": 2},
	{"name": "Pocket alley", "a": Vector3(68, 0, 0), "b": Vector3(68, 0, 26), "half": 1.5, "kind": 2},
	{"name": "West gap", "a": Vector3(8, 0, 0), "b": Vector3(8, 0, 13), "half": 1.5, "kind": 2},
	{"name": "Bell alley", "a": Vector3(-20, 0, 13), "b": Vector3(-20, 0, 26), "half": 1.5, "kind": 2},
]

## The horizontal streets bow by up to 3.2 m at the middle of the town and come back to zero at
## both ends, so the town reads as something that grew along a path instead of a printed grid, and
## the cross streets still meet the rows where they always did.
static func street_bow(x: float) -> float:
	var t := clampf((x + 28.0) / 124.0, 0.0, 1.0)
	return 3.2 * sin(t * PI)


const SQUARE_CENTER := Vector3(32, 0, 13)
const SQUARE_HALF := Vector2(6, 6)

const POCKETS := [
	{"name": "Pocket 1 - the burning lane", "center": Vector3(61, 0, 0), "size": Vector2(10, 14)},
	{"name": "Pocket 2 - the market square", "center": Vector3(65, 0, 13), "size": Vector2(12, 15)},
	{"name": "Pocket 3 - the mill yard", "center": Vector3(-3, 0, 13), "size": Vector2(12, 16)},
	{"name": "Pocket 4 - the gate quarter", "center": Vector3(38, 0, 26), "size": Vector2(12, 16)},
	{"name": "Pocket 5 - the last street", "center": Vector3(47, 0, 39), "size": Vector2(12, 16)},
]

const ROUTE := [
	Vector3(0, 0, 0),
	Vector3(90, 0, 0),
	Vector3(90, 0, 13),
	Vector3(-10, 0, 13),
	Vector3(-10, 0, 26),
	Vector3(70, 0, 26),
	Vector3(70, 0, 39),
	Vector3(-20, 0, 39),
]

const HOUSE_PIECES := ["House_1", "House_2", "House_3", "House_4", "Inn", "Blacksmith"]
const PROP_PIECES := ["Barrel", "Crate", "Cart", "Fence", "MarketStand_1", "Hay", "Bench_1", "Bags"]
const LANDMARK_PIECES := ["Bell_Tower", "Mill", "Gazebo", "Blacksmith"]
