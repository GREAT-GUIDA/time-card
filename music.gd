extends Node

# All envelopes use real seconds, independently of the game clock and animation speed.
const TRACKS := {
	1: preload("res://audio/music/track_1.ogg"),
	2: preload("res://audio/music/track_2.ogg"),
	3: preload("res://audio/music/track_3.ogg"),
	4: preload("res://audio/music/track_4.ogg"),
	5: preload("res://audio/music/track_5.ogg"),
}
# Match the very different source levels; the boss is only slightly louder.
const TRACK_GAIN_DB := {1: -1.5, 2: -5.5, 3: -9.0, 4: -10.2, 5: -4.0}
const NORMAL_FADE := 3.0
const BOSS_IN_FADE := 0.9
const BOSS_OUT_FADE := 2.5
const STOP_FADE := 0.75
const PAUSE_FADE := 0.45
const RESUME_FADE := 0.65

var muted := false
var mode := "silent"
var current_track := -1
var voices: Array[Dictionary] = []
var playlist: Array[int] = []
var last_normal := -1
var opening_pending := true
var last_state := "ready"
var fade_time := 0.0
var fade_duration := 1.0
var paused := false
var pause_gain := 1.0
var pause_start := 1.0
var pause_time := 0.0
var context_gain := 1.0
var mute_gain := 1.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()

func toggle_mute() -> void:
	# Keep the playlist advancing silently so unmuting never restarts a song.
	muted = not muted

func set_voices_paused(value: bool) -> void:
	paused = value
	for voice in voices:
		voice.player.stream_paused = value

func tick(delta: float, game_state: String, boss_active: bool, last_second: bool, final_boss := false) -> void:
	var restarting_after_win := last_state == "victory" and game_state == "play"
	if game_state != last_state:
		if game_state == "pause" or last_state == "pause":
			pause_start = pause_gain
			pause_time = 0.0
		last_state = game_state
	# The round counter already points to round 10 in the preceding shop.
	# Only actual gameplay can start boss music; preview shops keep the normal track.
	var desired := mode
	if game_state in ["ready", "over"]:
		desired = "silent"
	elif game_state == "victory":
		desired = "final_boss"
	elif game_state == "play":
		desired = ("final_boss" if final_boss else "boss") if boss_active else "normal"
	elif game_state == "relic" or (game_state == "shop" and not boss_active):
		desired = "normal"
	if desired != mode:
		var previous := mode
		mode = desired
		match mode:
			"silent":
				current_track = -1
				playlist.clear()
				last_normal = -1
				opening_pending = true
				_begin_fade(STOP_FADE)
			"boss": _play_track(2, BOSS_IN_FADE)
			"final_boss": _play_track(4, BOSS_IN_FADE)
			"normal":
				if previous in ["boss", "final_boss"]:
					playlist.clear()
					opening_pending = restarting_after_win
				_play_track(_next_normal(), BOSS_OUT_FADE if previous in ["boss", "final_boss"] else NORMAL_FADE)

	var want_pause := game_state == "pause"
	if not want_pause and paused:
		set_voices_paused(false)
	var pause_duration := PAUSE_FADE if want_pause else RESUME_FADE
	pause_time = minf(pause_time + delta, pause_duration)
	pause_gain = lerpf(pause_start, 0.0 if want_pause else 1.0, smoothstep(0.0, pause_duration, pause_time))
	if want_pause and pause_time >= PAUSE_FADE and not paused:
		set_voices_paused(true)

	var target_db := -5.0 if game_state == "shop" else -6.0 if last_second and game_state == "play" else 0.0
	var target_gain := db_to_linear(target_db)
	context_gain = move_toward(context_gain, target_gain, delta / (0.25 if target_gain < context_gain else 0.8))
	mute_gain = move_toward(mute_gain, 0.0 if muted else 1.0, delta / 0.25)
	if not paused:
		fade_time = minf(fade_time + delta, fade_duration)
	var blend := smoothstep(0.0, fade_duration, fade_time)
	for index in range(voices.size() - 1, -1, -1):
		var voice := voices[index]
		voice.gain = lerpf(voice.start, voice.target, blend)
		voice.player.volume_linear = voice.gain * db_to_linear(TRACK_GAIN_DB[voice.track]) * context_gain * pause_gain * mute_gain
		if fade_time >= fade_duration and voice.target == 0.0:
			voice.player.stop()
			voice.player.queue_free()
			voices.remove_at(index)
	# Do not advance the playlist while fading out, paused, or stopped.
	if mode == "silent" or want_pause or paused or fade_time < fade_duration:
		return
	for voice in voices:
		if voice.target != 1.0:
			continue
		var seconds_left: float = voice.player.stream.get_length() - voice.player.get_playback_position()
		if not voice.player.playing or seconds_left <= NORMAL_FADE:
			# Two overlapping instances also soften the boss track's loop seam.
			_play_track(current_track if mode in ["boss", "final_boss"] else _next_normal(), NORMAL_FADE)
			break

func _next_normal() -> int:
	if playlist.is_empty():
		playlist.assign([5, 1, 3])
		for index in range(playlist.size() - 1, 0, -1):
			var other := rng.randi_range(0, index)
			var saved := playlist[index]
			playlist[index] = playlist[other]
			playlist[other] = saved
		# pop_back() is next; prevent a repeat across shuffled bags and boss breaks.
		if playlist.back() == last_normal:
			var saved := playlist[0]
			playlist[0] = playlist[-1]
			playlist[-1] = saved
	if opening_pending:
		# Every run opens with track 5; the other two still complete this bag.
		var opening_index := playlist.find(5)
		var saved := playlist[-1]
		playlist[-1] = 5
		playlist[opening_index] = saved
		opening_pending = false
	last_normal = playlist.pop_back()
	return last_normal

func _begin_fade(seconds: float) -> void:
	fade_time = 0.0
	fade_duration = seconds
	for voice in voices:
		# Retarget from current gains, including interrupted transitions.
		voice.start = voice.gain
		voice.target = 0.0

func _play_track(track: int, seconds: float) -> void:
	_begin_fade(seconds)
	var player := AudioStreamPlayer.new()
	player.bus = "Music"
	player.stream = TRACKS[track]
	player.volume_linear = 0.0
	add_child(player)
	player.play()
	player.stream_paused = paused
	voices.append({"player": player, "track": track, "gain": 0.0, "start": 0.0, "target": 1.0})
	current_track = track
