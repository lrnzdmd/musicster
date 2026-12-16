extends Node

## The answer-round modes (docs/GAME_DESIGN_PROPOSALS.md §1.1, §1.3, §1.9): the scoring of
## Bersaglio, Re della Decade and Prima o Dopo, the match state, and a solo match with a bot
## played through the scene for each mode.
##
## Run: godot --headless --path godot res://tests/test_answer_round.tscn

var failures: int = 0

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

## Lets the turn handoff finish (lead-in, then the wait for the track): the clock runs from here.
func drop_tape(scene: AnswerRoundScene) -> void:
	for step: int in 100:
		if not scene.tape_drop.is_holding():
			return
		scene._process(0.25)

func _ready() -> void:
	_check_bersaglio()
	_check_decade()
	_check_prima_o_dopo()
	_check_match()
	# The podium is a modal: it needs somewhere to go, as Main's overlay layer would be.
	var container: Control = Control.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	OverlayManager.modal_container = container
	for mode_type: int in [GameRules.GameModeType.BERSAGLIO, GameRules.GameModeType.RE_DELLA_DECADE, GameRules.GameModeType.PRIMA_O_DOPO]:
		await _check_scene(mode_type)
	OverlayManager.modal_container = null
	GameRules.set_mode(GameRules.GameModeType.CLASSIC)
	print("ANSWER ROUND RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

func _card(year: int, index: int = 0) -> Card:
	return Card.from_dict({"title": "Song %d" % index, "artist": "Band", "year": year, "url": "https://example.invalid/%d.m4a" % index})

func _check_bersaglio() -> void:
	print("\n[GROUP] Bersaglio")
	var mode := BersaglioGameMode.new()
	var cards: Array[Card] = [_card(1985)]
	var scale: Array[int] = []
	for off: int in 7:
		scale.append(mode.points_for(1985 + off, cards, 0))
	check(scale == [5, 4, 3, 2, 1, 0, 0], "continuous: exact 5, then a point less per year (got %s)" % [scale])
	check(mode.points_for(1981, cards, 0) == mode.points_for(1989, cards, 0), "too early and too late score the same")
	mode.band_scale = 2.0
	check(mode.points_for(1987, cards, 0) == 4 and mode.points_for(1988, cards, 0) == 3 and mode.points_for(1975, cards, 0) == 0 and mode.points_for(1977, cards, 0) == 1, "a band scale of 200% costs a point every two years")
	mode.band_scale = 0.5
	check(mode.points_for(1986, cards, 0) == 3, "a band scale of 50% costs two points a year")
	var reissue: Card = Card.from_dict({"title": "Bohemian Rhapsody (Remastered 2011)", "artist": "Queen", "year": 2011})
	var fixed: Card = reissue.with_year(1975)
	check(reissue.has_doubtful_year() and not mode.accepts_card(reissue) and mode.accepts_card(fixed) and mode.accepts_card(_card(1985)), "a reissue year nobody corrected is left out of the deal; a corrected one plays")
	var pool: Array[Card] = [reissue, _card(1985, 1), _card(1990, 2)]
	check(mode.playable_cards(pool, 2).size() == 2 and mode.playable_cards(pool, 3).size() == 3, "the doubtful cards are dropped unless too few would be left")
	check(DecadeGameMode.new().accepts_card(reissue), "the decade still plays a reissue")
	check(not mode.is_valid_answer(-1) and mode.is_valid_answer(1999), "a year must be a year")
	check(mode.distance_for(1990, cards) == 5, "the tie-break distance")
	check(mode.answer_kind() == AnswerRoundGameMode.Answer.YEAR and mode.scene_path().ends_with("AnswerRoundScene.tscn"), "Bersaglio plays on the answer-round screen with the year slider")

func _check_decade() -> void:
	print("\n[GROUP] Re della Decade")
	var mode := DecadeGameMode.new()
	var cards: Array[Card] = [_card(1987)]
	check(mode.points_for(1980, cards, 0) == 1 and mode.points_for(1990, cards, 5) == 0, "one point for the right decade, none otherwise")
	check(mode.points_for(1980, cards, 1) == 1 and mode.points_for(1980, cards, 2) == 2, "the third right in a row is worth double")
	check(not mode.is_valid_answer(1985) and mode.is_valid_answer(1980), "only whole decades are answers")
	check(mode.timeline_length == 15 and is_equal_approx(mode.answer_seconds, 8.0), "15 quick rounds of 8 seconds")
	# Near a decade change both decades count (docs/GAME_AUDIT.md §3.5).
	check(mode.boundary_years == 2 and mode.accepted_decades(1979) == [1970, 1980] and mode.accepted_decades(1981) == [1970, 1980], "1979 and 1981 are right as the '70s or the '80s")
	check(mode.accepted_decades(1978) == [1970, 1980] and mode.accepted_decades(1980) == [1970, 1980], "two years on each side of the change")
	check(mode.accepted_decades(1977) == [1970] and mode.accepted_decades(1982) == [1980] and mode.accepted_decades(1985) == [1980], "further in, only the own decade")
	check(mode.points_for(1970, [_card(1981)], 0) == 1 and mode.points_for(1990, [_card(1981)], 0) == 0, "the neighbour scores, a decade further does not")
	var strict := DecadeGameMode.new()
	strict.from_dict({"boundary_years": 0})
	check(strict.accepted_decades(1979) == [1970] and strict.accepted_decades(1980) == [1980], "0 turns the boundary rule off")
	var round_trip := DecadeGameMode.new()
	round_trip.from_dict({"boundary_years": 9})
	check(round_trip.boundary_years == 4 and round_trip.to_dict()["boundary_years"] == 4 and mode.rule_fields().any(func(row: Array) -> bool: return row[1] == "boundary_years"), "the boundary is a clamped rule of the rules modal")
	var bot_right: bool = true
	for attempt: int in 40:
		var guess: int = mode.bot_answer([_card(1979)], 0.0)
		var right: bool = mode.is_right(guess, [_card(1979)])
		if right and guess != 1970:
			bot_right = false
	check(bot_right, "a bot that misses never lands on the accepted neighbour by accident")

func _check_prima_o_dopo() -> void:
	print("\n[GROUP] Prima o Dopo")
	var mode := PrimaODopoGameMode.new()
	var cards: Array[Card] = [_card(1990, 0), _card(1975, 1)]
	check(mode.older_index(cards) == 1 and mode.is_right(1, cards) and not mode.is_right(0, cards), "B is older here")
	check(mode.points_for(1, cards, 0) == 2 and mode.points_for(1, cards, 1) == 2 and mode.points_for(1, cards, 2) == 3 and mode.points_for(1, cards, 5) == 4 and mode.points_for(0, cards, 5) == 0, "2 a right answer, 3 from three in a row, 4 from six (x1.5 / x2)")
	check(not mode.accepts_deal([_card(1990, 0), _card(1990, 1)]) and mode.accepts_deal(cards), "two tracks of the same year are never dealt")
	check(mode.cards_per_round() == 2 and not mode.is_valid_answer(2), "two tracks, answers A or B")
	# The band of years apart narrows from 3-15 to 1-5 over the ten rounds (docs/GAME_AUDIT.md §3.7).
	check(mode.gap_band(1) == Vector2i(3, 15) and mode.gap_band(10) == Vector2i(1, 5), "the first round deals 3-15 years apart, the last 1-5")
	var narrowing: bool = true
	for round_number: int in range(2, 11):
		var band: Vector2i = mode.gap_band(round_number)
		var before: Vector2i = mode.gap_band(round_number - 1)
		narrowing = narrowing and band.y <= before.y and band.x <= before.x and band.x <= band.y
	check(narrowing, "the band never widens round after round")
	var pool: Array[Card] = [_card(1980, 0), _card(1981, 1), _card(1980, 2), _card(2010, 3), _card(1990, 4)]
	mode.arrange_deal(pool, 0, 1)
	check(pool[1].year == 1990, "round 1 moves in a partner 3-15 years apart (got %d)" % pool[1].year)
	pool = [_card(1980, 0), _card(1990, 1), _card(2010, 2), _card(1982, 3)]
	mode.arrange_deal(pool, 0, 10)
	check(pool[1].year == 1982, "the last round wants 1-5 years apart (got %d)" % pool[1].year)
	pool = [_card(1980, 0), _card(1980, 1), _card(2020, 2), _card(1999, 3)]
	mode.arrange_deal(pool, 0, 10)
	check(pool[1].year == 1999, "no partner in the band: the closest to it, never the same year (got %d)" % pool[1].year)
	var custom := PrimaODopoGameMode.new()
	custom.from_dict({"gap_first_min": 10, "gap_first_max": 4, "gap_last_min": 2, "gap_last_max": 8})
	check(custom.gap_first_max == 10 and custom.to_dict()["gap_last_max"] == 8 and mode.rule_fields().size() == 7, "the four band limits are rules, a band's most never below its least")

func _check_match() -> void:
	print("\n[GROUP] AnswerRoundMatch")
	var mode := DecadeGameMode.new()
	mode.timeline_length = 2
	var state := AnswerRoundMatch.new()
	state.setup(mode, [1, 2, 3])
	state.start_round([_card(1987)])
	check(state.phase == AnswerRoundMatch.ANSWER, "a one-track round opens the answers at once")
	check(state.submit(1, 1980, 1) and not state.submit(1, 1990, 1), "one answer per player")
	check(not state.submit(2, 1985, 1) and not state.submit(99, 1980, 1) and not state.submit(2, 1980, 0), "malformed, outsider and stale answers are refused")
	state.submit(2, 1990, 1)
	check(not state.all_answered(), "waits for everybody")
	var result: Dictionary = state.resolve()
	check(result["points"] == {1: 1, 2: 0} and result["right"] == [1] and state.streaks == {1: 1, 2: 0, 3: 0}, "the reveal scores, streaks and a missing answer breaks the streak")
	check(result["answers"] == {1: 1980, 2: 1990}, "the answers leave the host only at the reveal")
	check(not state.is_over(), "one round of two")
	var pair := PrimaODopoGameMode.new()
	var pair_state := AnswerRoundMatch.new()
	pair_state.setup(pair, [1])
	pair_state.start_round([_card(1990, 0), _card(1970, 1)])
	check(pair_state.phase == AnswerRoundMatch.PLAY_FIRST and not pair_state.submit(1, 1, 1), "no answer while the first of a pair plays")
	pair_state.open_answers()
	check(pair_state.submit(1, 1, 1) and pair_state.all_answered(), "answers open with the second track")
	var bersaglio := BersaglioGameMode.new()
	# At 200% a point costs two years: 3 and 4 years off are both worth 3 points.
	bersaglio.band_scale = 2.0
	var tied := AnswerRoundMatch.new()
	tied.setup(bersaglio, [1, 2])
	tied.start_round([_card(1980)])
	tied.submit(1, 1983, 1)
	tied.submit(2, 1984, 1)
	tied.resolve()
	check(tied.scores[1] == tied.scores[2] and tied.ranking() == [1, 2], "a tie goes to the smaller total distance")
	var silent := AnswerRoundMatch.new()
	silent.setup(bersaglio, [1, 2])
	silent.start_round([_card(1980)])
	silent.submit(1, 2010, 1)
	silent.resolve()
	check(silent.scores[1] == silent.scores[2] and silent.distances[2] == 31 and silent.ranking() == [1, 2], "not answering adds more distance than the worst answer: it never wins a tie")

## A solo match with one bot, driven through the scene's own handlers.
func _check_scene(mode_type: int) -> void:
	GameRules.set_mode(mode_type)
	var label: String = GameRules.GameModeType.keys()[mode_type]
	print("\n[GROUP] %s screen" % label)
	(GameRules.active_mode as AnswerRoundGameMode).timeline_length = 2
	NetworkManager.players = {1: {"name": "Host"}, 2: {"name": "Bot", "is_bot": true, "difficulty": BotDifficultyProfile.DifficultyLevel.ESPERTO}}
	GameSession.selected_deck_path = "res://data/decks/megamix-1.json"
	var scene: AnswerRoundScene = load("res://scenes/app/AnswerRoundScene.tscn").instantiate() as AnswerRoundScene
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	check(scene.match_state != null and scene.seat_nodes.size() == 2, "the host starts the match and seats both players")
	scene._start_round()
	await get_tree().process_frame
	var mode: AnswerRoundGameMode = scene._mode()
	check(scene.tape_drop.is_holding() and scene.seconds_left == scene.phase_duration, "the round clock waits full for the handoff")
	drop_tape(scene)
	if mode.answer_kind() == AnswerRoundGameMode.Answer.ORDER:
		check(scene.phase == AnswerRoundMatch.PLAY_FIRST and scene.order_picker.visible, "a pair starts with track A and the A/B picker")
		scene._process(mode.get("track_seconds") + 0.1)
		drop_tape(scene)
	check(scene.phase == AnswerRoundMatch.ANSWER, "answers are open")
	if mode.answer_kind() == AnswerRoundGameMode.Answer.ORDER:
		var window: float = scene.seconds_left
		check(scene.order_picker.replay_available, "track B on: the replay of A is offered")
		scene._replay_track_a()
		check(scene.replay_left > 0.0 and not scene.order_picker.replay_available and is_equal_approx(scene.seconds_left, window), "replaying A is local: the window does not move")
		var replay: float = scene.replay_left
		scene._replay_track_a()
		check(is_equal_approx(scene.replay_left, replay), "only once per round")
		scene._tick_replay(replay + 0.01)
		check(scene.replay_left == 0.0 and scene.cassette.is_playing, "then track B plays again")
	var truth: Array[Card] = scene.match_state.cards
	var right: int = truth[0].year
	match mode.answer_kind():
		AnswerRoundGameMode.Answer.DECADE:
			right = PowerState.decade_of(truth[0].year)
		AnswerRoundGameMode.Answer.ORDER:
			right = (mode as PrimaODopoGameMode).older_index(truth)
	scene._request_answer(right)
	check(scene.my_answer == right and scene.answered_peers.has(1), "my answer is locked and the table learns I answered")
	# One frame per second of the window: the bot answers on its own schedule inside it.
	while scene.phase == AnswerRoundMatch.ANSWER and scene.seconds_left > 0.0:
		scene._process(1.0)
	await get_tree().process_frame
	check(scene.phase == AnswerRoundMatch.REVEAL and not scene.last_result.is_empty(), "the bot answers in time and the round is revealed")
	check(int(scene.scores[1]) > 0, "my right answer scored")
	if mode.answer_kind() == AnswerRoundGameMode.Answer.YEAR:
		check(scene.year_ruler.visible and not scene.year_picker.visible, "Bersaglio reveals on the year ruler")
	scene._process(mode.verdict_cooldown_seconds + 1.1)
	await get_tree().process_frame
	check(scene.round_number == 2, "the next round starts after the reveal")
	if mode.answer_kind() == AnswerRoundGameMode.Answer.YEAR:
		drop_tape(scene)
		check(not scene.year_picker.moved, "a new round's slider starts untouched")
		scene.year_picker._step(1)
		scene._process(scene.seconds_left + 0.01)
		check(scene.my_answer == scene.year_picker.year, "a year moved but not locked goes in when the clock runs out")
	# Prima o Dopo's round is two windows, two tape lead-ins and the answers' grace second.
	for step: int in 60:
		if scene.match_over:
			break
		scene._process(1.0)
	await get_tree().process_frame
	check(scene.match_over and scene.podium != null, "the last round opens the podium")
	scene.on_exit()
	scene.queue_free()
	await get_tree().process_frame
