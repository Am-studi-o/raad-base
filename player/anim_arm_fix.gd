class_name AnimArmFix
extends RefCounted
## Arm correction for the locomotion clips.
##
## The imported walk swings both arms wide and lifts the pauldrons, which reads as dancing rather than
## as walking. Two corrections are applied to the clip's own keyframes, so nothing is invented and the
## rest of the motion is untouched:
##   1. the swing is damped toward the clip's own mean arm pose, per bone (a factor of 1.0 keeps the
##      authored swing, 0.0 freezes the arm at its mean);
##   2. the upper arms are rotated down and in by a fixed angle, so the hands hang beside the hips
##      instead of being held out in front.
## The sword hand is the right one (hero_bind.gd defaults sw_hand_bone to R_wrist_041), so the right
## arm keeps almost none of its swing.

## bone -> how much of the authored swing survives.
const KEEP := {
	"L_shoulder_014": 0.55, "L_arm_015": 0.35, "L_elbow_016": 0.30, "L_wrist_017": 0.40,
	"R_shoulder_038": 0.45, "R_arm_039": 0.18, "R_elbow_040": 0.18, "R_wrist_041": 0.28,
}
## bone -> degrees about the bone's local X axis (positive brings the arm down and inboard).
const DOWN_DEG := {
	"L_arm_015": 14.0,
	"R_arm_039": 10.0,
}

## Shoulder (clavicle) bones carry the shoulder plates. Damping only these keeps the plate attached
## while stopping it from swinging far enough to open a gap over the arm.
const SHOULDER_BONES := ["L_shoulder_014", "R_shoulder_038"]

static func damp_shoulders(ap: AnimationPlayer, clips: Array, keep: float) -> int:
	var touched := 0
	for clip in clips:
		if not ap.has_animation(String(clip)):
			continue
		var anim: Animation = ap.get_animation(String(clip))
		if anim.has_meta("shoulders_fixed"):
			continue
		anim.set_meta("shoulders_fixed", true)
		for t in anim.get_track_count():
			if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var bone := String(anim.track_get_path(t).get_concatenated_subnames())
			if not SHOULDER_BONES.has(bone):
				continue
			var n := anim.track_get_key_count(t)
			if n < 2:
				continue
			var ref: Quaternion = anim.track_get_key_value(t, 0)
			var sum := Vector4.ZERO
			for i in n:
				var q: Quaternion = anim.track_get_key_value(t, i)
				if q.dot(ref) < 0.0:
					q = Quaternion(-q.x, -q.y, -q.z, -q.w)
				sum += Vector4(q.x, q.y, q.z, q.w)
			var mean := Quaternion(sum.x, sum.y, sum.z, sum.w).normalized()
			for i in n:
				var q: Quaternion = anim.track_get_key_value(t, i)
				if q.dot(ref) < 0.0:
					q = Quaternion(-q.x, -q.y, -q.z, -q.w)
				var damped: Quaternion = Quaternion().slerp(mean.inverse() * q, keep)
				anim.track_set_key_value(t, i, mean * damped)
			touched += 1
	return touched

static func apply(ap: AnimationPlayer, clips: Array) -> int:
	var touched := 0
	for clip in clips:
		if ap.has_animation(String(clip)):
			touched += _fix(ap, String(clip))
	return touched

static func _fix(ap: AnimationPlayer, clip: String) -> int:
	var anim: Animation = ap.get_animation(clip)
	## The imported Animation resource is cached and shared by every instance of the player in a run,
	## so a second player would otherwise damp already-damped curves. Mark it and skip.
	if anim.has_meta("arm_fixed"):
		return 0
	anim.set_meta("arm_fixed", true)
	var fixed := 0
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(anim.track_get_path(t).get_concatenated_subnames())
		if not KEEP.has(bone):
			continue
		var n := anim.track_get_key_count(t)
		if n < 2:
			continue
		## Sign-aligned mean: a plain sum of quaternions cancels when the cycle crosses w = 0.
		var ref: Quaternion = anim.track_get_key_value(t, 0)
		var sum := Vector4.ZERO
		for i in n:
			var q: Quaternion = anim.track_get_key_value(t, i)
			if q.dot(ref) < 0.0:
				q = Quaternion(-q.x, -q.y, -q.z, -q.w)
			sum += Vector4(q.x, q.y, q.z, q.w)
		var mean := Quaternion(sum.x, sum.y, sum.z, sum.w).normalized()
		var keep := float(KEEP[bone])
		var down := deg_to_rad(float(DOWN_DEG.get(bone, 0.0)))
		var offset := Quaternion(Vector3.RIGHT, down) if down != 0.0 else Quaternion()
		for i in n:
			var q: Quaternion = anim.track_get_key_value(t, i)
			if q.dot(ref) < 0.0:
				q = Quaternion(-q.x, -q.y, -q.z, -q.w)
			var deviation := mean.inverse() * q
			var damped: Quaternion = Quaternion().slerp(deviation, keep)
			anim.track_set_key_value(t, i, offset * mean * damped)
		fixed += 1
	return fixed
