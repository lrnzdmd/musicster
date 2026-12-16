extends Node

var failures: int = 0
var fixture_path: String = "user://musicabanda_test_%d.json" % OS.get_process_id()

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

func capture(filename: String) -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--banda-screenshots="):
			await get_tree().create_timer(0.3).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(arg.trim_prefix("--banda-screenshots=").path_join(filename))

## Polls `predicate` in real time until it is true or `timeout` seconds have passed.
func wait_for(predicate: Callable, timeout: float) -> bool:
	var start: int = Time.get_ticks_msec()
	while (Time.get_ticks_msec() - start) / 1000.0 < timeout:
		if predicate.call():
			return true
		await get_tree().process_frame
	return predicate.call()

## Adds a fresh scene and waits out the ~3.3 s StartCountdown until the first question.
func start_scene(container: Control) -> MusicabandaScene:
	GameSession.selected_deck_path = fixture_path
	NetworkManager.players = {1: {"name": "Dr. GanjaWeed"}, 2: {"name": "Bot", "is_bot": true, "difficulty": 0}}
	var scene: MusicabandaScene = load("res://scenes/app/MusicabandaScene.tscn").instantiate() as MusicabandaScene
	add_child(scene)
	move_child(container, get_child_count() - 1)
	await get_tree().process_frame
	# Verify HUD and seats during start countdown before turn 1 starts
	check(scene.turn == 0, "scene starts in turn 0 during countdown")
	check(scene.round_label.text == tr("MB_HUD_ROUND") % [1, scene._mode().rounds_per_match], "countdown HUD shows round 1 without format placeholders")
	check(not scene.round_label.text.contains("%d"), "countdown round_label contains no raw %d format specifiers")
	check(scene.power_caption.text == "", "countdown power_caption is empty without %s placeholder")
	check(scene.mode_label.text == scene._mode().mode_name.to_upper(), "countdown mode_label displays the mode name")
	check(scene.seats_row.get_child_count() == 2, "countdown shows seats for all players")
	await wait_for(func() -> bool: return scene.turn > 0, 8.0)
	return scene

## Lets the verdict cooldown run out: the next question starts.
func finish_verdict(scene: MusicabandaScene) -> void:
	scene._process(scene._mode().verdict_cooldown_seconds + 0.1)

## True if the scene owns a node of that name outside the seats and the cassette, whose
## own StatusLabel and ScoreLabel are part of those components.
func has_scene_level_node(scene: MusicabandaScene, node_name: String) -> bool:
	for node: Node in scene.find_children(node_name, "", true, false):
		var owner_component: Node = node.get_parent()
		var is_component_part: bool = false
		while owner_component != null and owner_component != scene:
			if owner_component is PlayerSeat or owner_component is CassettePlayer:
				is_component_part = true
			owner_component = owner_component.get_parent()
		if not is_component_part:
			return true
	return false

func banner_title(scene: MusicabandaScene) -> String:
	return (scene.phase_banner.title_label).text

func banner_subtitle(scene: MusicabandaScene) -> String:
	return (scene.phase_banner.subtitle_label).text

func banner_countdown(scene: MusicabandaScene) -> Label:
	return scene.phase_banner.countdown_label

func seat_chip(scene: MusicabandaScene, peer: int) -> String:
	return (scene.seat_nodes[peer] as PlayerSeat).status_label.text

func wallet_count(scene: MusicabandaScene) -> String:
	return (scene.wallet.find_child("Count", true, false) as Label).text

func clock_caption(scene: MusicabandaScene) -> String:
	return (scene.turn_clock.get_node("Caption") as Label).text

## Ends the turn handoff as soon as a click may (the only human clicked): the tape drops and the clock runs.
func drop_tape(scene: MusicabandaScene) -> void:
	scene.tape_drop.request_skip()
	scene._process(JuiceProfile.get_default().stinger.skip_min_seconds)
	scene._process(0.0)

## Gives the banner time to finish its squash-and-enter transition.
func settle_banner() -> void:
	await get_tree().create_timer(0.4).timeout

