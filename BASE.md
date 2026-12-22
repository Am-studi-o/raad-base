# BASE.md — clean Cat Souls base for Raad

This repo is the Cat's Godot 4 Souls-Like Template (v2.0, Unlicense) stripped down to a
playable skeleton: all gameplay code kept, all of the template's own art/audio replaced with
placeholders. Godot **4.8-stable**. Open `project.godot`; main scene is
`demo_level/world_castle.tscn`.

## Where things live

| System | Path |
|---|---|
| Player controller (states, attack, guard/parry, dodge, sprint, ladder, root motion) | `player/player_charbody3D.gd` (`PlayerCharacterBodySoulsBase`) |
| Player animation logic (state machine driver, oneshots, strafe blending) | `player/player_anim_tree.gd` (`AnimationTreeSoulsBase`) |
| Player scene (rig, meshes, mount points, UI, camera, systems) | `player/player_charbody3d.tscn` |
| Camera (spring arm, mouse/joystick look, lock-on look-at, guard zoom) | `cameras/follow_cam/follow_cam_3d.gd` + `follow_cam.tscn` |
| Lock-on / targeting (eye areas, reticle, target groups) | `player/player_targeting_system/` |
| Weapons and gadgets (hand <-> back swap, hitbox windows, hit reports) | `player/equipment_system/` (`equipment_system.gd`, `equipment_object.gd`, `equipment_resource.gd`) |
| Consumables / inventory | `player/item_system/` |
| Health, damage, death | `enemy/health_system.gd` (used by player and enemies) |
| Enemy AI (nav, states, patrol, chase, attacks, ragdoll death) | `enemy/enemy_base_root_motion.gd`, `enemy/enemy_root_anim_tree.gd`, `enemy/enemy_base_root_motion.tscn` |
| Interactables (doors, gates, levers, chests, ladders, spawn sites) | `interactable objects/` |
| Footstep/footfall audio | `player/footfall_system/` |
| Global SFX helper | `audio/SoundFXSystem.gd` |
| UI (health bar, item slot, control card, death card) | `ui/` |
| Touch overlay (mobile) | `ui/touch_controls.gd` (autoload `TouchControls`) |
| Demo level (placeholder art) | `demo_level/world_castle.tscn` |

## How the animation library is wired

- One shared library: `player/animation_libraries/MeleeLib.res` — **121 clips**, each ~79 tracks.
- **Both** the player and the enemy scene reference that single file as the `MeleeLib`
  animation library. Nothing is embedded in the scenes any more (the enemy scene used to carry
  its own 8 MB copy; that copy was removed and it now points at `MeleeLib.res`).
- Track paths are written as `%GeneralSkeleton:<Bone>` (unique-node paths), and the
  AnimationTrees use `root_motion_track = %GeneralSkeleton:Root`. **Any hero model must have a
  Skeleton3D whose unique name is `GeneralSkeleton` and whose 58 bone names match the Manny
  skeleton**, or the clips will not bind. Godot 4.8's BoneMap + SkeletonProfileHumanoid +
  Rest Fixer can retarget a foreign rig, but a 22-bone rig will not drive fingers.
- Enemy tree animation references are library-qualified (`MeleeLib/root-Slash1` etc.). If you
  rename the library, update `enemy/enemy_base_root_motion.tscn`.
- Mount points (BoneAttachment3D): `RightHand` (weapon), `LeftHand` (gadget/item),
  `UpperChest` (sheathed), `Chest`, `Spine` (item storage), `LeftFoot`/`RightFoot` (footsteps).

## What the touch layer touches

`ui/touch_controls.gd` is registered as an autoload in `project.godot`. It:
- draws a virtual stick (bottom-left quadrant) that drives `move_left/right/up/down` through
  `Input.action_press` with analog strength, so `Input.get_vector` in `set_root_move` works;
- turns drags elsewhere into camera yaw/pitch on the `FollowCam` node directly;
- has seven buttons that fire `InputEventAction` on the template's own actions:
  ATK `use_weapon_light`, GRD `use_gadget_light` (hold), DGE `dodge_dash`, JMP `jump`,
  USE `interact`, LCK `strafe_target`, ITM `use_item`;
