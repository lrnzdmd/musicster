extends Node

## The power system (docs/GAME_DESIGN_PROPOSALS.md §2): the catalogue, the authority state shared
## by the modes (PowerState) and what each new power does in Musicabanda.
##
## Run: godot --headless --path godot res://tests/test_powers.tscn

var failures: int = 0

func check(value: bool, label: String) -> void:
	print("[ok] " if value else "[FAIL] ", label)
	if not value:
		failures += 1

func _ready() -> void:
	_check_catalogue()
	_check_power_state()
	_check_musicabanda_powers()
	_check_musicquiz_powers()
	print("POWERS RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

func _cards() -> Array[Card]:
	var cards: Array[Card] = []
	for index: int in range(6):
		cards.append(Card.from_dict({"title": "Song %d" % index, "artist": "Band %d" % index, "year": 1971 + index * 7, "url": "secret%d" % index}))
	return cards

func _check_catalogue() -> void:
	print("\n[GROUP] catalogue")
	var ids: Array[String] = PowerCatalog.all_ids()
	check(ids.size() == 16, "six Musicabanda disturbances, five new ones and five helps")
	var missing: Array[String] = []
	for id: String in ids:
		var spec: PowerSpec = PowerCatalog.get_spec(id)
		if spec == null or spec.id != id:
			missing.append(id)
			continue
		if tr("MB_FX_%s" % id.to_upper()) == "MB_FX_%s" % id.to_upper() or tr("MB_FX_%s_DESC" % id.to_upper()) == "MB_FX_%s_DESC" % id.to_upper():
			missing.append(id + " (text)")
	check(missing.is_empty(), "every power has a spec, a title and a description %s" % [missing])
	for id: String in PowerCatalog.HELPS:
		if not PowerCatalog.get_spec(id).is_help():
			missing.append(id)
	check(missing.is_empty(), "the helps are helps")
	var audio: Array[String] = []
	for id: String in ids:
		if PowerCatalog.get_spec(id).audio:
			audio.append(id)
	audio.sort()
	check(audio == ["blackout", "pitch", "slowdown", "tape_jam", "vuvuzela"], "earmuffs stop exactly the audio disturbances %s" % [audio])
	check(not PowerCatalog.description("time_steal").contains("%"), "a description gets its number filled in")

func _check_power_state() -> void:
	print("\n[GROUP] PowerState")
	var mode: MusicabandaGameMode = MusicabandaGameMode.new()
	var tokens: Dictionary = {1: 10, 2: 10, 3: 10}
	var powers: PowerState = PowerState.new(mode, tokens)
	var fired: Dictionary = powers.fire(2, "pitch", [1])
	check(fired["targets"] == [1] and tokens[2] == 8 and powers.has_effect(1, "pitch"), "a disturbance charges the firer and lands on the target")
	check(powers.fire(3, "pitch", [1]).is_empty(), "a disturbance's cooldown is shared by every opponent")
	check(not powers.fire(1, "encore", [1]).is_empty() and powers.fire(1, "encore", [1]).is_empty(), "a help recharges for its owner...")
	check(not powers.fire(2, "encore", [2]).is_empty(), "...and not for anyone else")
	powers.fire(1, "earmuffs", [1])
	var shot: Dictionary = powers.fire(3, "vuvuzela", [1])
	check(shot["blocked"] == [1] and not powers.has_effect(1, "vuvuzela") and tokens[3] == 5, "earmuffs block an audio disturbance; the tokens are still spent")
	check(powers.fire(3, "time_steal", [1])["targets"] == [1], "earmuffs do not stop time theft")
	check(not powers.fire(1, "double_down", [1]).is_empty() and powers.is_armed(1, "double_down"), "double down waits for the next answer")
	tokens[1] = 10
	check(powers.fire(1, "double_down", [1]).is_empty(), "double down is once per turn")
	check(powers.consume_armed(1, "double_down") and not powers.consume_armed(1, "double_down"), "the answer uses it up")
	powers.clear_effects()
	check(powers.has_effect(1, "earmuffs") and not powers.has_effect(1, "pitch"), "a new question ends the disturbances but not the shield")
	powers.reset_turn()
	check(not powers.fire(1, "double_down", [1]).is_empty(), "a new turn gives double down back")
	var expired: Array[Dictionary] = powers.tick(100.0)
	check(powers.effects_on(1).is_empty() and powers.cooldowns_for(2).is_empty(), "effects and cooldowns run out (%d expired)" % expired.size())
	var dropped: Array[int] = PowerState.fifty_fifty_drop(6, 2)
	check(dropped.size() == 2 and not dropped.has(2), "fifty-fifty drops half of the five wrong options, never the right one")
	check(PowerState.fifty_fifty_drop(2, 0).is_empty(), "with one wrong option there is nothing to halve")
	check(PowerState.decade_of(1987) == 1980 and PowerState.decade_of(2000) == 2000, "the decade of a year")

func _check_musicabanda_powers() -> void:
	print("\n[GROUP] new powers in Musicabanda")
	var mode: MusicabandaGameMode = MusicabandaGameMode.new()
	var state: MusicabandaMatch = MusicabandaMatch.new()
	state.setup(mode, [1, 2])
	state.next_turn()
	state.new_question(_cards(), 3)
	check(not state.activate_effect(2, "encore", state.turn, state.question), "an opponent cannot fire a help")
	check(not state.activate_effect(1, "time_steal", state.turn, state.question), "the active player cannot disturb themselves")
	var steal: Dictionary = state.fire_power(2, "time_steal", state.turn, state.question)
	check(is_equal_approx(state.seconds_left, 25.0) and is_equal_approx(steal["seconds_left"], 25.0), "time theft takes five seconds")
	state.seconds_left = 4.0
	state.cooldowns.clear()
	state.fire_power(2, "time_steal", state.turn, state.question)
	check(is_equal_approx(state.seconds_left, 3.0), "time theft never goes below three seconds")
	var encore: Dictionary = state.fire_power(1, "encore", state.turn, state.question)
	check(encore.get("restart", false) and is_equal_approx(state.seconds_left, 8.0), "encore restarts the track and gives five seconds back")
	var fifty: Dictionary = state.fire_power(1, "fifty_fifty", state.turn, state.question)
	check((fifty["secret"]["dropped"] as Array).size() == 2 and not (fifty["secret"]["dropped"] as Array).has(3), "fifty-fifty tells only which wrong options to drop")
	state.tokens[1] = 10
	var hint: Dictionary = state.fire_power(1, "decade_hint", state.turn, state.question)
	check(hint["secret"] == {"decade": 1990}, "the decade hint tells the decade and nothing else")
	state.fire_power(1, "double_down", state.turn, state.question)
	check(state.guess(1, 3, state.turn, state.question) == 2 and state.scores[1] == 2, "double down doubles a right answer")
	state.new_question(_cards(), 0)
	check(state.guess(1, 1, state.turn, state.question) == -1, "and is used up by it")
	var hardcore: MusicabandaHardcoreGameMode = MusicabandaHardcoreGameMode.new()
	check(not hardcore.available_powers().has("fifty_fifty") and not hardcore.available_powers().has("shuffle") and hardcore.available_powers().has("encore"), "Hardcore drops the powers that need option cards")
	var rules: Dictionary = mode.to_dict()
	check(rules.has("pitch_cost") and rules.has("double_down_cost") and rules["blackout_cost"] == 4, "every offered power is priced in the rules")
	var custom: MusicabandaGameMode = MusicabandaGameMode.new()
	custom.from_dict({"encore_cost": 7, "mini_cost": 9})
	check(custom.power_cost("encore") == 7 and custom.power_cost("crazy") == 9, "costs load, the old 'mini' key included")
	custom.reset_to_defaults()
	check(custom.power_cost("encore") == 3, "reset restores the catalogue prices")

func _check_musicquiz_powers() -> void:
	print("\n[GROUP] MusicQuiz economy and powers")
	var mode: MusicQuizGameMode = MusicQuizGameMode.new()
	check(mode.starting_tokens == 4 and mode.max_tokens == 8, "four tokens to start, eight at most")
	check(mode.available_powers().size() == 10 and not mode.available_powers().has("pitch"), "the ten new powers, none of the Musicabanda ones")
	var state: MusicQuizMatch = MusicQuizMatch.new()
	state.setup(mode, [1, 2, 3])
	check(state.tokens == {1: 4, 2: 4, 3: 4}, "every player starts with four tokens")
	var cards: Array[Card] = _cards()
	cards.resize(5)
	state.start_turn(cards)
	check(not state.can_fire(2, "encore", state.turn, 30.0), "no power while the chooser picks")
	state.choose(1, 2, state.turn)
	var shot: Dictionary = state.fire_power(1, "time_steal", state.turn, 30.0)
	check(shot["targets"] == [2, 3] and state.tokens[1] == 1, "the chooser's disturbance hits every guesser")
	check(is_equal_approx(state.time_left(2, 30.0), 25.0) and is_equal_approx(state.time_left(3, 30.0), 25.0), "time theft moves each guesser's own clock")
	check(not state.can_fire(1, "encore", state.turn, 30.0), "the chooser cannot help themselves")
	var bis: Dictionary = state.fire_power(2, "encore", state.turn, 30.0)
	check(bis["targets"] == [2] and bis.get("restart", false) and is_equal_approx(state.time_left(2, 30.0), 30.0), "encore gives a guesser five seconds back")
	check(state.fire_power(3, "shuffle", state.turn, 30.0)["targets"] == [2], "a guesser's disturbance hits the other guessers only")
	check(state.time_left(3, 4.0) < 0.0 and not state.submit_guess(3, 2, state.turn, 4.0), "a guesser out of their own time cannot answer")
	check(state.submit_guess(2, 2, state.turn, 4.0) and state.all_answered(4.0), "and does not hold the turn")
	var result: Dictionary = state.resolve()
	check(result["tokens_earned"] == {1: 2, 2: 2} and state.tokens[2] == 3, "one of two right: the chooser and the right guesser earn two tokens each")
	state.start_turn(cards)
	state.choose(2, 0, state.turn)
	check(state.time_bonus.is_empty(), "a new turn resets the clocks")
	state.tokens[1] = 8
	state.tokens[3] = 8
	state.fire_power(1, "double_down", state.turn, 30.0)
	state.fire_power(3, "double_down", state.turn, 30.0)
	state.submit_guess(1, 0, state.turn, 30.0)
	state.submit_guess(3, 4, state.turn, 30.0)
	result = state.resolve()
	check(result["points_awarded"][1] == (3 + 1) * 2 and result["points_awarded"][3] == -3, "double down: a right (and fast) answer counts double, a wrong one costs a right one's points (got %s)" % result["points_awarded"])
	check(result["doubled"] == [1, 3], "the reveal says who doubled")
	check(state.tokens[2] == 5 and state.tokens[1] == mini(5 + 2, 8), "tokens are capped at the maximum")
	state.start_turn(cards)
	state.choose(3, 1, state.turn)
	state.tokens[1] = 8
	check(not state.fire_power(1, "fifty_fifty", state.turn, 30.0).is_empty(), "fifty-fifty once...")
	state.start_turn(cards)
	state.choose(1, 1, state.turn)
	state.tokens[2] = 8
	state.start_turn(cards)
	state.choose(2, 1, state.turn)
	check(not state.can_fire(1, "fifty_fifty", state.turn, 30.0), "...per match")
