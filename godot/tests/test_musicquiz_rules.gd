extends Node

var failures: int = 0

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

func _ready() -> void:
	var mode: MusicQuizGameMode = MusicQuizGameMode.new()
	check(mode.cards_per_turn == 5 and mode.guess_timeout_seconds == 30.0, "five options and 30 seconds by default")
	check(mode.timeline_length == 10 and mode.starting_anchor_cards == 0, "ten points, no anchors")
	_check_storyteller_rule(mode)
	_check_duel(mode)
	_check_speed_bonus(mode)
	_check_disturbance_price(mode)
	var result: Dictionary = mode.resolve_musicquiz_guesses(1, 2, 5, {1: 2, 99: 2, 2: "2"}, [1, 2, 3])
	check(result["correct_guessers"].is_empty(), "chooser, outsiders and non-integer guesses excluded")
	result = mode.resolve_musicquiz_guesses(1, -1, 5, {2: -1}, [1, 2])
	check(result["points_awarded"].is_empty(), "invalid choice cannot award points")
	mode.from_dict({"timeline_length": 17, "cards_per_turn": 4, "guess_timeout_seconds": 45.0, "points_storyteller_hit": 4, "points_all_or_none": 5, "speed_bonus_points": 0, "tokens_storyteller_hit": 3, "tokens_all_or_none": 0, "disturbance_targets_per_token": 3})
	var restored: MusicQuizGameMode = MusicQuizGameMode.new()
	restored.from_dict(mode.to_dict())
	check(restored.to_dict() == mode.to_dict(), "all custom quiz settings round-trip")
	result = restored.resolve_musicquiz_guesses(1, 0, 4, {2: 0}, [1, 2], [2])
	check(result["points_awarded"] == {2: 5} and result["tokens_awarded"].is_empty(), "custom scoring is used, a zero speed bonus is off, zero tokens are left out")
	restored.from_dict({"timeline_length": -5, "cards_per_turn": 0, "guess_timeout_seconds": -10.0, "points_storyteller_hit": -1, "speed_bonus_points": 9})
	check(restored.timeline_length == 1 and restored.cards_per_turn == 2 and restored.guess_timeout_seconds == 5.0 and restored.points_storyteller_hit == 1 and restored.speed_bonus_points == 5, "invalid configuration clamped to playable values")
	restored.reset_to_defaults()
	check(restored.to_dict() == MusicQuizGameMode.new().to_dict(), "reset restores quiz defaults")
	GameRules.set_mode(GameRules.GameModeType.MUSICQUIZ)
	check(GameRules.active_mode is MusicQuizGameMode and GameRules.get_mode_name(GameRules.GameModeType.MUSICQUIZ) == "MusicQuiz", "quiz registered and selectable")
	GameRules.set_mode(GameRules.GameModeType.CLASSIC)
	check(GameRules.active_mode is ClassicGameMode and GameRules.active_mode.starting_anchor_cards == 1, "classic rules remain independent")
	get_tree().quit(0 if failures == 0 else 1)

## Dixit's storyteller rule (docs/GAME_AUDIT.md §3.2), at a table of four: one chooser, three
## guessers. Nobody answers fast here, so no speed bonus.
func _check_storyteller_rule(mode: MusicQuizGameMode) -> void:
	check(mode.points_storyteller_hit == 3 and mode.points_all_or_none == 2 and mode.speed_bonus_points == 1, "defaults: 3 when some get it, 2 when all or none, +1 for speed")
	var table: Array = [1, 2, 3, 4]
	var result: Dictionary = mode.resolve_musicquiz_guesses(1, 2, 5, {2: 2, 3: 0, 4: 2}, table)
	check(result["outcome"] == MusicQuizGameMode.OUTCOME_SOME and result["points_awarded"] == {1: 3, 2: 3, 4: 3}, "some get it: the chooser and each right guesser get 3, the wrong one nothing (got %s)" % result["points_awarded"])
	check(result["tokens_awarded"] == {1: 2, 2: 2, 4: 2}, "the tokens follow the same split")
	result = mode.resolve_musicquiz_guesses(1, 2, 5, {2: 2, 3: 2, 4: 2}, table)
	check(result["outcome"] == MusicQuizGameMode.OUTCOME_ALL and result["points_awarded"] == {2: 2, 3: 2, 4: 2} and result["active_peer_points"] == 0, "everybody gets it: too easy, the chooser 0 and every guesser 2")
	result = mode.resolve_musicquiz_guesses(1, 2, 5, {2: 0, 3: 4}, table)
	check(result["outcome"] == MusicQuizGameMode.OUTCOME_NONE and result["points_awarded"] == {2: 2, 3: 2}, "nobody gets it: too hard, the chooser 0, every guesser who answered 2, the silent one nothing")
	check(result["tokens_awarded"] == {2: 1, 3: 1}, "all or none: one token to each who answered")
	result = mode.resolve_musicquiz_guesses(1, 2, 5, {}, table)
	check(result["outcome"] == MusicQuizGameMode.OUTCOME_NONE and result["points_awarded"].is_empty(), "nobody answers: nobody scores, the chooser included")
	result = mode.resolve_musicquiz_guesses(1, 2, 5, {2: 2}, table)
	check(result["outcome"] == MusicQuizGameMode.OUTCOME_SOME and result["points_awarded"] == {1: 3, 2: 3}, "a silent guesser counts as wrong: one of three right is 'some'")

