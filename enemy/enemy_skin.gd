extends Node3D
## Gives every surface of the enemy body one PBR material from assets/enemies.
## Metallic stays at or below 0.45 on purpose: with only a dark sky to reflect, a material close
## to a pure metal renders as a black silhouette no matter how good its albedo is.
##
## The material is duplicated once per enemy, so the red hit flash (flash()) only ever tints the
## body that was actually struck instead of every crow in the village.

@export var skin : StandardMaterial3D

var _material : StandardMaterial3D
var _flash_left := 0.0

func _ready() -> void:
	if skin == null:
		return
	_material = skin.duplicate() as StandardMaterial3D
	if _material == null:
		return
	_material.emission_enabled = false
	## Night readability, in the same terms as the hero's sword and shield: a near-metal surface with
	## only a dark sky to reflect renders black, so cap the metal, keep the roughness in a range that
	## catches a torch, lift the diffuse a little and give the edge a rim. Emission stays off: the red
	## hit flash is the only thing that is allowed to glow.
	_material.metallic = minf(_material.metallic, 0.3)
	_material.roughness = clampf(_material.roughness, 0.5, 0.8)
	_material.rim_enabled = true
	_material.rim = 0.65
	_material.rim_tint = 0.4
	## Warmer than the hero, not just brighter: at the same brightness a silver enemy and a silver
	## hero read as the same thing. The red channel stays, blue comes down about a sixth.
	## Dark iron instead of a bright silver mannequin: the enemy has to read as a threat at
	## torch distance, not as a white prop. Diffuse drops hard, the rim keeps the silhouette legible.
	_material.albedo_color = Color(0.30, 0.28, 0.26)
	for node in find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, _material)
	set_process(false)


## Tint the body red for `seconds`. Called by the brain on every hit that lands.
func flash(seconds: float) -> void:
	if _material == null:
		return
	_material.emission_enabled = true
	_material.emission = CombatConfig.FLASH_COLOR
	_material.emission_energy_multiplier = CombatConfig.FLASH_ENERGY
	_flash_left = maxf(seconds, 0.0)
	set_process(true)


func is_flashing() -> bool:
	return _flash_left > 0.0


func _process(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left -= delta
	if _flash_left > 0.0:
		return
	if _material != null:
		_material.emission_enabled = false
	set_process(false)