## Layout and phase coverage of the redesigned screen: what each player sees on their own
## turn, on an opponent's turn, when a power is used and at the verdict.
func check_layout_and_phases(container: Control, hardcore: bool) -> void:
	var label: String = "hardcore " if hardcore else ""
	var scene: MusicabandaScene = await start_scene(container)
	scene.bots.clear()
	check(scene.state != null and scene.round_number == 1 and scene.turn == 1, "%sstarts on the first question after the countdown" % label)
	check(scene.find_children("*", "OpponentSeat", true, false).is_empty(), "%sno OpponentSeat is left" % label)
	var removed_nodes: Array[String] = ["StatusLabel", "StatusPanel", "ResultsLabel", "ResultsPanel", "TimerLabel", "TimerBar", "TurnLabel", "ScoreLabel", "ScoresRow", "ListeningPrompt"]
	var leftovers: Array[String] = []
	for node_name: String in removed_nodes:
		if has_scene_level_node(scene, node_name):
			leftovers.append(node_name)
	check(leftovers.is_empty(), "%sno status, results, timer or score label is left %s" % [label, leftovers])
	var seats_are_player_seats: bool = scene.seats_row.get_child_count() == 2
	for seat: Node in scene.seats_row.get_children():
		seats_are_player_seats = seats_are_player_seats and seat is PlayerSeat
	check(seats_are_player_seats and scene.seat_nodes.size() == 2, "%sone PlayerSeat per player" % label)
	check(scene.power_cards.size() == scene._mode().powers_of_kind(PowerSpec.Kind.HELP).size() + 1, "%sone power card per help plus skip on my own turn" % label)
	await get_tree().process_frame

	# Own turn: the helps next to the action buttons, tokens in the wallet.
	var helps_only: bool = scene.power_cards.size() == scene._mode().powers_of_kind(PowerSpec.Kind.HELP).size() + 1 and scene.power_cards.has("encore") and scene.power_cards.has("skip") and not scene.power_cards.has("pitch")
	check(scene.power_bar.visible and helps_only and scene.action_controls.visible, "%sthe active player gets the helps next to the action buttons" % label)
	check(scene.guess_button.visible == hardcore, "%sINDOVINA exists only in Hardcore" % label)
	check(scene.skip_button.text == tr("MB_SKIP_COST_ONE") and not scene.skip_button.disabled and scene.power_cards.has("skip"), "%sskip button names its price and skip card is present" % label)
	check(wallet_count(scene) == "10", "%swallet shows the starting tokens" % label)
	var held_time: float = scene.state.seconds_left
	check(clock_caption(scene) == tr("CLOCK_READY") and scene.tape_drop.is_holding() and scene.cassette.is_armed(), "%sthe turn clock waits under PRONTI with the tape armed" % label)
	scene._process(0.5)
	check(scene.state.seconds_left == held_time and scene.tape_drop.is_holding(), "%sthe held clock does not run during the count-in" % label)
	drop_tape(scene)
	check(not scene.tape_drop.is_holding() and scene.cassette.is_playing, "%sa click of the only player drops the tape: clock and cassette start" % label)
	check(clock_caption(scene) == tr("MB_CLOCK_LISTEN"), "%sclock counts the listening time" % label)
	check(seat_chip(scene, 1) == tr("MB_SEAT_LISTENING_ME").to_upper() and seat_chip(scene, 2) == tr("MB_SEAT_CAN_DISTURB").to_upper(), "%sseat chips say who listens and who can disturb" % label)
	await settle_banner()
	var own_title: String = banner_title(scene)
	check(own_title == tr("PB_MY_TURN"), "%sbanner says it is my turn" % label)
	check(banner_subtitle(scene) == (tr("MB_PB_MY_TURN_HARDCORE_SUB") if hardcore else tr("MB_PB_MY_TURN_SUB")), "%sbanner explains what to do" % label)
	var naming_title: String = ""
	if hardcore:
		scene._request_naming()
		await settle_banner()
		naming_title = banner_title(scene)
		check(naming_title == tr("MB_PB_NAMING_ME") and scene.input_panel.visible and clock_caption(scene) == tr("MB_RESPONSE"), "hardcore naming: banner, fields and clock switch to the answer")
		check(seat_chip(scene, 1) == tr("MB_SEAT_WRITING_ME").to_upper(), "hardcore naming: my chip says I am writing")

	# Opponent's turn: power bar with one card per effect, no action buttons.
	scene._next_turn()
	await settle_banner()
	check(scene.active_peer == 2 and scene.power_bar.visible and not scene.action_controls.visible and scene.power_cards.has("pitch") and not scene.power_cards.has("encore"), "%sdisturbances shown and action buttons hidden for a non-active player" % label)
	check(scene.power_caption.text == tr("MB_POWER_CAPTION") % "BOT", "%spower bar names the player to disturb" % label)
	var opponent_title: String = banner_title(scene)
	check(opponent_title == tr("PB_LISTENING") % "BOT" and banner_subtitle(scene) == tr("MB_PB_LISTENING_SUB"), "%sbanner says the opponent listens and how to disturb" % label)
	check(opponent_title != own_title, "%sbanner title changes between phases" % label)
	check(seat_chip(scene, 2) == tr("MB_SEAT_LISTENING").to_upper() and seat_chip(scene, 1) == tr("MB_SEAT_CAN_DISTURB_ME").to_upper(), "%sseat chips follow the active player" % label)
	var pitch_card: PowerCard = scene.power_cards["pitch"] as PowerCard
	check(pitch_card.get_state() == PowerCard.State.READY, "%san affordable power card is ready" % label)

	# A power use updates the wallet, the strip, the card cooldown and the seat chip.
	scene._request_power("pitch")
	check(scene.tokens[1] == 8 and wallet_count(scene) == "8", "%sa power use charges the wallet" % label)
	check(scene.effects_strip.has_effect("pitch") and scene.effects_strip.get_effect_count() == 1, "%sthe strip shows the active disturbance" % label)
	check(pitch_card.get_state() == PowerCard.State.COOLDOWN, "%sthe used card starts recharging" % label)
	check(seat_chip(scene, 1) == (tr("MB_SEAT_POWER_USED") % scene._effect_title("pitch")).to_upper(), "%sthe sender's chip names the power" % label)
	scene._request_power("pitch")
	check(scene.tokens[1] == 8, "%sa recharging power cannot be used again" % label)
	await get_tree().create_timer(MusicabandaScene.POWER_FLASH_MSEC / 1000.0 + 0.2).timeout
	check(seat_chip(scene, 1) == tr("MB_SEAT_CAN_DISTURB_ME").to_upper(), "%sthe power chip gives way to the normal one" % label)
	scene.tokens[1] = 1
	scene._refresh_hud()
	await settle_banner()
	check(banner_subtitle(scene) == tr("MB_PB_BROKE_SUB") and seat_chip(scene, 1) == tr("SEAT_NO_TOKENS").to_upper(), "%swithout tokens the banner and chip say so" % label)
	scene.tokens[1] = 8
	scene._process(2.1)
	check(not scene.effects_strip.has_effect("pitch"), "%sthe chip leaves when the effect expires" % label)

	# Verdict: banner, chips, clock and countdown follow the answer.
	var answer: Card = scene.state.options[scene.state.correct_index]
	var points: int = 3 if hardcore else 1
	if hardcore:
		scene._begin_naming(2, scene.turn, scene.question)
		await settle_banner()
		check(banner_title(scene) == tr("MB_PB_NAMING") % "BOT" and seat_chip(scene, 2) == tr("MB_SEAT_WRITING").to_upper(), "hardcore: opponent naming shows on banner and chip")
		scene._accept_text(2, answer.artist, answer.title, scene.turn, scene.question)
	else:
		scene._accept_guess(2, scene.state.correct_index, scene.turn, scene.question)
	await settle_banner()
	var verdict_title: String = banner_title(scene)
	check(verdict_title == tr("MB_PB_RIGHT") % ["BOT", points] and verdict_title != opponent_title, "%sverdict banner announces the score" % label)
	check(banner_subtitle(scene) == tr("MB_PB_VERDICT_SUB") % [answer.title, answer.artist], "%sverdict banner reveals the song" % label)
	check(seat_chip(scene, 2) == (tr("MB_SEAT_WON") % points if hardcore else tr("MB_SEAT_WON_ONE")).to_upper(), "%sthe active seat shows the points won" % label)
	check(clock_caption(scene) == tr("MB_CLOCK_NEXT"), "%sthe clock counts down to the next question" % label)
	await get_tree().process_frame
	check(banner_countdown(scene).visible and banner_countdown(scene).text == str(ceili(scene._verdict_cooldown_timer)), "%sthe banner counts the seconds to the next question" % label)
	check((scene.power_cards["vuvuzela"] as PowerCard).get_state() == PowerCard.State.LOCKED, "%spowers are locked while the verdict shows" % label)
	if not hardcore:
		var dimmed: int = 0
		for card: Node in scene.options_row.get_children():
			if is_equal_approx((card as CanvasItem).modulate.a, MusicabandaScene.DIMMED_CARD_ALPHA):
				dimmed += 1
		check(dimmed == 5, "every option but the chosen, correct one is dimmed")
	finish_verdict(scene)
	await settle_banner()
	check(not scene.resolving and banner_title(scene) == opponent_title and not banner_countdown(scene).visible, "%sthe next question brings the listening banner back" % label)
	check(scene.effects_strip.get_effect_count() == 0 and scene._verdict.is_empty(), "%sa new question clears strip and verdict" % label)
	scene.on_exit()
	scene.queue_free()
	await get_tree().process_frame

