class_name CombatConfig
extends RefCounted
## Every combat number for the Godot slice, in one place, so a designer can retune the fight
## without opening a scene or a script.
##
## These are the numbers the current brief gives. They deliberately replace the placeholder enemy
## values still sitting in world/spec.gd (ENEMY_HIT_POINTS 30, ENEMY_DAMAGE 10, ENEMY_SPEED 2.6,
## ENEMY_SIGHT 18, ENEMY_ATTACK_INTERVAL 1.6): that file is the 1:1 port of the Unity slice and the
## village still reads its world data from it, so it is left alone rather than half-edited.

# ---------------- vitals ----------------
const DEFAULT_MAX_HEALTH := 100
const PLAYER_MAX_HEALTH := 100
const ENEMY_MAX_HEALTH := 100

# ---------------- damage ----------------
## One light sword swing.
const SWORD_DAMAGE := 20
## A heavy attack is a different, slower swing and hits harder. 25 is the number he set.
const HEAVY_SWORD_DAMAGE := 25
## One crow swing.
const ENEMY_DAMAGE := 12

# ---------------- hero reach ----------------
## How far in front of the hero a swing reaches, and how wide the arc is. These are the port's own
## reach numbers from world/spec.gd (ATTACK_RANGE 2.0, ATTACK_HALF_ANGLE_DEG 60), with the reach
## opened slightly so a swing that starts at the edge of the range still connects.
const ATTACK_REACH := 2.2
const ATTACK_HALF_ANGLE_DEG := 60.0

# ---------------- enemy senses and movement ----------------
## The enemy notices the hero inside this radius (metres).
const DETECT_RANGE := 12.0
## Walking chase speed (metres per second).
const CHASE_SPEED := 2.2
## Inside this radius the enemy stops and swings.
const ATTACK_RANGE := 2.2
## Seconds between the start of one attack and the start of the next.
const ATTACK_COOLDOWN := 1.4
## Extra slack on the damage check, so a swing that starts at the edge of the range still lands.
const ATTACK_REACH_SLACK := 0.6

# ---------------- attack timing ----------------
## The damage window, as a fraction of the attack clip: the blade is only live between these two
## points, so a swing that is still winding up cannot hurt anyone.
const HIT_WINDOW_START := 0.35
const HIT_WINDOW_END := 0.65
## Used only if the attack clip cannot be measured.
const ATTACK_LENGTH_FALLBACK := 0.9

# ---------------- reactions ----------------
## How long the enemy is locked in its hurt reaction (and cannot attack again).
const HURT_TIME := 0.35
## Minimum gap between two hits the enemy can take (stops one swing registering twice).
const HURT_LOCK := 0.4

# ---------------- hit feedback ----------------
## Red flash on the struck body.
const FLASH_TIME := 0.1
const FLASH_COLOR := Color(1.0, 0.18, 0.12, 1.0)
const FLASH_ENERGY := 1.2
## Push back, in metres, and how long the push takes.
const KNOCKBACK := 0.3
const KNOCKBACK_TIME := 0.12
## Freeze the whole world for a moment on impact, so the hit has weight.
const HITSTOP_TIME := 0.06
const HITSTOP_SCALE := 0.08

# ---------------- death ----------------
## The body stays on the ground this long, then disappears.
const DEATH_DESPAWN := 3.0
## How long to wait for a death clip before forcing the body onto its side.
const DEATH_CLIP_GRACE := 0.35

# ---------------- enemy health bar ----------------
## Height above the enemy's origin (its feet) where the floating bar sits.
const ENEMY_BAR_HEIGHT := 1.9
const ENEMY_BAR_WIDTH := 96.0
