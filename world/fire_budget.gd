class_name RaadFireBudget
extends Node
## Runs only the nearest fires. A street can hold a dozen torches; the GPU pays for four.

## Six on a desktop, four on a phone: every burning torch is a shadowless point light, and the
## fragment cost of a point light is what the Mali pays for, not the flame particles.
const LIMIT := 4
const LIMIT_DESKTOP := 8

var camera: Camera3D
var limit := LIMIT


func _ready() -> void:
	# the bench sweeps the budget: how many flickering point lights the frame can actually pay for
	var env := OS.get_environment("RAAD_FIRE_LIMIT")
	if env != "":
		limit = int(env)
	elif not (OS.has_feature("mobile") or OS.has_feature("web")):
		limit = LIMIT_DESKTOP


## On a phone the budget is not a guess: if the frame cannot hold 30 fps with the lights on, it drops
## a light at a time. Flames and sparks stay, the point light goes, because that is the part the Mali
## pays for per pixel.
var _acc := 0.0
var _frames := 0
var _watch := true


func _adaptive(delta: float) -> void:
	if not (OS.has_feature("mobile") or OS.has_feature("web")):
		return
	_acc += delta
	_frames += 1
	if _frames < 90:
		return
	var fps := float(_frames) / maxf(_acc, 0.001)
	_acc = 0.0
	_frames = 0
	if fps < 26.0 and limit > 0:
		limit -= 1
		print("[FIRE] %.1f fps: torch lights cut to %d" % [fps, limit])


func _process(_delta: float) -> void:
	_adaptive(_delta)
	if camera == null:
		camera = get_viewport().get_camera_3d()
		if camera == null:
			return
	var here := camera.global_position
	## A fire that belonged to a level that has since been freed stays in the static list, and the
	## sort used to reach for its global_position every frame - a stream of errors on any scene
	## change. Prune first, then sort what is still alive.
	var sorted: Array = []
	for f0 in RaadFire.all:
		if is_instance_valid(f0):
			sorted.append(f0)
	RaadFire.all.assign(sorted)
	sorted.sort_custom(func(a, b): return a.global_position.distance_to(here) < b.global_position.distance_to(here))
	for i in sorted.size():
		var f: RaadFire = sorted[i]
		f.set_burning(i < limit)
