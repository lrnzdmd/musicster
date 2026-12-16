extends Node

## Integration harness, also runnable from an actual export for layout inspection.
## Optional user argument: --quiz-screenshots=<absolute directory>.
var failures: int = 0
var fixture_path: String = "user://musicquiz_verification_%d.json" % OS.get_process_id()
var live_preview_started: bool = false

func verify_live_preview(scene: MusicQuizScene) -> void:
	var live_deck: Deck = Deck.load_json("res://data/decks/megamix-1.json")
	AudioDirector.stream_started.connect(func() -> void: live_preview_started = true, CONNECT_ONE_SHOT)
	scene.match_state.options[0].url = live_deck.cards[0].url
	scene._request_preview(0)
	var elapsed: float = 0.0
	while not live_preview_started and elapsed < 15.0:
		await get_tree().create_timer(0.1).timeout
		elapsed += 0.1
	check(live_preview_started and scene.phase == MusicQuizMatch.PROPOSING, "real AAC preview downloads and decodes before choice")
	scene._request_preview(0)
	scene.match_state.options[0].url = ""

## Polls until the predicate holds (frames keep running), up to `timeout` seconds.
func wait_until(predicate: Callable, timeout: float) -> bool:
	var start: int = Time.get_ticks_msec()
	while (Time.get_ticks_msec() - start) / 1000.0 < timeout:
		if predicate.call():
			return true
		await get_tree().process_frame
	return predicate.call()

## Settles layout and the banner's squash-then-enter transition.
func settle() -> void:
	await get_tree().create_timer(0.3).timeout

func banner_title(scene: MusicQuizScene) -> String:
	return (scene.phase_banner.title_label).text

func banner_subtitle(scene: MusicQuizScene) -> String:
	return (scene.phase_banner.subtitle_label).text

func seat_text(scene: MusicQuizScene, peer: int) -> String:
	return (scene.seat_nodes[peer] as PlayerSeat).status_label.text

func clock_caption(scene: MusicQuizScene) -> String:
	return (scene.turn_clock.get_node("Caption") as Label).text

## Ends the turn handoff as soon as a click may (the only human clicked): the tape drops and the clock runs.
func drop_tape(scene: MusicQuizScene) -> void:
	scene.tape_drop.request_skip()
	scene._process(JuiceProfile.get_default().stinger.skip_min_seconds)
	scene._process(0.0)

func visible_count(buttons: Array[Button]) -> int:
	var count: int = 0
	for button: Button in buttons:
		if button.is_visible_in_tree():
			count += 1
	return count

func column_buttons(scene: MusicQuizScene, role: String) -> Array[Button]:
	var buttons: Array[Button] = []
	for column: MusicQuizScene.OptionColumn in scene.columns:
		match role:
			"preview":
				buttons.append(column.preview_button)
			"choose":
				buttons.append(column.choose_button)
			"guess":
				buttons.append(column.guess_button)
	return buttons

func tag_texts(scene: MusicQuizScene, index: int) -> Array[String]:
	var texts: Array[String] = []
	for tag: Node in scene.columns[index].tags.get_children():
		texts.append((tag.get_child(0) as Label).text)
	return texts

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

## One key press, as the scene's `_input` receives it.
func press(scene: MusicQuizScene, keycode: Key) -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = keycode
	key.pressed = true
	scene._input(key)

func capture(filename: String) -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--quiz-screenshots="):
			await get_tree().create_timer(0.3).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(arg.trim_prefix("--quiz-screenshots=").path_join(filename))