## GAME_AUDIT §2.5 through the scene: a question that waits for its audio holds the clock until
## the player on turn reports it playing, and a track that never starts is replaced.
func check_audio_wait(scene: MusicabandaScene) -> void:
	var state: MusicabandaMatch = scene.state
	state.new_question(state.options, state.correct_index, true)
	scene._client_question(state.public_options(), "", "", true, state.active_peer, state.turn, state.question, state.round_number, state.seconds_left, state.scores, state.tokens, state.cooldowns)
	var before: float = state.seconds_left
	scene._process(3.0)
	check(state.seconds_left == before and scene.audio_waiting and clock_caption(scene) == tr("MB_CLOCK_LOADING"), "the clock holds and says LOADING until my track plays")
	check(not scene._can_act(), "no answer while the track loads")
	await get_tree().process_frame
	check(not scene.audio_waiting and state.audio_ready, "my report that the track plays starts the clock on every screen")
	var old_question: int = scene.question
	state.new_question(state.options, state.correct_index, true)
	scene.audio_waiting = true
	before = state.seconds_left
	scene._process(MusicabandaMatch.AUDIO_WAIT_SECONDS + 0.1)
	check(scene.question > old_question and state.question == scene.question and state.seconds_left == before, "a track that never starts is replaced at no cost of time")

