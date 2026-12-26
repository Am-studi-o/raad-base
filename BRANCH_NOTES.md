# phase-b-combat — review snapshot

Branch cut from `ec9c0d4` (the current worktree state). **Not merged. Not built. Not published.**
The live branch is untouched.

## What is done and tested

- **Hero rig**: Strong Knight (`assets/catalog/strong/hero_strong.glb`), 65 bones, 24 animation clips
  retargeted world-space from Mixamo (FBX parsed by `fbxparse.py`, baked by `retarget3.py`).
- **Grounding**: the visual is placed on the capsule bottom (capsule h 1.75, r 0.4, bottom == body
  origin) and re-grounded every frame so the lowest ankle sits on it. The sword is excluded from the
  measurement box — including it grounded the character on the sword tip and made it float 0.34 m.
- **Foot lock**: `_setup_foot_ik` now resolves this rig's bone names (`L_leg_02` / `L_knee_03` /
  `L_anke_04`) as well as the Unreal names. Before, it silently found no bones and did nothing.
- **Locomotion cadence**: playback rate = body speed / the clip's own stride speed
  (walk 1.07 m/s, run 3.27 m/s, sprint 5.43 m/s, measured from each clip's hip travel).
- **Sword**: 1.10 m, on the back out of combat, in the right hand for attack / guard / combat idle.
  The socket is recomputed every frame from the bone's live pose (the rig's rest pose is not the
  standing pose, so a rest-derived socket pointed the blade sideways).
- **Controls**: all 117 control names in `hero_bind.MAP` now resolve to a real clip (`missing=[]`).
- **Dead buttons fixed**: the player was stuck in STATIC because `_ready` awaited
  `animation_tree.animation_measured`, which never fires after the hero swap. Every action button was
  dead. Released explicitly after binding.
- **Attack animation fixed**: `attack()` plays `MeleeLib/SlashL1`; the AnimationPlayer only had that
  library as `RT`, so the clip never resolved. Installed as `MeleeLib` too.
- **Swing direction fixed**: the strike cone used `+basis.z` (backwards in Godot), so a swing could
  never land on what the hero faced. Now `-basis.z`.
- **Combat proof** (from `touch_test`, real input events, timestamps in ms):
  `attack START t=10751 → strike LANDS t=11815 → damage 25 (hp 100→75)`; second swing 75→50; a third
  press while busy is refused (`attack BLOCKED busy=true`). One hit per swing, only inside the window.

## Review round 1 — all five points verified against the code and against a run

1. **Damage without animation — was REAL, now impossible.** `_measure_attack_clip()` returned silently
   when the clip was absent and `attack()` scheduled the strike from the stale `anim_length`. It now
   returns bool and `attack()` refuses. Proof: with `ATTACK_CLIP` pointed at a non-existent name the
   run logs five `attack REFUSED: clip ... is missing` and **zero damage to the enemy**.
2. **Split animation ownership — was REAL.** Decision: **the AnimationPlayer owns locomotion and
   combat.** hero_bind picks the locomotion clip, player_charbody3D plays action clips, and the
   AnimationTree is switched off at a single documented point. No third path.
3. **Two damage paths — REAL but only one fires.** Real run: every enemy damage line came from
   `source=cone` (t=12108, 16198, 19453 — 25 each, three swings, three hits, one per swing).
   `source=sword_area` never fired. Not proven that the Area3D path could not double-count if it did.
4. **Foot lock — REAL, two defects.** `_dbg_lockh[side].append(...)` was duplicated (double-counted
   bookkeeping) and `_update_foot_lock` gated on `_b_ft[0] < 0`, i.e. the LEFT foot only, so a missing
   left bone disabled both feet. Both fixed; this rig resolves `L_leg_02 / L_knee_03 / L_anke_04`.
5. **Docs drift — REAL.** BASE.md pointed at `demo_level/world_castle.tscn` in three places; the
   project's main scene is `demo_level/village.tscn`. Corrected.

## Round 2

- **Sword damage is 20** (`CombatConfig.SWORD_DAMAGE`), five hits kill a 100 hp enemy.
- **Double-damage proof, both paths in the same frame on the same enemy:**
  ```
  DMG hp_before_two_paths=60
  [HIT] hit() on EnemyBase2 ACCEPTED lock_left=-2.049s
  [HIT] t=18112 damage APPLIED 20 to EnemyBase2 hp=60->40
  [HIT] hit() on EnemyBase2 BLOCKED lock_left=0.400s dead=false
  DMG hp_after_two_paths=40
  ```
  Two hit attempts, one deduction, exactly 20. A normal swing logs `source=cone ... dmg=20` and
  `damage APPLIED 20 ... hp=100->80`.
- **Single owner stated** in hero_bind.gd, and the old comment claiming the tree "produces no
  playback, so locomotion falls back" is gone.
- **Why the AnimationTree freezes — measured, not guessed:** the tree has 41 animation nodes and
  **all 41 resolve** (`tree.get_animation("MeleeLib/Sprint")` etc. all non-null; the earlier
  "missing=41" was a bad check against the library's flat keys instead of the tree's path lookup).
  The MovementStates playback sits on state **`Spawn`**, and `travel("SLASH_tree")` does not move it:
  `[HERO] tree travelled to SLASH_tree current=Spawn`. So the tree is not missing clips — it never
  leaves its initial state.

## Health tiers (per creature, not hard-coded)

`enemy/enemy_stats.gd` (`EnemyStats` Resource) carries `max_health`, damage, speed, detect range,
attack range and cooldown. `enemy_base_root_motion.gd` reads them on `_ready` when a `stats` resource
is set. Two resources exist: `enemy/stats_troll_small.tres` (100 hp) and
`enemy/stats_path_strong.tres` (500 hp). Bosses are left open.