func _ready() -> void:
	await get_tree().process_frame
	var modal_container: Control = Control.new()
	modal_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(modal_container)
	OverlayManager.modal_container = modal_container
	GameRules.set_mode(GameRules.GameModeType.MUSICQUIZ)
	GameRules.active_mode.timeline_length = 2
	NetworkManager.players = {1: {"name": "Dr. GanjaWeed"}, 2: {"name": "Bot", "is_bot": true, "difficulty": 0}}
	var fixture_cards: Array[Dictionary] = []
	for index: int in range(10):
		fixture_cards.append({"title": "Canzone di prova %d" % (index + 1), "artist": "Artista %d" % (index + 1), "year": 1980 + index, "url": ""})
	var fixture: FileAccess = FileAccess.open(fixture_path, FileAccess.WRITE)
	fixture.store_string(JSON.stringify({"name": "MusicQuiz verification", "cards": fixture_cards}))
	fixture.close()
	GameSession.selected_deck_path = fixture_path
	var scene: MusicQuizScene = load("res://scenes/app/MusicQuizScene.tscn").instantiate() as MusicQuizScene
	add_child(scene)
	move_child(modal_container, get_child_count() - 1)
	# The match starts after the ~3.3 s StartCountdown that every peer sees.
	check(scene.match_state == null and scene.phase == "IDLE", "match waits for the start countdown")
	await wait_until(func() -> bool: return scene.match_state != null and scene.phase == MusicQuizMatch.PROPOSING, 8.0)
	await settle()
	check(scene.match_state != null and scene.phase == MusicQuizMatch.PROPOSING, "authority initializes full quiz with bot")
	check(scene.match_state.options.size() == 5 and scene.match_state.scores == {1: 0, 2: 0}, "initial score and proposal are synchronized")

	# Classic structure: PlayerSeat per player, one banner, no leftover MusicQuiz widgets.
	check(scene.seat_nodes.size() == 2 and scene.seat_nodes[1] is PlayerSeat and scene.seats_row.get_child_count() == 2, "one PlayerSeat per player")
	check(scene.find_children("*", "OpponentSeat", true, false).is_empty(), "no OpponentSeat left")
	var removed: PackedStringArray = []
	for node_name: String in ["StatusPanel", "StatusLabel", "ResultsPanel", "ResultsLabel", "ScoreLabel", "ScoresScroll", "ScoresRow", "TimerSlot", "TimerFrame", "TimerBar", "TimerLabel"]:
		# Unique-name lookup stays inside the scene: PlayerSeat has its own StatusLabel.
		if scene.get_node_or_null("%" + node_name) != null:
			removed.append(node_name)
	check(removed.is_empty(), "old status, results, score and timer nodes are gone %s" % str(removed))
	check(scene.turn_label.text == tr("MQ_HUD_TURN") % [1, 2], "HUD shows the turn and the target")
	check(scene.seat_nodes[1].pips_box.get_child_count() == 2 and scene.seat_nodes[1].tokens_label.visible and scene.cassette.wallet.visible, "pips follow the target; tokens and wallet show the power money")

	# PROPOSING as the chooser.
	check(scene.active_peer == 1 and banner_title(scene) == tr("MQ_PB_CHOOSE"), "chooser banner says to pick the track")
	check(banner_subtitle(scene) == tr("MQ_PB_CHOOSE_SUB_DUEL") % 2, "a table of two: the chooser banner states the duel's points")
	check(clock_caption(scene) == tr("CLOCK_READY") and scene.tape_drop.is_holding() and scene.seconds_left == scene.phase_duration, "the choice clock waits full under PRONTI until the tape drops")
	drop_tape(scene)
	check(clock_caption(scene) == tr("MQ_CLOCK_CHOOSE"), "clock caption is SCELTA while choosing")
	check(seat_text(scene, 1) == tr("MQ_SEAT_CHOOSING_ME").to_upper() and seat_text(scene, 2) == tr("SEAT_WAITING").to_upper(), "seat chips: chooser picking, others waiting")
	check(visible_count(column_buttons(scene, "preview")) == 5 and visible_count(column_buttons(scene, "choose")) == 5 and visible_count(column_buttons(scene, "guess")) == 0, "chooser sees preview and pick buttons only")
	check(scene.continue_button.is_visible_in_tree() == false, "no continue button before the reveal")
	var stage: Rect2 = scene.stage_area.get_global_rect()
	var fits: bool = true
	var overlaps: bool = false
	var previous_end: float = -INF
	for column: MusicQuizScene.OptionColumn in scene.columns:
		var card_rect: Rect2 = column.card.get_global_rect()
		var button_rect: Rect2 = column.choose_button.get_global_rect()
		fits = fits and stage.encloses(card_rect) and button_rect.end.y <= stage.end.y
		overlaps = overlaps or card_rect.position.x < previous_end
		previous_end = card_rect.end.x
	check(fits, "cards and buttons fit inside the stage")
	check(not overlaps, "cards do not overlap")
	check(scene._card_scale >= 1.5, "five cards are drawn big (scale %.2f)" % scene._card_scale)
	check(scene.phase_banner.get_global_rect().end.y <= stage.position.y + 1.0, "banner sits above the stage")
	if OS.get_cmdline_user_args().has("--quiz-live-preview"):
		await verify_live_preview(scene)
	await capture("quiz-proposal.png")

	# Clicking the card itself previews: it never commits the choice.
	scene.columns[0].card.clicked.emit(scene.columns[0].card)
	check(scene.preview_index == 0 and scene.phase == MusicQuizMatch.PROPOSING and scene.match_state.chosen_index == -1, "card click previews without committing the choice")
	check(scene.columns[0].preview_button.icon == UiIcons.STOP and scene.columns[1].preview_button.icon == UiIcons.PLAY, "preview button turns into stop while it plays")
	scene.columns[0].preview_button.pressed.emit()
	check(scene.preview_index == -1 and not scene.cassette.is_playing, "preview button toggle stops the preview")
	scene._send_preview(2, 0, scene.turn)
	check(scene.preview_index == -1, "opponents cannot request candidate previews")
	var full_time: float = scene.seconds_left
	scene.seconds_left = scene.phase_duration * 0.2
	await capture("quiz-timer-urgent.png")
	scene.seconds_left = full_time
	for card: Card in scene.match_state.options:
		card.url = ""

	# Keyboard play: a number key previews that card, never while a text field has the focus.
	press(scene, KEY_2)
	check(scene.preview_index == 1 and scene.phase == MusicQuizMatch.PROPOSING, "number key 2 previews the second card")
	var typing: LineEdit = LineEdit.new()
	add_child(typing)
	typing.grab_focus()
	press(scene, KEY_1)
	press(scene, KEY_ENTER)
	check(scene.preview_index == 1 and scene.phase == MusicQuizMatch.PROPOSING, "no shortcut while typing in a text field")
	typing.queue_free()
	await get_tree().process_frame
	press(scene, KEY_1)
	check(scene.preview_index == 0, "number key 1 moves the preview to the first card")
	# The explicit pick commits: SCEGLI, or Enter on the card being previewed.
	check(not scene.columns[0].choose_button.pressed.get_connections().is_empty(), "the pick button is wired")
	press(scene, KEY_ENTER)
	check(scene.phase == MusicQuizMatch.GUESSING and scene.match_state.chosen_index == 0, "Enter commits the previewed card and starts guessing")
	await settle()
	check(banner_title(scene) == tr("MQ_PB_OTHERS_ANSWERING") and banner_subtitle(scene) == tr("MQ_PB_OTHERS_ANSWERING_SUB") % [0, 1], "chooser banner counts the answers")
	check(visible_count(column_buttons(scene, "preview")) + visible_count(column_buttons(scene, "choose")) + visible_count(column_buttons(scene, "guess")) == 0, "chooser has no buttons while the others answer")
	check(seat_text(scene, 1) == tr("MQ_SEAT_CHOSE").to_upper() and seat_text(scene, 2) == tr("MQ_SEAT_THINKING").to_upper(), "seat chips: chooser has chosen, guesser is thinking")
	drop_tape(scene)
	check(clock_caption(scene) == tr("MQ_CLOCK_ANSWER"), "clock caption is RISPOSTA while guessing")
	scene._client_pause(true)
	var seconds: float = scene.seconds_left
	scene._process(2.0)
	check(scene.seconds_left == seconds, "host pause freezes authoritative deadline")
	scene._client_pause(false)
	await capture("quiz-guessing.png")
	scene._accept_guess(2, 0, scene.turn)
	check(scene.phase == MusicQuizMatch.REVEAL and scene.scores[2] == 3, "all answers resolve: a duel's right guess 2, +1 for answering fast")
	await settle()
	check(scene.feedback.flash.size.x < get_viewport().get_visible_rect().size.x * 0.5 and scene.feedback.points_label.text == tr("MBF_SCORE_POP") % 0, "Quiz chooser gets a localized verdict without invented score")

	# REVEAL: one banner, tags, dimmed cards, chips, continue and the cooldown.
	var revealed: Dictionary = scene.last_result["chosen_card"]
	check(banner_title(scene) == (tr("MQ_PB_REVEAL") % [revealed["title"], revealed["artist"]]).to_upper(), "reveal banner names the track and artist")
	check(banner_subtitle(scene) == tr("MQ_PB_REVEAL_DUEL_RIGHT") % ["Bot", 3], "reveal banner summarizes the duel")
	check(seat_text(scene, 2) == (tr("MQ_SEAT_FAST") % 3).to_upper() and seat_text(scene, 1) == tr("MQ_SEAT_CHOSE").to_upper(), "reveal chips: fast guesser +3, chooser without points")
	check(tag_texts(scene, 0).size() == 1 and tag_texts(scene, 0)[0].ends_with("✓") and tag_texts(scene, 1).is_empty(), "right card carries the green tag of the voter")
	await get_tree().create_timer(0.5).timeout
	check(scene.columns[1].slot.modulate.a < 0.5 and scene.columns[0].slot.modulate.a > 0.95, "other cards are dimmed")
	check(scene.columns[0].pop.scale.x > 1.05, "chosen card scales up")
	check(visible_count(column_buttons(scene, "guess")) + visible_count(column_buttons(scene, "choose")) == 0, "no card buttons on the reveal")
	check(scene.continue_button.is_visible_in_tree(), "chooser can skip the rest of the reveal")
	check(clock_caption(scene) == tr("MQ_CLOCK_NEXT") and scene.seconds_left <= scene._mode().verdict_cooldown_seconds, "clock counts down to the next turn")
	await capture("quiz-results.png")
	# The verdict cooldown ends the reveal by itself and, with a winner, opens the podium.
	scene._process(scene._mode().verdict_cooldown_seconds + 0.1)
	check(scene.match_over and is_instance_valid(scene.podium), "victory opens podium through OverlayManager after the cooldown")
	check(scene.podium.winner_score_lbl.text.begins_with("3/2"), "podium uses points and actual target")
	await capture("quiz-podium.png")
	scene._request_rematch()
	check(scene.match_state != null and scene.match_state.phase == "IDLE", "rematch starts a fresh match behind the countdown")
	await wait_until(func() -> bool: return scene.phase == MusicQuizMatch.PROPOSING and scene.scores == {1: 0, 2: 0}, 8.0)
	check(scene.phase == MusicQuizMatch.PROPOSING, "rematch restarts proposing after the countdown")
	# Proposal timeout auto-selects, guessing timeout resolves abstentions.
	for card: Card in scene.match_state.options:
		card.url = ""
	scene.seconds_left = 0.0
	scene._process(0.01)
	check(scene.phase == MusicQuizMatch.GUESSING, "proposal timeout makes a valid choice")
	scene.bot_pending.clear()
	scene.seconds_left = 0.0
	scene._process(0.01)
	check(scene.phase == MusicQuizMatch.REVEAL and scene.scores[1] == 2, "duel: the guess timeout awards the chooser once")
	check(seat_text(scene, 1) == "+2" and seat_text(scene, 2) == tr("MQ_SEAT_NO_ANSWER").to_upper(), "reveal chips: chooser +2, silent guesser")
	await settle()
	check(banner_subtitle(scene) == tr("MQ_PB_REVEAL_DUEL_WRONG") % ["Dr. GanjaWeed", 2], "reveal banner summarizes a missed duel")
	# Configure a longer match and force the draw pile to recycle.
	scene._mode().timeline_length = 100
	scene.match_state.winners.clear()
	scene.draw_index = scene.deck.cards.size()
	scene._process(scene._mode().verdict_cooldown_seconds + 0.1)
	check(scene.match_state.active_peer == 2 and scene.draw_index == 5, "cooldown starts the next turn, rotates and recycles the deck")
	check(banner_title(scene) != "" and scene.phase == MusicQuizMatch.PROPOSING, "next proposal opens")
	await settle()
	check(banner_title(scene) == tr("MQ_PB_OPP_CHOOSING") % "BOT" and banner_subtitle(scene) == tr("MQ_PB_OPP_CHOOSING_SUB"), "opponent banner names who is picking")
	check(visible_count(column_buttons(scene, "preview")) + visible_count(column_buttons(scene, "choose")) + visible_count(column_buttons(scene, "guess")) == 0, "others see the cards without buttons")
	check(seat_text(scene, 2) == tr("MQ_SEAT_CHOOSING").to_upper() and seat_text(scene, 1) == tr("SEAT_WAITING").to_upper(), "seat chips: opponent picking, local waiting")
	await capture("quiz-opponent-proposing.png")
	var proposing_turn: int = scene.turn
	scene._process(4.0)
	check(scene.turn == proposing_turn and scene.phase == MusicQuizMatch.PROPOSING, "bot chooser leaves humans at least five seconds before selection")
	var bot: BotPlayer = scene.bots[2]
	bot.musicquiz_bag = [true, false]
	check(bot.decide_musicquiz_guess(3, 5) == 3 and bot.decide_musicquiz_guess(3, 5) != 3, "bot recognition bag generates valid hits and misses")
	scene.match_state.peers.append(3)
	scene.match_state.scores[3] = 0
	scene.scores[3] = 0
	NetworkManager.players[3] = {"name": "Guest", "is_bot": true}
	var extra_bot: BotPlayer = BotPlayer.new()
	extra_bot.setup(3, "Guest", BotDifficultyProfile.DifficultyLevel.MEDIO)
	scene.bots[3] = extra_bot
	scene._accept_choice(2, 0, scene.turn)
	await settle()
	check(visible_count(column_buttons(scene, "guess")) == 5 and visible_count(column_buttons(scene, "choose")) == 0, "guessers get one answer button per card")
	check(banner_title(scene) == tr("MQ_PB_GUESS") % "BOT" and banner_subtitle(scene) == tr("MQ_PB_GUESS_FAST_SUB") % [5, 1], "guesser banner asks which card the chooser picked, with the keys and the speed bonus")
	# Two guessers still answering: a disturbance from the local guesser hits one, so it costs
	# its base price; the bar shows what the host would charge.
	scene._update_powers()
	var steal: PowerCard = scene.power_bar.cards.get(PowerCatalog.TIME_STEAL) as PowerCard
	check(steal != null and steal._cost == scene._mode().power_price(PowerCatalog.TIME_STEAL, 1), "the power bar shows a disturbance's real price")
	check(seat_text(scene, 1) == tr("MQ_SEAT_ANSWERING_ME").to_upper() and seat_text(scene, 3) == tr("MQ_SEAT_THINKING").to_upper() and seat_text(scene, 2) == tr("MQ_SEAT_CHOSE").to_upper(), "seat chips while guessing")
	await capture("quiz-guessing-guesser.png")
	# Before the track plays (the tape's lead-in) an answer is refused and the buttons say so.
	if scene.tape_drop.is_holding():
		check(column_buttons(scene, "guess")[1].disabled, "no answer during the lead-in: the answer buttons wait for the track")
		scene.columns[1].card.clicked.emit(scene.columns[1].card)
		check(scene.chosen_local < 0 and not scene.match_state.guesses.has(1), "a click before the track plays answers nothing")
		scene.tape_drop.end_hold()
		await settle()
	# Card click answers, exactly like the button.
	scene.columns[1].card.clicked.emit(scene.columns[1].card)
	check(scene.chosen_local == 1 and scene.match_state.guesses.get(1, -1) == 1, "card click answers like the button")
	check(not scene.feedback.points_label.visible, "accepted Quiz guess does not disclose correctness before reveal")
	await settle()
	check(banner_subtitle(scene) == tr("MQ_PB_GUESS_DONE_SUB"), "banner confirms the answer was sent")
	check(seat_text(scene, 1) == tr("MQ_SEAT_ANSWERED").to_upper() and scene.answered_peers.has(1) and not scene.answered_peers.has(3), "answering shows HA RISPOSTO without revealing the choice")
	check(scene.columns[1].guess_button.text == tr("MQ_BTN_YOUR_ANSWER") and scene.columns[1].guess_button.theme_type_variation == &"ActionGo", "answered card is tagged as the local answer")
	var other_buttons_disabled: bool = true
	for index: int in [0, 2, 3, 4]:
		other_buttons_disabled = other_buttons_disabled and scene.columns[index].guess_button.disabled
	check(other_buttons_disabled and scene.columns[1].pop.scale.x > 1.01, "other answer buttons disable and the answered card is lifted")
	scene._request_guess(2)
	press(scene, KEY_3)
	check(scene.match_state.guesses[1] == 1, "a guesser cannot change the answer, not even with a number key")
	await capture("quiz-guess-sent.png")
	scene._accept_guess(3, 0, scene.turn)
	check(scene.feedback.flash.theme_type_variation == &"MusicabandaFlashKo" and scene.feedback.points_label.text == tr("MBF_SCORE_POP") % 0, "wrong Quiz guess gets a red localized verdict with unchanged scoring")
	await settle()
	var bonus: int = 1 if (scene.last_result["fast"] as Array).has(3) else 0
	check(banner_subtitle(scene) == tr("MQ_PB_REVEAL_SOME") % [1, 3, "Bot"], "storyteller rule: one of two got it, the chooser and the right guesser score")
	check(scene.last_result["points_awarded"] == {2: 3, 3: 3 + bonus} and seat_text(scene, 2) == "+3", "the chooser and the right guesser get 3 (got %s)" % scene.last_result["points_awarded"])
	var right_chip: String = (tr("MQ_SEAT_FAST") % 4).to_upper() if bonus > 0 else "+3"
	check(seat_text(scene, 3) == right_chip and seat_text(scene, 1) == tr("MQ_SEAT_WRONG").to_upper(), "reveal chips: right guesser and wrong guesser")
	check(tag_texts(scene, 0) == ["GUEST ✓"] and tag_texts(scene, 1) == ["DR. GANJA… ✗"], "reveal tags: green under the right card, pink under the wrong one")
	check(not scene.continue_button.is_visible_in_tree(), "only the chooser gets the continue button")
	await capture("quiz-wrong.png")
	scene._process(scene._mode().verdict_cooldown_seconds + 0.1)
	scene._accept_choice(scene.active_peer, 0, scene.turn)
	scene._player_left(3)
	check(scene.phase == MusicQuizMatch.PROPOSING and scene.match_state.chosen_index == -1, "leaving chooser cancels pending round without awarding points")
	scene._player_left(2)
	check(scene.match_over, "fewer than two remaining players ends match")
	# A full table: eight compact seats still fit the canvas.
	NetworkManager.players = {}
	scene.scores = {}
	for peer: int in range(1, 9):
		NetworkManager.players[peer] = {"name": "Giocatore %d" % peer, "is_bot": peer > 1}
		scene.scores[peer] = peer % 3
	scene.match_over = false
	scene.phase = MusicQuizMatch.PROPOSING
	scene.active_peer = 3
	for target: int in [10, 100]:
		scene._mode().timeline_length = target
		scene._update_seats()
		await settle()
		var seats_ok: bool = scene.seat_nodes.size() == 8
		for seat: PlayerSeat in scene.seats_row.get_children():
			var seat_rect: Rect2 = seat.get_global_rect()
			seats_ok = seats_ok and seat_rect.position.x >= 0.0 and seat_rect.end.x <= get_viewport().get_visible_rect().size.x
		check(seats_ok, "eight compact seats fit the canvas with a target of %d" % target)
		await capture("quiz-eight-players-%d.png" % target)
	scene.match_over = true
	var modal: GameRulesModal = load("res://scenes/overlays/GameRulesModal.tscn").instantiate() as GameRulesModal
	modal.setup(scene._mode().to_dict(), true)
	add_child(modal)
	check(modal._quiz_sliders.size() == scene._mode().rule_fields().size() and modal._quiz_sliders.has("encore_cost") and not modal._quiz_sliders["cards_per_turn"].editable, "quiz settings (powers included) exist and respect read-only guests")
	modal.queue_free()
	scene.on_exit()
	scene.queue_free()
	scene = null
	OverlayManager.modal_container = null
	GameRules.set_mode(GameRules.GameModeType.CLASSIC)
	await get_tree().process_frame
	await get_tree().process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(fixture_path))
	get_tree().quit(0 if failures == 0 else 1)
