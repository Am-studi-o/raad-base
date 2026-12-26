# Credits

Attribution for third-party assets in this project. Every entry must name the asset, its author, its
licence and the page it came from. An asset whose model name or description carries another game's or
studio's IP does not go in the build, whatever licence the uploader tagged it with.

## In the build

**Strong Knight** — the player hero (`assets/catalog/strong/hero_strong.glb`, with the untouched
download beside it as `strong_knight.glb`).
- Author: DJMaesen (https://sketchfab.com/bumstrum)
- Licence: CC-BY-4.0
- Source: https://sketchfab.com/3d-models/strong-knight-9d912e0fedb44b619fbd2a083bbf174f
- Published: 2018-01-25
- File: `assets/catalog/strong/hero_strong.glb`
- Where this comes from: the GLB's own asset block states it — `asset.extras.author`
  "DJMaesen (https://sketchfab.com/bumstrum)", `asset.extras.license` "CC-BY-4.0", `asset.extras.title`
  "Strong Knight", `asset.extras.source` the page above, and `asset.generator` "Sketchfab-12.66.0". The
  page itself shows the same author, the same CC Attribution licence and the description "gameready
  rigged knight model".
- Changes made here, which the credit must say: the mesh is re-scaled to 2.00 m and grounded on the
  capsule; the arm swing is damped and the clavicle swing cut to 35% in the attack clips; the file
  carries its own 24 clips under the model's own names (idle, idle_combat, walk, ...).
- Nothing in the file or the page says it came from an AI generator.

**Troll** — the creature used as the test enemy and the 30-strong field.
- Author: SJunior3d
- Licence: CC Attribution (Creative Commons Attribution)
- Source: https://sketchfab.com/models/bceb1cb47186457c8571a23e6aff1b8e
- Published: 2018-04-03
- File: `assets/enemies/troll/troll.glb`

**Brother Knight**
- Author: Vasian-Digital3D
- Licence: CC Attribution
- Source: https://sketchfab.com/models/af70e26acb5146a9abf88d2cf59cc8b2
- File: `assets/catalog/brother/CREDITS.txt`

**Noto Naskh Arabic** — the interface font (`assets/fonts/NotoNaskhArabic-Regular.ttf`). The title
screen and its buttons are Arabic; Godot's built-in font has no Arabic glyphs and drew empty boxes.
- Author: The Noto Project Authors (https://github.com/notofonts/arabic)
- Licence: SIL Open Font License 1.1 (https://openfontlicense.org)
- Source: https://github.com/google/fonts/tree/main/ofl/notonaskharabic

## Not permitted in any build

Kept out on provenance grounds, not on licence wording:

- "The Elder Scrolls Blades Ogre" by OrangeSauceu — Bethesda IP.
- "The Elder Scrolls Blades Cave Troll" by OrangeSauceu — Bethesda IP.
- "Silver Dragonkin (Mir4)" by Doctor A. — Wemade IP.

They may be used as blockout placeholders only, and never in anything that leaves the project.

## Pipelines — what produced each file

Every model gets its pipeline recorded here when it is added. The string below is what the file's own
`asset.generator` field says; "no provenance fields" means the file carries no author, licence or
source, so the pipeline is all we know.

| Files | `asset.generator` | Provenance fields |
| --- | --- | --- |
| `catalog/strong/hero_strong.glb`, `strong_knight.glb` | Sketchfab-12.66.0 | author, licence, source, title |
| `enemies/troll/troll.glb` | Sketchfab-12.68.0 | author, licence, source, title |
| `catalog/weapons/bastard_sword.glb` | Sketchfab-16.27.0 | author, licence, source, title |
| `catalog/crow-*.glb` (5 files) | Mac Local SDK Test Run | none |
| `village/*`, `village_kit/*`, `fantasy/*`, `characters/cat_*.glb` | FBX2glTF v0.9.7 | none |
| `characters/hero_raad.glb`, `knight_manny.glb` | instinct-rig | none (this project's own rig output) |
| `weapons/RAAD_HeroSword_v2.glb`, `RAAD_KiteShield_LOD1.glb` | Khronos glTF Blender I/O v3.6.28 | none |
| `catalog/goblin.glb`, `catalog/dfk_knight.glb`, `catalog/anim/knight_anims.glb` | Khronos glTF Blender I/O v5.2.41 | none |
| `characters/npc_villager.glb` | Khronos glTF Blender I/O v4.5.49 | none |
| `characters/hero_t.glb`, `hero_v2/v3/v4.glb` | Khronos glTF Blender I/O v5.4.4 | none |
| `characters/hero_*.glb`, `ht_*.glb` | Khronos glTF Blender I/O v4.2.83 | none |
| `characters/mannyquin.glb`, `minnyquinn.glb` | Khronos glTF Blender I/O v4.1.63 | none |
| `templateweapons.glb` | Khronos glTF Blender I/O v4.0.44 | none |

No file in the repository records an AI-generation pipeline: no asset block contains Tripo, Hunyuan3D,
TRELLIS, Meshy or similar. The only three files that state an author and a licence are the three
Sketchfab downloads listed under "In the build".
