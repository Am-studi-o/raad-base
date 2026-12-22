# Enemy material set (PBR)

Six enemies, one material set each. All sources CC0, no attribution needed.

```
assets/enemies/<name>/albedo.png     1024x1024, sRGB
assets/enemies/<name>/normal.png     1024x1024, OpenGL (+Y up), linear
assets/enemies/<name>/roughness.png  1024x1024, linear, white = rough
assets/enemies/<name>/ao.png         1024x1024, linear (missing for commander, see below)
```

| folder | source (CC0) | material | metallic | roughness | normal strength |
|---|---|---|---|---|---|
| `knight` | ambientCG Metal046B | blackened steel plate | 0.85 | 0.30 to 0.50 | 1.0 |
| `archer` | ambientCG Leather030 | dark brown leather | 0.0 | 0.62 to 0.80 | 1.0 |
| `commander` | Poly Haven quatrefoil_jacquard_fabric | faded crimson cloth | 0.0 | 0.80 to 0.92 | 1.0 |
| `soldier_a` | ambientCG Chainmail002 | dark mail | 0.90 | 0.38 to 0.55 | 1.0 |
| `soldier_b` | Poly Haven poly_wool_herringbone | dark wool cloth | 0.0 | 0.82 to 0.94 | 1.0 |
| `hound` | Poly Haven curly_teddy_natural | dark shaggy fur | 0.0 | 0.85 to 0.97 | 1.0 |

The roughness maps are already stretched into the ranges above, so the material's roughness multiplier can stay at 1.0. Normal maps were amplified so the relief reads at game distance.

`soldier_a` and `soldier_b` are placeholders for the two unnamed human enemies. Rename the folders to the real model names, nothing inside depends on the folder name.

## Why the enemies look black, and what to change

A model that renders as a black silhouette is almost never missing a texture. In practice it is one of these:

1. **Metallic 1.0 with nothing to reflect.** A metal surface has almost no diffuse response; it only shows what it reflects. With no sky, no ReflectionProbe and no ambient light, a fully metallic material renders black no matter how good the albedo is. Fix: metallic 0.85 for plate and mail, plus a ReflectionProbe or a sky in the environment, or a low ambient term.
2. **Albedo near zero.** If the old material was a flat dark colour, the mesh has no response to light at all. The albedos here sit around 0.25 to 0.37 luminance on purpose: dark enough for dark fantasy, bright enough to catch a torch.
3. **Unlit or unshaded material.** If the imported material came in as unshaded/emission-only, nothing lights it.

The numbers above are chosen so the six enemies separate from each other: steel is grey and semi-glossy, mail is grey and brighter in the highlights, leather is warm brown and matte, cloth is matte and reads by silhouette, fur is matte with a broken edge. Under a torch, the roughness difference is what makes them read as different materials rather than six grey lumps.

## Tiling

These are tileable material sets, not per-model atlases. That is deliberate: a per-model atlas needs the actual meshes and a UV bake, which is the next step if the art director wants unique wear per character.

For tiling on a character: 1 tile is roughly 0.5 m of surface. Scale the UVs so the grain does not swim when the model animates, and if the model has no usable UVs, project in world or object space in the shader instead of relying on the UV layout.

## Sources

- ambientCG (ambientcg.com), CC0: Metal046B, Leather030, Chainmail002
- Poly Haven (polyhaven.com), CC0: quatrefoil_jacquard_fabric, poly_wool_herringbone, curly_teddy_natural

Albedos were graded (dark fantasy palette, faded crimson, dark fur) and roughness maps remapped per material. Normal maps are the original CC0 maps, amplified. `ao.png` for `commander` is absent because the source has no height or AO channel; fabric has little self-occlusion, so leave it white.
