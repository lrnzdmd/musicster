extends Node

## The catch-up income of a round (playtest 2026-10-19, `RankIncome`): the last player gets the
## most, the leader the least, ties share a place; Musicabanda refills its round budget by place,
## MusicQuiz adds the income when every player has chosen once, Classic gives none.
##
## Run: godot --headless --path godot res://tests/test_rank_income.tscn

var failures: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)


func _ready() -> void:
	_test_amounts()
	_test_modes()
	_test_musicabanda()
	_test_musicquiz()
	print("RANK INCOME RESULT: ", "OK" if failures == 0 else "FAILURES=%d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


func _test_amounts() -> void:
	print("\n[GROUP] RankIncome")
	var four: Dictionary = RankIncome.amounts({1: 9, 2: 6, 3: 3, 4: 0}, [1, 2, 3, 4], 10, 2)
	check(four == {1: 2, 2: 5, 3: 7, 4: 10}, "four players: the leader 2, then 5, 7, the last 10 (got %s)" % four)
	var tie: Dictionary = RankIncome.amounts({1: 5, 2: 5, 3: 0}, [1, 2, 3], 10, 2)
	check(tie[1] == tie[2] and tie[1] == 4 and tie[3] == 10, "tied leaders share the middle of their places (got %s)" % tie)
	check(RankIncome.amounts({}, [1, 2], 10, 2) == {1: 6, 2: 6}, "everybody level: everybody gets the middle")
	check(RankIncome.amounts({7: 3}, [7], 10, 2) == {7: 6}, "a lone player gets the middle")
	check(RankIncome.amounts({}, [], 10, 2).is_empty(), "nobody, nothing")


func _test_modes() -> void:
	print("\n[GROUP] which modes pay it")
	check(ClassicGameMode.new().round_income({1: 0, 2: 5}, [1, 2]).is_empty(), "Classic gives no round income (tokens come from naming the song)")
	var banda := MusicabandaGameMode.new()
	check(banda.rank_income_most == 10 and banda.rank_income_least == 2, "Musicabanda: 10 to the last, 2 to the leader")
	var rows: Array = banda.rule_fields().map(func(row: Array) -> String: return str(row[1]))
	check(rows.has("rank_income_most") and rows.has("rank_income_least"), "the two amounts are rules of the rules modal")
	var quiz := MusicQuizGameMode.new()
	quiz.from_dict({"rank_income_most": 3, "rank_income_least": 9})
	check(quiz.rank_income_most == 3 and quiz.rank_income_least == 3, "the leader never gets more than the last")
	var round_trip := MusicQuizGameMode.new()
	round_trip.from_dict(quiz.to_dict())
	check(round_trip.rank_income_most == 3, "the amounts travel with the room's rules")


func _cards(count: int) -> Array[Card]:
	var cards: Array[Card] = []
	for i in count:
		cards.append(Card.from_dict({"title": "T%d" % i, "artist": "A", "year": 1970 + i, "url": "u%d" % i}))
	return cards


func _test_musicabanda() -> void:
	print("\n[GROUP] Musicabanda: the round budget by place")
	var mode := MusicabandaGameMode.new()
	var state := MusicabandaMatch.new()
	state.setup(mode, [1, 2, 3, 4])
	state.next_turn()
	check(state.round_number == 1 and state.tokens.values().all(func(t: int) -> bool: return t == mode.starting_tokens), "round one: everybody starts with the same budget")
	state.scores = {1: 9, 2: 6, 3: 3, 4: 0}
	for seat in 4:
		state.next_turn()
	check(state.round_number == 2 and state.tokens == {1: 2, 2: 5, 3: 7, 4: 10}, "round two refills each by place (got %s)" % state.tokens)


func _test_musicquiz() -> void:
	print("\n[GROUP] MusicQuiz: the income when everybody has chosen once")
	var mode := MusicQuizGameMode.new()
	var state := MusicQuizMatch.new()
	state.setup(mode, [1, 2])
	state.start_turn(_cards(mode.cards_per_turn))
	state.choose(1, 0, state.turn)
	state.phase = MusicQuizMatch.GUESSING
	var first: Dictionary = state.resolve()
	check((first["round_income"] as Dictionary).is_empty(), "no income while the round is not over")
	state.start_turn(_cards(mode.cards_per_turn))
	state.choose(2, 0, state.turn)
	state.phase = MusicQuizMatch.GUESSING
	var before: Dictionary = state.tokens.duplicate()
	var second: Dictionary = state.resolve()
	var income: Dictionary = second["round_income"]
	check(income.size() == 2, "after both have chosen, the round income is paid (got %s)" % income)
	var leader: int = 1 if int(state.scores[1]) > int(state.scores[2]) else 2
	var trailer: int = 3 - leader
	check(int(income[trailer]) >= int(income[leader]), "the player behind gets at least as much as the leader")
	var earned: Dictionary = second["tokens_earned"]
	check(int(state.tokens[trailer]) == mini(int(before[trailer]) + int(earned.get(trailer, 0)) + int(income[trailer]), mode.max_tokens), "the income adds to the tokens, under the cap")
