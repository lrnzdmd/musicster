extends Node

## Test suite for the rules engine: BaseGameMode / ClassicGameMode through
## the GameRules autoload. Covers placement validity (including the same-year
## adjacency rule), correct-index computation, theft priority (both call
## conventions), the Classic token economy / timer / win-condition constants,
## and rules serialization round-trips.
## Run with: godot --headless --path godot res://tests/test_game_rules.tscn

var failures: int = 0

func check(cond: bool, label: String) -> void:
	if cond:
		print("[ok]   ", label)
	else:
		failures += 1
		print("[FAIL] ", label)

func _ready() -> void:
	_run()

func _run() -> void:
	_test_classic_defaults()
	_test_serialization()
	_test_placement_validity()
	_test_correct_index()
	_test_theft()
	_test_autoload_plumbing()
	GameRules.reset_active_mode_defaults()
	print("\n--- GameRules verification summary ---")
	if failures == 0:
		print("All GameRules verification checks passed successfully!")
	else:
		print("FAILURES: %d" % failures)
	get_tree().quit(0 if failures == 0 else 1)


## Classic token economy, timers and win condition (AGENTS.md invariant 4).
func _test_classic_defaults() -> void:
	print("\n[GROUP] Classic defaults: token economy, timers, win condition")
	var mode: BaseGameMode = GameRules.active_mode
	check(mode is ClassicGameMode, "active mode is ClassicGameMode")
	check(mode.mode_name == "Musicster Classic", "mode name is Musicster Classic")
	# Token economy
	check(mode.starting_tokens == 2, "starting tokens = 2")
	check(mode.max_tokens == 5, "token cap = 5")
	check(mode.skip_cost == 1, "skip costs 1 token")
	check(mode.challenge_cost == 1, "challenge bet costs 1 token")
	check(mode.trade_cost == 3, "trade costs 3 tokens")
	check(mode.naming_reward_tokens == 1, "naming reward = 1 token")
	# Win condition and table
	check(mode.timeline_length == 10, "cards to win (timeline_length) = 10")
	check(mode.starting_anchor_cards == 1, "starting anchor cards = 1")
	# Timers and tolerance
	check(mode.listening_timeout_seconds == 60.0, "listening phase timer = 60s")
	check(mode.reveal_pause_seconds == 2.5, "reveal pause = 2.5s")
	check(mode.vote_window_seconds == 10.0, "betting window = 10s")
	check(is_equal_approx(mode.fuzzy_tolerance, 0.70), "fuzzy tolerance = 0.70")
	# The listening timer is a room rule (15-180 s), as USER_GUIDE promises.
	var rows: Array = mode.rule_fields().map(func(row: Array) -> String: return str(row[1]))
	check(rows.has("listening_timeout_seconds"), "the rules modal offers the listening timer")
	var clamped := ClassicGameMode.new()
	clamped.from_dict({"listening_timeout_seconds": 5.0})
	check(clamped.listening_timeout_seconds == ClassicGameMode.LISTENING_MIN_SECONDS, "a listening timer below 15 s is clamped")
	check(BaseGameMode.new().verdict_cooldown_seconds == 4.0, "the verdict cooldown field default matches its reset (4 s)")
	_test_classic_table_defaults()


## Every mode of the Classic table resets through Classic and the base (audit §2.6): the base
## rules a mode does not change come back too, and each keeps its own values.
func _test_classic_table_defaults() -> void:
	print("\n[GROUP] Classic-table modes reset through super")
	var own: Dictionary = {
		GameRules.GameModeType.SOPRAVVIVENZA: func(m: BaseGameMode) -> bool: return (m as SurvivalGameMode).lives == 3 and m.timeline_length == 99,
		GameRules.GameModeType.TIMELINE_CONDIVISA: func(m: BaseGameMode) -> bool: return m.timeline_length == 15 and m.min_players == 2,
		GameRules.GameModeType.CONTRO_IL_TEMPO: func(m: BaseGameMode) -> bool: return (m as TimeAttackGameMode).session_seconds == 180.0 and m.max_players == 1,
		GameRules.GameModeType.SCELTA_DEL_NEMICO: func(m: BaseGameMode) -> bool: return (m as EnemyChoiceGameMode).candidates == 3 and m.min_players == 2,
		GameRules.GameModeType.A_SQUADRE: func(m: BaseGameMode) -> bool: return m.min_players == 4 and m.timeline_length == 10,
	}
	for key: int in own:
		var mode: BaseGameMode = GameRules.modes[key]
		var name: String = GameRules.GameModeType.keys()[key]
		mode.verdict_cooldown_seconds = 9.0
		mode.rank_income_most = 7
		mode.power_costs["x"] = 3
		mode.listening_timeout_seconds = 170.0
		mode.reset_to_defaults()
		check(mode.verdict_cooldown_seconds == 4.0 and mode.rank_income_most == 0 and mode.power_costs.is_empty(), "%s: the base rules reset too" % name)
		check(mode.listening_timeout_seconds == 60.0 and mode.vote_window_seconds == 10.0 and mode.starting_tokens == 2, "%s: Classic's timers and tokens" % name)
		check((own[key] as Callable).call(mode), "%s: keeps its own defaults" % name)
		check((mode.rule_fields().map(func(row: Array) -> String: return str(row[1])) as Array).has("listening_timeout_seconds"), "%s: offers the listening timer" % name)