## A table of two: the storyteller rule has no middle, so it is symmetric.
func _check_duel(mode: MusicQuizGameMode) -> void:
	var result: Dictionary = mode.resolve_musicquiz_guesses(1, 2, 5, {2: 2}, [1, 2])
	check(result["outcome"] == MusicQuizGameMode.OUTCOME_DUEL_RIGHT and result["points_awarded"] == {2: 2} and result["tokens_awarded"] == {2: 1}, "duel: a right guess pays the guesser 2")
	result = mode.resolve_musicquiz_guesses(1, 2, 5, {2: 0}, [1, 2])
	check(result["outcome"] == MusicQuizGameMode.OUTCOME_DUEL_WRONG and result["points_awarded"] == {1: 2} and result["active_peer_points"] == 2, "duel: a wrong guess pays the chooser 2")
	result = mode.resolve_musicquiz_guesses(1, 2, 5, {}, [1, 2])
	check(result["points_awarded"] == {1: 2}, "duel: no answer pays the chooser too")
	check(mode.right_answer_points(1) == 2 and mode.right_answer_points(3) == 3, "what a right answer is worth: 2 in a duel, 3 otherwise")

## The host's clock decides who was fast; only a right answer gets the bonus.
func _check_speed_bonus(mode: MusicQuizGameMode) -> void:
	check(mode.is_fast_answer(30.0) and mode.is_fast_answer(15.0) and not mode.is_fast_answer(14.9), "fast means inside the first half of the guessing time")
	check(not mode.is_fast_answer(INF), "an answer with no clock is never fast")
	var result: Dictionary = mode.resolve_musicquiz_guesses(1, 2, 5, {2: 2, 3: 0, 4: 2}, [1, 2, 3, 4], [2, 3])
	check(result["points_awarded"] == {1: 3, 2: 4, 4: 3} and result["fast"] == [2], "the fast right guesser gets +1, a fast wrong one nothing")
	result = mode.resolve_musicquiz_guesses(1, 2, 5, {2: 2}, [1, 2], [2])
	check(result["points_awarded"] == {2: 3}, "the bonus applies in a duel too")

## A disturbance costs more the more guessers it hits; a help never does.
func _check_disturbance_price(mode: MusicQuizGameMode) -> void:
	var base: int = mode.power_cost(PowerCatalog.TIME_STEAL)
	check(mode.power_price(PowerCatalog.TIME_STEAL, 1) == base and mode.power_price(PowerCatalog.TIME_STEAL, 2) == base, "one or two targets: the base price")
	check(mode.power_price(PowerCatalog.TIME_STEAL, 3) == base + 1 and mode.power_price(PowerCatalog.TIME_STEAL, 7) == base + 3, "base + floor((targets - 1) / 2)")
	check(mode.power_price(PowerCatalog.ENCORE, 7) == mode.power_cost(PowerCatalog.ENCORE), "a help keeps its price")
	var fixed: MusicQuizGameMode = MusicQuizGameMode.new()
	fixed.disturbance_targets_per_token = 0
	check(fixed.power_price(PowerCatalog.TIME_STEAL, 7) == base, "0 keeps the price fixed")
	var state: MusicQuizMatch = MusicQuizMatch.new()
	state.setup(mode, [1, 2, 3, 4, 5])
	var cards: Array[Card] = []
	for index: int in 5:
		cards.append(Card.from_dict({"title": "T%d" % index, "artist": "A", "year": 1980 + index, "url": "u%d" % index}))
	state.start_turn(cards)
	state.choose(1, 0, state.turn)
	state.tokens[1] = base
	check(not state.can_fire(1, PowerCatalog.TIME_STEAL, state.turn, 30.0), "four targets: the base price is not enough")
	state.tokens[1] = base + 1
	var shot: Dictionary = state.fire_power(1, PowerCatalog.TIME_STEAL, state.turn, 30.0)
	check(not shot.is_empty() and shot["price"] == base + 1 and state.tokens[1] == 0, "the host charges the scaled price")