func _ready() -> void:
	await get_tree().process_frame
	check(FileAccess.file_exists("res://audio/CREDITS.txt"), "audio attribution is bundled")
	var debug_stream: AudioStream = load("res://audio/fart_debug.wav") as AudioStream
	check(debug_stream != null and is_equal_approx(debug_stream.get_length(), 5.0), "debug fart asset lasts five seconds")
	var container: Control = Control.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	OverlayManager.modal_container = container
	var cards: Array = []
	for index: int in range(18):
		cards.append({"title": "Brano %d" % index, "artist": "Artista %d" % index, "year": 1980 + index, "url": ""})
	var file: FileAccess = FileAccess.open(fixture_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"name": "Verification", "cards": cards}))
	file.close()
	for hardcore: bool in [false, true]:
		GameRules.set_mode(GameRules.GameModeType.MUSICABANDA_HARDCORE if hardcore else GameRules.GameModeType.MUSICABANDA)
		await check_layout_and_phases(container, hardcore)
		var original_bus: StringName = AudioDirector.get_playback_bus()
		var scene: MusicabandaScene = await start_scene(container)
		check(scene.state != null and scene.round_number == 1, "authority starts %s" % GameRules.active_mode.mode_name)
		check(scene.options_row.get_child_count() == (0 if hardcore else 6), "correct candidate visibility for variant")
		check(AudioDirector.get_playback_bus() == scene.audio.bus_name, "audio routed to scene-owned bus")
		await check_audio_wait(scene)
		# Exercise the production recording even when the owner locally selects WAV for debug.
		if not hardcore:
			var real_horn: AudioStreamOggVorbis = load("res://audio/vuvuzela.ogg").duplicate() as AudioStreamOggVorbis
			real_horn.loop = true
			scene.audio.horn_player.stream = real_horn
		await capture("hardcore-listening.png" if hardcore else "banda-listening.png")
		var initial_question: int = scene.question
		scene._process(2.0)
		check(scene.tokens[2] == 10 and scene.question == initial_question, "bots leave humans time before first disturbance")
		scene.bots.clear()
		var old_question: int = scene.question
		var correct: int = scene.state.correct_index
		if hardcore:
			var card: Card = scene.state.options[correct]
			check(scene.input_panel.visible and scene.guess_button.visible, "Hardcore console and guess affordances ready before naming")
			await capture("hardcore-listening.png")
			scene._request_naming()
			check(scene.naming and scene.input_panel.visible and not scene.cassette.is_playing, "INDOVINA activates naming and pauses music")
			check(scene.cassette.play_pause_btn.disabled, "transport cannot resume audio during naming")
			var listening_time: float = scene.state.seconds_left
			scene._process(2.0)
			check(scene.state.seconds_left == listening_time and scene.naming_seconds_left == 18.0, "twenty-second entry window preserves listening timer")
			await capture("hardcore-writing.png")
			scene.artist_input.text = card.artist
			scene.title_input.text = card.title
			scene._submit_text()
		else:
			scene._accept_guess(1, correct, scene.turn, scene.question)
		check(scene.resolving and scene.question == old_question and scene.scores[1] == (3 if hardcore else 1), "correct answer updates score and keeps selected controls for the verdict beat")
		check(scene.feedback.points_label.visible and scene.feedback.points_label.text == ("+3!" if hardcore else "+1!") and scene.feedback.flash.theme_type_variation == &"MusicabandaFlashOk", "correct answer produces a green animated score beat")
		await capture("hardcore-correct.png" if hardcore else "banda-correct.png")
		check(scene.feedback.flash.size.x < get_viewport().get_visible_rect().size.x * 0.5, "verdict outline is local to the selected control")
		check(scene.resolving and scene.question == old_question, "the verdict holds the next question during its cooldown")
		scene._process(scene._mode().verdict_cooldown_seconds - 0.5)
		check(scene.resolving and scene.question == old_question, "the question does not start before the cooldown ends")
		finish_verdict(scene)
		check(scene.question > old_question and not scene.resolving, "next question resumes after the verdict cooldown")
		var previous_score: int = scene.scores[1]
		old_question = scene.question
		if hardcore:
			scene._request_naming()
			scene.artist_input.text = "zzz"
			scene.title_input.text = "zzz"
			scene._process(20.1)
		else:
			scene._accept_guess(1, (scene.state.correct_index + 1) % 6, scene.turn, scene.question)
		check(scene.resolving and scene.scores[1] == previous_score - 1, "incorrect or timed-out draft scores once and displays the rejected control")
		check(scene.feedback.points_label.text == "-1!" and scene.feedback.flash.theme_type_variation == &"MusicabandaFlashKo", "wrong answer produces a red score beat")
		await capture("hardcore-wrong.png" if hardcore else "banda-wrong.png")
		finish_verdict(scene)
		check(scene.question > old_question and not scene.naming, "incorrect song is discarded after its localized verdict")
		if hardcore:
			scene._request_naming()
			scene.artist_input.text = scene.state.options[scene.state.correct_index].artist
			scene.title_input.text = "zzz"
			scene._submit_text()
			check(scene.feedback.flash.theme_type_variation == &"MusicabandaFlashOk" and scene.feedback.extra_flashes[0].theme_type_variation == &"MusicabandaFlashKo", "Hardcore marks artist and title independently")
			await capture("hardcore-partial.png")
			finish_verdict(scene)
		if not hardcore:
			scene._accept_power(2, "hide_titles", scene.turn, scene.question)
			var first_card: CardUI = scene.options_row.get_child(0) as CardUI
			check(first_card.title_lbl.modulate.a == 0.0 and first_card.artist_lbl.modulate.a == 1.0 and first_card.tooltip_text.is_empty(), "title mask hides text and tooltip without hiding artist")
			scene._accept_power(2, "hide_artists", scene.turn, scene.question)
			check(first_card.artist_lbl.modulate.a == 0.0 and scene.tokens[2] == 6, "artist mask stacks and each mask charges two tokens")
			await capture("banda-masked.png")
			scene._process(2.1)
			# The tooltip clause is gated on the global switch: with tooltips off there is
			# nothing to restore, so asserting it would fail for a reason that is correct.
			var tip_ok: bool = first_card.tooltip_text.is_empty() if not ThemeManager.TOOLTIPS_ENABLED else not first_card.tooltip_text.is_empty()
			check(first_card.title_lbl.modulate.a == 1.0 and first_card.artist_lbl.modulate.a == 1.0 and tip_ok, "authority restores both fields after two seconds")
			scene.state.tokens[2] = 10
			scene._accept_power(2, "crazy", scene.turn, scene.question)
			check(scene.option_effects._crazy_tweens.size() == scene.options_row.get_child_count(), "crazy runs one looping tween per option card")
			await capture("banda-crazy.png")
			scene._process(5.1)
			check(scene.option_effects._crazy_tweens.is_empty() and first_card.scale == Vector2.ONE, "crazy stops and restores card size after five seconds")
			scene.state.tokens[2] = 10
		scene._accept_power(2, "pitch", scene.turn, scene.question)
		check(is_equal_approx(scene.audio.pitch_effect.pitch_scale, 1.6) and scene.tokens[2] == 8, "pitch changes active player's audio and charges opponent")
		scene._client_pause(true)
		var remaining: float = scene.state.seconds_left
		scene._process(4.0)
		check(scene.state.seconds_left == remaining and is_equal_approx(scene.audio.pitch_effect.pitch_scale, 1.6), "pause freezes timer and effect duration")
		scene._client_pause(false)
		scene.bot_pending.clear()
		scene._process(2.1)
		check(scene.audio.pitch_effect.pitch_scale == 1.0, "authority expires pitch after two seconds")
		scene._accept_power(2, "slowdown", scene.turn, scene.question)
		check(is_equal_approx(AudioDirector._player.pitch_scale, 0.65), "slowdown changes actual playback rate")
		scene._process(2.1)
		check(AudioDirector._player.pitch_scale == 1.0, "expired slowdown restores playback rate")
		scene.state.tokens[2] = 10
		var saved_sfx: float = SettingsManager.sfx_volume
		SettingsManager.sfx_volume = 0.25
		scene._accept_power(2, "vuvuzela", scene.turn, scene.question)
		check(scene.audio.horn_player.playing and scene.tokens[2] == 5, "vuvuzela plays the recorded horn for five tokens")
		check(scene.audio.horn_player.stream.get_length() > 4.0, "recorded disturbance is loaded and loops to the authority deadline")
		check(is_equal_approx(scene.audio.horn_player.volume_db, linear_to_db(SettingsManager.music_volume) + 9.0), "horn tracks the music volume (+9 dB), not the SFX one")
		SettingsManager.sfx_volume = saved_sfx
		check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(scene.audio.bus_name)) == -3.0, "horn ducks only the music by three dB")
		check(AudioServer.get_bus_effect(AudioServer.get_bus_index(scene.audio.horn_bus_name), 0) is AudioEffectHardLimiter, "loud horn output has a peak limiter")
		check(scene.audio.horn_player.bus != scene.audio.bus_name, "horn bypasses music pitch processing")
		if AudioServer.get_driver_name() != "Dummy":
			await get_tree().create_timer(0.2).timeout
			check(AudioServer.get_bus_peak_volume_left_db(0, 0) > -45.0, "horn produces audible output on the real audio driver")
			var horn_peak: float = AudioServer.get_bus_peak_volume_left_db(AudioServer.get_bus_index(scene.audio.horn_bus_name), 0)
			check(horn_peak <= -0.9 and horn_peak > -45.0, "horn output is audible and peak-limited")
		scene._process(5.1)
		check(not scene.audio.horn_player.playing, "horn stops after five seconds")
		check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(scene.audio.bus_name)) == 0.0, "horn expiry restores music gain")
		scene._accept_skip(1, scene.turn, scene.question)
		check(scene.tokens[1] == 9, "skip costs a token in presentation")
		var modal: GameRulesModal = load("res://scenes/overlays/GameRulesModal.tscn").instantiate() as GameRulesModal
		modal.setup(GameRules.get_active_mode_dict(), false)
		add_child(modal)
		# 8 turn and token rows (skip seconds included), the 2 round-income rows, one cost per
		# power, the crazy factor.
		var expected_rows: int = 10 + scene._mode().available_powers().size() + (0 if hardcore else 1)
		check(modal._quiz_sliders.size() == expected_rows and modal._quiz_sliders.has("hide_titles_cost") != hardcore and modal.fuzzy_tolerance_slider.get_parent().visible == hardcore, "settings show one cost per offered power (masks only in normal mode) and tolerance only in Hardcore")
		if not hardcore:
			check(modal._quiz_sliders["crazy_scale_factor"].value == 65.0, "crazy shrink factor loads as a whole percentage")
		modal.queue_free()
		# Drive the actual bot scheduler across listening and typing phases.
		var paced_bot: BotPlayer = BotPlayer.new()
		paced_bot.setup(2, "Paced bot", BotDifficultyProfile.DifficultyLevel.ESPERTO)
		scene.bots[2] = paced_bot
		scene._next_turn()
		await capture("hardcore-opponent.png" if hardcore else "banda-powers.png")
		old_question = scene.question
		scene._process(4.0)
		check(scene.question == old_question and not scene.naming, "active bot listens for at least five seconds")
		paced_bot.musicquiz_bag = [true]
		scene._process(float(scene.bot_pending[2]) + 0.01)
		if hardcore:
			check(scene.naming and scene.question == old_question, "Hardcore bot begins typing without an instant answer")
			scene._process(4.0)
			check(scene.naming and scene.question == old_question, "Hardcore bot spends time entering text")
			scene._process(float(scene.bot_pending[2]) + 0.01)
		check(scene.resolving, "bot answer opens the verdict")
		finish_verdict(scene)
		check(scene.question > old_question, "bot eventually answers after its reaction delay")
		scene.bots.clear()
		for index: int in range(6):
			scene.state.seconds_left = 0.0
			scene._process(0.01)
			if index == 0:
				check(scene.resolving and scene._is_timeout_verdict() and scene._seat_status(scene.active_peer)[1] == scene.tr("GS_TIMEOUT"), "a turn that runs out reveals the song as TEMPO SCADUTO")
			finish_verdict(scene)
		check(scene.match_over and is_instance_valid(scene.podium), "three complete rounds open the podium")
		await capture("hardcore-podium.png" if hardcore else "banda-podium.png")
		scene._rematch()
		await wait_for(func() -> bool: return not scene.match_over, 8.0)
		check(not scene.match_over and scene.round_number == 1 and scene.scores == {1: 0, 2: 0}, "rematch restores scores and rounds")
		scene.on_exit()
		scene.queue_free()
		scene = null
		await get_tree().process_frame
		check(AudioDirector.get_playback_bus() == original_bus and AudioDirector._player.pitch_scale == 1.0, "exit removes processing and restores Classic audio")
	OverlayManager.modal_container = null
	GameRules.set_mode(GameRules.GameModeType.CLASSIC)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path))
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