Proof with `SWORD_DAMAGE = 20`:
```
RESULT small troll start_hp=100 hits_to_kill=5 dead=true
RESULT path brute  start_hp=500 hits_to_kill=25 dead=true
```

## Round 3 — real test enemy + combat numbers

**Test enemy: the Cave Troll.** The model IS in this branch at
`assets/enemies/troll/troll.glb`, so a clone is self-contained and runnable: the branch carries
`hero_strong.glb`, `bastard_sword.glb` and `troll.glb`. It is the Sketchfab model bceb1cb4..., its OWN
117-bone skeleton and its OWN eight clips (`idle, idle_break, walk, run, attack1, attack2,
take_damage, death`). Not a reskin, not a mannequin, not a renamed copy of another set.
`enemy/troll_enemy.gd` + `enemy/troll_enemy.tscn`, 100 hp from `enemy/stats_troll_small.tres`,
detection 12 m, attack range 2.2 m, cooldown 1.8 s, damage lands at 45 % into the swing.
**Temporary test enemy only — it is not the approved stage-1 creature design.**

**Sword numbers:** normal 20 (`CombatConfig.SWORD_DAMAGE`), heavy 25
(`CombatConfig.HEAVY_SWORD_DAMAGE`, real `MeleeLib/Heavy1` clip via `use_weapon_strong`).
The player's strike time is now derived from `CombatConfig.HIT_WINDOW_START/END`
(`swing_strike_at = midpoint`, clamped into the window) instead of the old hardcoded 0.45.

**Mandatory tests, against the real Troll, one run:**
```
[HIT] attack START len=1.783 strike_at=0.892 (window 0.35-0.65)
[TROLL] damage 20 hp=80            <- normal attack, once
[TROLL] damage 20 hp=60            <- second normal attack
DMG hp_before_two_paths=60
[TROLL] damage 20 hp=40            <- path 1
[TROLL] hit BLOCKED lock_left=0.400 <- path 2, same frame, refused
DMG hp_after_two_paths=40          <- exactly 20 deducted
HEAVY hp_before=40
[HIT] heavy START clip=MeleeLib/Heavy1 len=1.150 strike_at=0.575 dmg=25
[TROLL] damage 25 hp=15            <- heavy, once, 25
[TROLL] damage 20 hp=0
[TROLL] died                       <- death on reaching zero
```
The hurt lock was MISSING on the new troll at first and the double-path test caught it (two hits,
40 deducted). Fixed with a 0.4 s `CombatConfig.HURT_LOCK` per creature, then re-run: one deduction.

## What is open

- **AnimationTree does not drive the hero.** It is detached and locomotion runs on direct clip
  playback. With `--hero_tree=1` the character freezes in a static pose. This violates the
  "use AnimationTree" constraint and is the main open item.
- **No gameplay video yet.** Screenshots of the button tests exist; a video does not.
- **Strafe / ladder / parry** have no dedicated clips: the 8 strafe states play `walk`, the ladder
  states play `idle`, and `parry` uses Mixamo `Great_Sword_Blocking_2`.

## Not to be trusted yet

- Enemy AI still runs on the Manny placeholder; there are no creature models in this branch.
- The `--demo` capture harness in `world/village_level.gd` and `touch_driver.gd` are test tools, not
  gameplay code.
- `assets/catalog/` raw download packs (2.6 GB) are NOT in this branch; only the two assets this work
  authored (`strong/hero_strong.glb`, `weapons/bastard_sword.glb`) are included.

## Decision: the AnimationTree is not in the code path (AnimationPlayer leads)

Evidence (same scene, same speed 1.10 m/s, only the AnimationPlayer's clip differs):

| AnimationPlayer | Tree state | Visual result | body AABB height |
|---|---|---|---|
| playing `walk` | `Walk` | correct, feet on the ground | 2.000 m |
| playing `idle` | `Walk` | mesh deforms, camera inside body | 205.826 m |
| stopped        | `Walk` | mesh deforms, camera inside body | 205.826 m |

- The tree's state machine does transition (Start -> Idle -> Walk logged), and it is active=true and
  stays active, but the skeleton follows the AnimationPlayer: with the player stopped the tree alone
  leaves the mesh at the un-animated baseline (205.826 m) and it deforms.
- The shipped graph also has no edges at all: 100 states, 29 blend nodes, `transitions=0`,
  `connections=0` in `player/player_charbody3d.tscn`. `Start`/`End` are reserved pseudo-states, so
  "Spawn -> Start" cannot be added (the engine refuses it).

Decision: the AnimationPlayer is the single writer of the skeleton and the source of every clip. The
AnimationTree node stays in the scene but is switched off; no code assumes it drives anything.
Making the tree the driver (option A) remains open as separate research: it would need an
engine-level answer to why its mixer does not apply to this rig's skeleton.

Also fixed here: the locomotion selection asked for `km_walk_forward` / `km_run_forward`, which do
not exist in the 142-clip library (real names: `idle`, `walk`, `run`, `sprint`). The
`has_animation()` guard meant it silently played nothing.

## Decision: a troll that is released by distance comes back at full health

The field keeps thirty positions and only instantiates the two to four nearest ones (activate 16 m,
deactivate 23 m, so a creature on the boundary cannot flicker). Releasing a creature frees it, which
means the next activation builds it fresh with its full health pool.

This is accepted behaviour, chosen by the user over the two alternatives (remember the health on the
position marker, or never release a creature that has been wounded). Recorded here so it reads as a
decision and not as an oversight. If it is ever revisited, the cheapest route is to keep
`{health, dead}` on the marker and reapply it when the creature is rebuilt.
