class_name HitStop
extends RefCounted
## A global, very short freeze on impact. This is what makes a hit feel like it connected instead
## of passing through: the world stops for ~60 ms and then resumes.
##
## It is counted, not toggled: two hits landing on the same frame must not have the second one
## restoring the time scale while the first one is still holding it.

static var _depth := 0

## Freeze the tree for `seconds` of real time. Safe to call from anywhere; the caller does not
## need to await it.
static func freeze(tree: SceneTree, seconds: float, scale: float = CombatConfig.HITSTOP_SCALE) -> void:
	if tree == null or seconds <= 0.0:
		return
	_depth += 1
	Engine.time_scale = clampf(scale, 0.01, 1.0)
	# ignore_time_scale: the freeze itself must run in real time, otherwise it freezes its own clock
	await tree.create_timer(seconds, true, false, true).timeout
	_depth = maxi(_depth - 1, 0)
	if _depth == 0:
		Engine.time_scale = 1.0

## Used by tests and by the death screen: never leave the game running in slow motion.
static func reset() -> void:
	_depth = 0
	Engine.time_scale = 1.0