## Rules serialization: to_dict keys, from_dict application, reset.
func _test_serialization() -> void:
	print("\n[GROUP] Rules serialization: to_dict / from_dict / reset")
	var d: Dictionary = GameRules.get_active_mode_dict()
	var expected_keys: Array[String] = [
		"timeline_length", "starting_tokens", "max_tokens", "skip_cost",
		"challenge_cost", "trade_cost", "starting_anchor_cards",
		"naming_reward_tokens", "fuzzy_tolerance", "listening_timeout_seconds",
		"reveal_pause_seconds", "vote_window_seconds"
	]
	for key in expected_keys:
		check(d.has(key), "rules dict has key " + key)

	var custom: Dictionary = {
		"timeline_length": 12, "starting_tokens": 4, "max_tokens": 7,
		"skip_cost": 2, "challenge_cost": 2, "trade_cost": 4,
		"starting_anchor_cards": 2, "naming_reward_tokens": 2,
		"fuzzy_tolerance": 0.85, "listening_timeout_seconds": 45.0,
		"reveal_pause_seconds": 3.5, "vote_window_seconds": 20.0
	}
	GameRules.apply_custom_rules(custom)
	var mode: BaseGameMode = GameRules.active_mode
	check(mode.timeline_length == 12 and mode.starting_tokens == 4 and mode.max_tokens == 7, "custom economy applied")
	check(mode.skip_cost == 2 and mode.challenge_cost == 2 and mode.trade_cost == 4, "custom costs applied")
	check(is_equal_approx(mode.fuzzy_tolerance, 0.85) and mode.listening_timeout_seconds == 45.0, "custom floats applied")

	# Unknown keys are ignored, an empty dict is a no-op
	GameRules.apply_custom_rules({"bogus_key": 999})
	check(mode.timeline_length == 12, "unknown keys ignored by from_dict")
	GameRules.apply_custom_rules({})
	check(mode.timeline_length == 12, "empty dict is a no-op")

	GameRules.reset_active_mode_defaults()
	check(mode.timeline_length == 10 and mode.starting_tokens == 2 and mode.trade_cost == 3, "reset restores Classic defaults")


## Placement validity, bounds and the same-year adjacency rule.
func _test_placement_validity() -> void:
	print("\n[GROUP] Placement validity (same-year adjacency rule)")
	# Empty timeline: index 0 is valid, anything else is out of bounds
	check(GameRules.is_placement_valid([], 1951, 0), "empty timeline accepts index 0")
	check(not GameRules.is_placement_valid([], 1951, 1), "empty timeline rejects index 1 (out of bounds)")

	# timeline: 1950, 1960, 1970 as plain dictionaries
	var timeline: Array = [
		{"year": 1950, "artist": "A", "title": "a"},
		{"year": 1960, "artist": "B", "title": "b"},
		{"year": 1970, "artist": "C", "title": "c"},
	]
	check(GameRules.is_placement_valid(timeline, 1949, 0), "before all: 1949 at index 0")
	check(GameRules.is_placement_valid(timeline, 1955, 1), "middle: 1955 at index 1")
	check(GameRules.is_placement_valid(timeline, 1971, 3), "after all: 1971 at index 3")
	check(not GameRules.is_placement_valid(timeline, 1949, 1), "1949 rejected after 1950 (left > year)")
	check(not GameRules.is_placement_valid(timeline, 1971, 2), "1971 rejected before 1970 (right < year)")
	check(not GameRules.is_placement_valid(timeline, 1955, -1), "negative index rejected")
	check(not GameRules.is_placement_valid(timeline, 1955, 4), "index > size rejected")

	# Same-year rule: placing immediately before or after a same-year card is valid
	check(GameRules.is_placement_valid(timeline, 1960, 1), "same year 1960 valid right after 1950")
	check(GameRules.is_placement_valid(timeline, 1960, 2), "same year 1960 valid right before 1970")

	# Polymorphic timeline items: PlacedCard and Card objects, not only dictionaries
	var card_timeline: Array = [
		PlacedCard.create(Card.from_dict({"year": 1950, "artist": "A", "title": "a"}), 1),
		Card.from_dict({"year": 1960, "artist": "B", "title": "b"}),
	]
	check(GameRules.is_placement_valid(card_timeline, 1955, 1), "mixed PlacedCard/Card timeline accepts 1955 at 1")
	check(not GameRules.is_placement_valid(card_timeline, 1965, 1), "mixed timeline rejects 1965 at 1 (right 1960 < 1965)")


