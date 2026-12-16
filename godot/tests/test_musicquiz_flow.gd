extends Node

var failures: int = 0

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

func _ready() -> void:
	var mode: MusicQuizGameMode = MusicQuizGameMode.new()
	mode.timeline_length = 2
	var state: MusicQuizMatch = MusicQuizMatch.new()
	state.setup(mode, [1, 2, 3])
	var cards: Array[Card] = []
	for index: int in range(5):
		cards.append(Card.from_dict({"title": "Song %d" % index, "artist": "Artist", "year": 2000 + index, "url": "https://example.invalid/secret-%d.m4a" % index}))
	state.start_turn(cards)
	check(state.phase == MusicQuizMatch.PROPOSING and state.active_peer == 1, "proposing starts with first seat")
	check(not state.choose(2, 0, 1) and not state.choose(1, 5, 1), "only active seat may choose a valid option")
	check(not state.submit_guess(2, 0, 1), "guesses rejected before a choice")
	check(state.choose(1, 3, 1) and state.phase == MusicQuizMatch.GUESSING, "valid choice begins guessing")
	check(not state.choose(1, 2, 1), "chosen option cannot change during guessing")
	var projection: Array[Dictionary] = state.public_options()
	check(projection.size() == 5 and projection[3]["title"] == "Song 3", "all five face-up options are public")
	check(not projection[3].has("url") and not projection[3].has("chosen_card_index") and not projection[3].has("guesses"), "projection omits audio association, solution and answers")
	check(not state.submit_guess(1, 3, 1) and not state.submit_guess(99, 3, 1), "chooser and outsiders cannot guess")
	check(not state.submit_guess(2, -1, 1) and not state.submit_guess(2, 5, 1), "out-of-range answers rejected")
	check(not state.submit_guess(2, 3, 0), "stale turn response rejected")
	check(state.submit_guess(2, 3, 1) and not state.submit_guess(2, 2, 1), "one immutable answer per opponent")
	check(not state.all_answered(), "waits for remaining opponent")
	check(state.submit_guess(3, 0, 1) and state.all_answered(), "all answers permit early resolution")
	var result: Dictionary = state.resolve()
	check(state.phase == MusicQuizMatch.REVEAL and result["scores"][2] == 3 and result["scores"][1] == 3 and result["scores"][3] == 0, "reveal applies the storyteller award: the chooser and the right guesser 3, the wrong one 0")
	check(result["chosen_card"]["title"] == "Song 3" and result["guesses"] == {2: 3, 3: 0}, "only reveal exposes solution and all answers")
	check(state.winners == [1, 2], "custom victory target reached")
	check(state.resolve().is_empty() and state.scores[2] == 3, "repeated resolution cannot double award")
	state.setup(mode, [1, 2, 3])
	state.scores[2] = 1
	state.scores[3] = 1
	state.start_turn(cards)
	state.choose(1, 0, state.turn)
	state.submit_guess(2, 0, state.turn)
	state.submit_guess(3, 0, state.turn)
	state.resolve()
	check(state.winners == [2, 3], "simultaneous winners preserved")
	state.start_turn(cards)
	check(state.active_peer == 2 and state.turn == 2 and state.guesses.is_empty(), "next turn rotates and clears old answers")
	state.choose(2, 1, 2)
	result = state.resolve()
	check(result["active_peer_points"] == 0 and result["points_awarded"].is_empty(), "timeout without answers awards nobody, the chooser included")
	# A leaver never makes the rotation skip a seat or repeat one.
	state.setup(mode, [1, 2, 3])
	state.start_turn(cards)
	state.start_turn(cards)
	state.remove_peer(2)
	state.start_turn(cards)
	var after_chooser_left: int = state.active_peer
	state.start_turn(cards)
	check(after_chooser_left == 3 and state.active_peer == 1, "the chooser leaving hands the next turn to the seat after them")
	state.setup(mode, [1, 2, 3])
	state.start_turn(cards)
	state.remove_peer(3)
	state.start_turn(cards)
	var after_other_left: int = state.active_peer
	state.start_turn(cards)
	check(after_other_left == 2 and state.active_peer == 1, "a leaver after the chooser keeps the order")
	# Bots stop "thinking" once every human has answered.
	var pending: Dictionary = {2: 30.0, 3: 0.2}
	var bot_seats: Dictionary = {2: true, 3: true}
	BotPlayer.hurry_when_humans_done(pending, [1, 2, 3], {}, bot_seats)
	check(pending[2] == 30.0, "a human still answering: the bots keep their time")
	BotPlayer.hurry_when_humans_done(pending, [1, 2, 3], {1: 0}, bot_seats)
	check(pending[2] <= BotPlayer.HURRY_SECONDS.y and pending[3] == 0.2, "every human answered: the bots answer within a second, a quicker one stays quicker")
	GameRules.set_mode(GameRules.GameModeType.MUSICQUIZ)
	NetworkManager.players = {1: {"name": "Host"}, 2: {"name": "Guest"}}
	GameSession.selected_deck_path = "res://data/decks/megamix-1.json"
	# Instantiate presentation without starting authority: the transport/UI handlers
	# are exercised with exactly the public payloads the server sends.
	var scene: MusicQuizScene = load("res://scenes/app/MusicQuizScene.tscn").instantiate() as MusicQuizScene
	scene.ready_peers = {1: true}
	add_child(scene)
	await get_tree().process_frame
	# `result` is turn 2: peer 2 chose and nobody answered. The local peer (1) is a guesser.
	scene._client_propose(projection, 2, 2, {1: 0, 2: 0})
	check(scene.columns.size() == 5 and scene.options_row.get_child_count() == 5, "scene renders five face-up alternatives")
	check(scene.seat_nodes.size() == 2 and scene.find_children("*", "OpponentSeat", true, false).is_empty(), "scene shows one PlayerSeat per player and no OpponentSeat")
	scene._client_guessing("", 2)
	check(scene.phase == MusicQuizMatch.GUESSING, "client starts guessing")
	scene._client_answered(2, 2)
	check(scene.answered_peers.has(2) and not scene.answered_peers.has(1), "client learns who answered, not what")
	scene._client_results(result)
	check(scene.phase == MusicQuizMatch.REVEAL and scene.scores == result["scores"], "client applies the revealed scores")
	await get_tree().create_timer(0.4).timeout
	var title: Label = scene.phase_banner.title_label
	var subtitle: Label = scene.phase_banner.subtitle_label
	check(title.text == (tr("MQ_PB_REVEAL") % ["Song 1", "Artist"]).to_upper(), "reveal banner names the track")
	check(subtitle.text == tr("MQ_PB_REVEAL_NONE") % 2, "reveal banner shows the awards")
	check((scene.seat_nodes[2] as PlayerSeat).status_label.text == tr("MQ_SEAT_CHOSE").to_upper() and (scene.seat_nodes[1] as PlayerSeat).status_label.text == tr("MQ_SEAT_NO_ANSWER").to_upper(), "seats show the chooser without points and the silent guesser")
	check(not scene.continue_button.visible and scene.seconds_left <= scene._mode().verdict_cooldown_seconds, "guessers wait for the cooldown without a continue button")
	scene._client_propose(projection, 1, 3, {1: 0, 2: 3})
	scene._client_guessing("", 3)
	scene._client_results({"chosen_card": projection[0], "chosen_card_index": 0, "guesses": {}, "correct_guessers": [], "points_awarded": {1: 3}, "active_peer_points": 3, "scores": {1: 3, 2: 3}, "active_peer": 1, "turn": 3, "winners": []})
	check(scene.continue_button.visible, "the chooser gets the continue button on the reveal")
	scene.queue_free()
	state = null
	scene = null
	GameRules.set_mode(GameRules.GameModeType.CLASSIC)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().quit(0 if failures == 0 else 1)