- sets portrait framing (FOV 80, spring 3.2, shoulder offset 0.15) and landscape framing
  (FOV 75, spring 2.6, offset 0.6);
- lays the buttons out in two columns of four on the right, radius 34, hit-tested by **nearest**
  centre within 1.15x the radius. Never hit-test by "last match" again: with the old spacing the
  JMP and GRD circles overlapped by 10 px and every tap between them fired the wrong action,
  which is what made guard look dead in playtest;
- exposes `button_positions()` so test harnesses and automation press the real centres instead of
  re-deriving the layout formula (that drift is what caused the false "guard is broken" report);
- publishes player state to `window.__raad` on web builds (test hook; delete for production).

Guard/parry diagnostic: run any scene with `--guard-log` to trace every guard event, the state it
arrived in, and the frame the parry window closes:

```
godot --path . --guard-log --resolution 390x844 res://touch_test.tscn
```

`project.godot` sets `input_devices/pointing/emulate_mouse_from_touch=false` — without it a
look-drag also fires a sword swing. The primary attack action was rebound from a mouse
double-click to a single press.

## Test scaffolding (keep it, it is how touch is verified)

- `touch_test.tscn` + `touch_driver.gd` — runs the castle level, injects real
  `InputEventScreenTouch`/`Drag` at a given resolution, and reproduces the guard playtest
  (idle press, 2.5 s hold, 5 s hold) plus a walk for camera framing. Prints state and saves
  screenshots to `/tmp/tt_*.png`. Run it as:
  `godot --path . --guard-log --resolution 390x844 res://touch_test.tscn`
  (needs a display; use xvfb-run on a server).
- `probe.gd` + `probe.tscn` — loads the castle and teleports the player to fixed spots, for
  checking camera framing and enemy placement.

## Exporting

Presets already exist in `export_presets.cfg` (Web + Android) and
`rendering/textures/vram_compression/import_etc2_astc=true` is on. **Godot does not create the
output folder for you**, so make it first:

```
mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html
godot --headless --path . --export-debug Android build/raad.apk
```

Android needs JDK 17 and Android SDK build-tools 36.1.0 + platform 36; point
`export/android/android_sdk_path` and `export/android/java_sdk_path` in the editor settings at
them. Web export is gl_compatibility.

Sizes measured from a fresh clone of this repo:

| Output | Size |
|---|---|
| Web `index.pck` | **6.71 MB** (was 49.4 MB with the template's art) |
| Web `index.wasm` | 30.5 MB (engine, not content) |
| Android debug APK | **32.4 MB**, of which 66.7 MB uncompressed is `libgodot_android.so` |
| Android game payload inside the APK | 6.4 MB uncompressed |

## Still placeholder (replace before shipping)

- `assets/characters/minnyquinn.glb` and `mannyquin.glb` — the template's own low-poly rigs, kept
  only so the 121 clips have a valid `GeneralSkeleton` to play on. **Swap for the Raad hero.**
- Every PNG in `assets/` and `demo_level/gridmap/` is a 64x64 flat colour swatch.
- Every file in `audio/` is 0.05 s of silence with the original filename (references intact).
- `demo_level/world_castle.tscn` — the template's Kenney castle, untextured.
- `ui/panel-border-027.png` — old UI frame.

## Known gaps

- The upstream README says v3.0 will be "a totally different codebase", so this branch is frozen
  at v2.0 and will not receive fixes.
- Portrait framing is tuned (hero sits at ~44% of frame width while walking) but on very tall
  phones the action buttons still overlap the hero's legs; they are drawn at 18% opacity for that
  reason.
- The item slot lives at the top-left under the health bar (moved off the stick's lower-left
  corner). If you restyle the HUD, keep it out of the stick circle (centre 110, height-130, r 74).
- Lock-on requires a target in the `targets` group; the demo level has nine enemy instances.