## First valid chronological insertion index.
func _test_correct_index() -> void:
	print("\n[GROUP] Correct index (find_correct_index)")
	check(GameRules.find_correct_index([], 1980) == 0, "empty timeline -> index 0")
	var timeline: Array = [
		{"year": 1950, "artist": "A", "title": "a"},
		{"year": 1960, "artist": "B", "title": "b"},
		{"year": 1970, "artist": "C", "title": "c"},
	]
	check(GameRules.find_correct_index(timeline, 1949) == 0, "year before all -> index 0")
	check(GameRules.find_correct_index(timeline, 1971) == 3, "year after all -> index size")
	check(GameRules.find_correct_index(timeline, 1955) == 1, "year in the middle -> first valid slot")
	check(GameRules.find_correct_index(timeline, 1960) == 1, "same year -> slot right after the older neighbour")
	check(GameRules.find_correct_index(timeline, 1965) == 2, "1965 -> slot 2")


## Theft priority: the first opponent who bet on the correct slot steals the card.
func _test_theft() -> void:
	print("\n[GROUP] Theft priority (resolve_theft)")
	var timeline: Array = [
		{"year": 1950, "artist": "A", "title": "a"},
		{"year": 1960, "artist": "B", "title": "b"},
		{"year": 1970, "artist": "C", "title": "c"},
	]
	# For 1955 only slot 1 is a valid placement
	var bets: Array = [
		{"bet_index": 1, "seq": 2, "player": 3},
		{"bet_index": 1, "seq": 1, "player": 2},
	]
	var winner: Dictionary = GameRules.resolve_theft(timeline, 1955, bets)
	check(winner.get("player", -1) == 2, "first bettor (lowest seq) on the correct slot steals the card")

	# A bet on an invalid slot never wins, even with a lower seq
	bets = [
		{"bet_index": 1, "seq": 5, "player": 2},
		{"bet_index": 2, "seq": 1, "player": 3},
	]
	winner = GameRules.resolve_theft(timeline, 1955, bets)
	check(winner.get("player", -1) == 2, "bet on invalid slot loses despite lower seq")

	# No bet on a valid slot -> no thief
	bets = [{"bet_index": 0, "seq": 1, "player": 2}]
	check(GameRules.resolve_theft(timeline, 1955, bets).is_empty(), "no bet on a valid slot -> no thief")
	check(GameRules.resolve_theft(timeline, 1955, []).is_empty(), "no bets at all -> no thief")

	# Legacy convention: (bets, correct_index)
	bets = [
		{"bet_index": 3, "seq": 5, "player": 3},
		{"bet_index": 3, "seq": 2, "player": 2},
	]
	winner = GameRules.resolve_theft(bets, 3)
	check(winner.get("player", -1) == 2, "legacy call: lowest seq on correct_index wins")
	check(GameRules.resolve_theft([], 3).is_empty(), "legacy call: empty bets -> no thief")


## Autoload plumbing: mode registry, unknown-mode fallback, proxies.
func _test_autoload_plumbing() -> void:
	print("\n[GROUP] GameRules autoload plumbing")
	check(GameRules.get_mode_name(GameRules.GameModeType.CLASSIC) == "Musicster Classic", "get_mode_name(CLASSIC)")
	check(GameRules.get_mode_name(999) == "Sconosciuto", "get_mode_name(unknown) -> Sconosciuto")
	check(GameRules.active_mode.is_placement_valid([], 1951, 0) == GameRules.is_placement_valid([], 1951, 0), "proxy matches active_mode for is_placement_valid")
	check(GameRules.find_correct_index([{"year": 1960}], 1960) == 0, "proxy find_correct_index: same year valid at 0")
