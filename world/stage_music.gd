extends AudioStreamPlayer
## The night loop both stages play. It was only ever wired into demo_level/world_castle.tscn, an older
## scene the game no longer loads, so the village and the crow tower ran in complete silence - the
## first thing a player notices and the easiest thing to miss when every check is a still frame.
##
## One node, added by each stage, so the two levels cannot drift apart on the one thing that has to be
## the same on both sides of the gate.

const TRACK := "res://audio/bone_in_the_walls__level_loop_session.ogg"
## Under the effects: the loop is a bed, not the subject. The sword and the footsteps sit above it.
const LEVEL_DB := -10.0


func _ready() -> void:
	var s: AudioStream = load(TRACK)
	if s == null:
		print("[MUSIC] missing ", TRACK)
		return
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	stream = s
	volume_db = LEVEL_DB
	bus = "Master"
	play()
	print("[MUSIC] playing ", TRACK, " volume_db=", LEVEL_DB)
	## Proof that it is decoding, not just that play() was called: a stopped or empty stream reports
	## the same position for ever.
	await get_tree().create_timer(0.6).timeout
	print("[MUSIC] after 0.6 s position=%.2f playing=%s" % [get_playback_position(), str(playing)])
