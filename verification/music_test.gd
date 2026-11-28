extends SceneTree

var table
var music
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)
	else:
		print("PASS: ", description)

func pump(seconds: float) -> void:
	for step in ceili(seconds / 0.05):
		table.update_music(0.05)
		await process_frame

func run() -> void:
	table = load("res://table.tscn").instantiate()
	root.add_child(table)
	table.set_process(false)
	music = table.music
	music.tick(0.05, "ready", false, false)
	check(music.voices.is_empty(), "Title screen is silent")
	table.resume_game()
	await pump(3.1)
	check(music.current_track == 5 and music.voices.size() == 1, "Every run starts with track 5")
	var initial_voice = music.voices[0].player
	table.open_shop()
	await pump(1.0)
	check(music.voices[0].player == initial_voice, "Shop preserves the song instead of restarting")
	check(is_equal_approx(music.context_gain, db_to_linear(-5.0)), "Shop ducks music by 5 dB")
	table.visitor = 0
	table.round_number = 10
	await pump(0.1)
	check(music.mode == "normal", "Round 10 preview shop does not start boss music")
	table.shop_click(table.EXIT_SHOP.get_center())
	await pump(0.2)
	check(music.current_track == 2 and music.voices.size() == 2, "Leaving the shop for boss play crossfades into track 2")
	await pump(0.8)
	check(music.voices.size() == 1 and not is_instance_valid(initial_voice), "Boss fade releases the previous voice")
	var boss_voice = music.voices[0].player
	table.round_number = 11
	await pump(0.2)
	check(music.voices[0].player == boss_voice, "Consecutive boss rounds keep the same song")
	table.state = "pause"
	await pump(0.6)
	check(music.paused and boss_voice.stream_paused and is_zero_approx(boss_voice.volume_linear), "Pause fades to silence then freezes playback")
	var pause_position: float = boss_voice.get_playback_position()
	await create_timer(0.15).timeout
	check(absf(boss_voice.get_playback_position() - pause_position) < 0.03, "Paused playback position is retained")
	table.resume_game()
	await pump(0.8)
	check(not music.paused and music.voices[0].player == boss_voice and boss_voice.volume_linear > 0.0, "Resume fades in the existing boss voice")
	table.remaining = 0.8
	await pump(0.4)
	check(is_equal_approx(music.context_gain, db_to_linear(-6.0)), "Final second gently ducks music without switching tracks")
	table.remaining = 30
	await pump(0.9)
	check(is_equal_approx(music.context_gain, 1.0), "Gaining time restores music level")
	var mute_key := InputEventKey.new()
	mute_key.keycode = KEY_M
	mute_key.pressed = true
	table._input(mute_key)
	await pump(0.3)
	check(music.muted and is_zero_approx(boss_voice.volume_linear) and boss_voice.playing, "M mutes smoothly without restarting playback")
	table._input(mute_key)
	await pump(0.3)
	check(not music.muted and boss_voice.volume_linear > 0.0, "M restores the playing song")
	boss_voice.seek(boss_voice.stream.get_length() - 1.5)
	await create_timer(0.1).timeout
	await pump(0.05)
	check(music.voices.size() == 2 and music.current_track == 2, "Boss track loops with an overlapping fade")
	await pump(3.1)
	table.round_number = 13
	table.visitor = -1
	music.playlist.assign([5])
	table.open_shop()
	await pump(2.7)
	check(music.mode == "normal" and music.current_track in [1, 3], "Boss completion returns to a different normal track")
	var previous: int = music.current_track
	var normal_voice = music.voices[0].player
	normal_voice.seek(normal_voice.stream.get_length() - 1.5)
	await create_timer(0.1).timeout
	await pump(0.05)
	check(music.current_track != previous and music.current_track in [1, 3, 5], "Normal playback continues through the freshly shuffled bag")
	await pump(3.1)
	previous = music._next_normal()
	for cycle in 20:
		var heard: Array[int] = []
		for song in 3:
			var next: int = music._next_normal()
			check(next != previous, "No adjacent repeats in shuffled playlist")
			heard.append(next)
			previous = next
		check(heard.has(1) and heard.has(3) and heard.has(5), "Each shuffled bag includes all three normal tracks")
	table.finish_game()
	await pump(0.9)
	check(music.mode == "silent" and music.voices.is_empty(), "Death fades out and stops all voices")
	table.resume_game()
	await pump(0.2)
	check(music.current_track == 5, "Restart begins with track 5 again")
	table.state = "pause"
	await pump(0.2)
	table.resume_game()
	await pump(0.1)
	table.finish_game()
	await pump(0.1)
	table.resume_game()
	await pump(3.2)
	check(music.current_track == 5 and music.voices.size() == 1 and music.voices[0].player.volume_linear > 0.0, "Rapid pause, death and restart leave one audible track 5")
	table.visitor = table.Guest.DEATH
	table.round_number = table.FINAL_FIRST + table.DEATH_START - 2
	table._process(0.0)
	check(music.current_track == 5, "Final stage buildup keeps normal music")
	table.advance_round()
	check(table.state == "shop" and table.shop_visit == table.LAST_SHOP_VISIT and table.previewing(), "Last shop previews Death before combat")
	table.shop_click(table.EXIT_SHOP.get_center())
	check(table.stage_round == 7 and table.state == "play" and table.entrance_left == table.entrance_duration, "Leaving the last shop starts Death on round seven")
	table._process(0.0)
	check(music.current_track == 4 and music.mode == "final_boss", "Final boss entrance crossfades into track 4 via game integration")
	await pump(1.0)
	var final_voice = music.voices[0].player
	for phase in range(1, table.Death.NAMES.size()):
		table.round_number = table.FINAL_FIRST + table.DEATH_START - 1 + phase * table.PHASE_ROUNDS
		table.entrance_left = table.entrance_duration
		table._process(0.0)
		check(music.current_track == 4 and music.voices[0].player == final_voice, "Final boss phase changes preserve track 4 playback")
	table.state = "pause"
	await pump(0.6)
	check(final_voice.stream_paused, "Final boss music pauses normally")
	table.resume_game()
	await pump(0.8)
	check(music.voices[0].player == final_voice and not final_voice.stream_paused, "Final boss resumes track 4 at its previous position")
	final_voice.seek(final_voice.stream.get_length() - 1.5)
	await create_timer(0.1).timeout
	await pump(0.05)
	check(music.current_track == 4 and music.voices.size() == 2, "Final boss track loops into track 4 rather than track 2")
	await pump(3.1)
	final_voice = music.voices[0].player
	table.survived_visits = table.FINAL_STAGE
	table.state = "defeat"
	await pump(0.2)
	check(music.current_track == 4, "Final boss defeat animation retains its music")
	table.finish_game()
	await pump(0.9)
	check(music.voices.size() == 1 and music.voices[0].player == final_voice and final_voice.playing and final_voice.volume_linear > 0.0, "Victory keeps the final boss track playing without restarting")
	table.resume_game()
	await pump(3.1)
	check(music.current_track == 5 and music.voices.size() == 1, "Restart after final boss opens with track 5")
	table.queue_free()
	await process_frame
	print("MUSIC TEST FAILURES: ", failures)
	if not OS.get_cmdline_user_args().is_empty():
		var report := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
		report.store_string(JSON.stringify({"failures": failures, "executable": OS.get_executable_path()}))
	quit(0 if failures == 0 else 1)
