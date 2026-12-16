class_name BaseGameMode
extends Resource

## Base Resource defining game rules and logic per game mode.

@export var mode_name: String = "Base Mode"
@export var timeline_length: int = 10
@export var starting_tokens: int = 2
@export var max_tokens: int = 5
@export var skip_cost: int = 1
@export var challenge_cost: int = 1
@export var trade_cost: int = 3
## Number of starting anchor cards dealt to each player.
@export var starting_anchor_cards: int = 1
## Tokens rewarded to a player who correctly guesses the title or artist.
@export var naming_reward_tokens: int = 1
## The catch-up income at the end of every round (`RankIncome`): the last player gets
## `rank_income_most`, the leader `rank_income_least`. Both 0 turn it off (Classic: there tokens
## come only from naming the song). A mode that uses it lists `rank_income_rule_fields()`.
@export var rank_income_most: int = 0
@export var rank_income_least: int = 0
## Minimum fuzzy match ratio (0.0 to 1.0) required for a correct title or artist guess.
@export var fuzzy_tolerance: float = 0.70
@export var listening_timeout_seconds: float = 30.0
@export var reveal_pause_seconds: float = 2.5
@export var vote_window_seconds: float = 30.0
## Cooldown after each answer/verdict before next turn starts (seconds). The same value as
## `reset_to_defaults()`: a mode that never resets must not start from another default.
@export var verdict_cooldown_seconds: float = 4.0
## Fewest players the mode can be played with. Not a rule: it is never saved or synced,
## it only lets the setup screens say "this mode needs opponents" before the match starts.
var min_players: int = 1
## Most players the mode can seat. Not a rule either (see `min_players`).
var max_players: int = 8
## Token price of each power this mode offers, by power id. A rule: it travels as `<id>_cost`
## in `to_dict()`. A power missing here costs its catalogue default (`PowerCatalog`).
var power_costs: Dictionary = {}

# --- Powers ------------------------------------------------------------------------------------

## The powers this mode offers, disturbances first, in the order of the power bar.
func available_powers() -> Array[String]:
	return []

## The spec of a power this mode offers, or null. A mode overrides it to change a power
## (MusicQuiz makes `fifty_fifty` once per match).
func power_spec(id: String) -> PowerSpec:
	return PowerCatalog.get_spec(id) if available_powers().has(id) else null

## What a power costs in this mode, or -1 when the mode does not offer it.
func power_cost(id: String) -> int:
	var spec: PowerSpec = power_spec(id)
	if spec == null:
		return -1
	return int(power_costs.get(id, spec.cost))

## The offered powers of one kind, in bar order.
func powers_of_kind(kind: PowerSpec.Kind) -> Array[String]:
	var ids: Array[String] = []
	for id: String in available_powers():
		if power_spec(id).kind == kind:
			ids.append(id)
	return ids

## One rules-modal row per offered power, priced 1 to 10 tokens.
func power_rule_fields() -> Array:
	var fields: Array = []
	for id: String in available_powers():
		fields.append(["powers", "%s_cost" % id, tr("RM_POWER_COST") % PowerCatalog.title(id), 1, 10])
	return fields

## Drops the powers that work on option cards (for modes that hide them).
func _without_option_powers(ids: Array[String]) -> Array[String]:
	var kept: Array[String] = []
	for id: String in ids:
		if not PowerCatalog.get_spec(id).needs_options:
			kept.append(id)
	return kept

func _powers_to_dict(rules: Dictionary) -> void:
	for id: String in available_powers():
		rules["%s_cost" % id] = power_cost(id)

func _powers_from_dict(rules: Dictionary) -> void:
	for id: String in available_powers():
		var key: String = "%s_cost" % id
		if rules.has(key):
			power_costs[id] = clampi(int(rules[key]), 1, 10)

# --- What the screens ask the mode -------------------------------------------------------------
# A mode describes itself here, so the router, the setup screens, the rules modal and the podium
# never have to ask "is this mode X?". A new mode overrides what differs from Classic.

## The match scene this mode plays in.
## Stable id of the mode for the progression (`matches_won@survival`): its class name without
## "GameMode", lower case. Saved on disk, so renaming a mode class renames its stats.
func mode_id() -> StringName:
	var script_name: String = str((get_script() as Script).get_global_name())
	return StringName(script_name.trim_suffix("GameMode").to_lower())


## Id of the tutorial that introduces this mode (`Tutorials`, `data/tutorials/catalog.tres`).
## Saved on disk once dismissed, like `mode_id()`.
func tutorial_id() -> StringName:
	return StringName("mode_" + String(mode_id()))


func scene_path() -> String:
	return "res://scenes/app/GameScene.tscn"

## Why a match of this mode cannot start with `players` seats, or "" when it can.
func roster_error(players: int) -> String:
	if players < min_players:
		return tr("SP_SOLO_NEEDS_OPPONENTS") % min_players
	if players > max_players:
		return tr("MODE_TOO_MANY_PLAYERS") % max_players
	return ""

## True when the rules modal shows the Classic rows (cards to win, anchors, tokens and costs).
## Points modes return false and list their own rows in `rule_fields()`.
func uses_classic_rules() -> bool:
	return true

## The "target" row of the rules modal as [label key, hint key, min, max], or [] to hide it.
func target_rule() -> Array:
	return ["RULES_WIN_CARDS", "RULES_HINT_WIN_CARDS", 5, 20]

## True when the rules modal shows the fuzzy-tolerance row (modes that check typed answers).
func shows_fuzzy_rule() -> bool:
	return true

## Extra rows of the rules modal: [section, rule key, label key, min, max] each. Sections are
## "victory", "turn", "points", "tokens", "powers", "guess".
func rule_fields() -> Array:
	return []

## The two rows of the round income, for a mode that gives one (its `rule_fields()` adds them).
func rank_income_rule_fields() -> Array:
	return [
		["tokens", "rank_income_most", "RM_RANK_INCOME_MOST", 0, 30],
		["tokens", "rank_income_least", "RM_RANK_INCOME_LEAST", 0, 30],
	]

## The tokens each of `peers` gets at the end of a round, by their place in `scores`; {} when the
## mode gives no round income.
func round_income(scores: Dictionary, peers: Array) -> Dictionary:
	if rank_income_most <= 0 and rank_income_least <= 0:
		return {}
	return RankIncome.amounts(scores, peers, rank_income_most, rank_income_least)

## One line under the rules button of the setup modal, from a rules dictionary.
func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_CLASSIC") % [int(rules.get("timeline_length", 0)), int(rules.get("starting_tokens", 0)), int(rules.get("trade_cost", 0))]

## The score under a name on the podium. `entry` is one row of the match summary.
func podium_score_text(entry: Dictionary, target: int) -> String:
	return tr("GOP_SCORE_TOKENS") % [str(entry.get("score", 0)), target, str(entry.get("tokens", 0))]

## Exports all rule properties to a dictionary.
func to_dict() -> Dictionary:
	var rules: Dictionary = {
		"timeline_length": timeline_length,
		"starting_tokens": starting_tokens,
		"max_tokens": max_tokens,
		"skip_cost": skip_cost,
		"challenge_cost": challenge_cost,
		"trade_cost": trade_cost,
		"starting_anchor_cards": starting_anchor_cards,
		"naming_reward_tokens": naming_reward_tokens,
		"rank_income_most": rank_income_most,
		"rank_income_least": rank_income_least,
		"fuzzy_tolerance": fuzzy_tolerance,
		"listening_timeout_seconds": listening_timeout_seconds,
		"reveal_pause_seconds": reveal_pause_seconds,
		"vote_window_seconds": vote_window_seconds,
		"verdict_cooldown_seconds": verdict_cooldown_seconds,
	}
	_powers_to_dict(rules)
	return rules

## Loads rule properties from a dictionary with safe typing and fallbacks to current values.
func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	timeline_length = int(d.get("timeline_length", timeline_length))
	starting_tokens = int(d.get("starting_tokens", starting_tokens))
	max_tokens = int(d.get("max_tokens", max_tokens))
	skip_cost = int(d.get("skip_cost", skip_cost))
	challenge_cost = int(d.get("challenge_cost", challenge_cost))
	trade_cost = int(d.get("trade_cost", trade_cost))
	starting_anchor_cards = int(d.get("starting_anchor_cards", starting_anchor_cards))
	naming_reward_tokens = int(d.get("naming_reward_tokens", naming_reward_tokens))
	rank_income_most = clampi(int(d.get("rank_income_most", rank_income_most)), 0, 30)
	rank_income_least = clampi(int(d.get("rank_income_least", rank_income_least)), 0, rank_income_most)
	fuzzy_tolerance = float(d.get("fuzzy_tolerance", fuzzy_tolerance))
	listening_timeout_seconds = float(d.get("listening_timeout_seconds", listening_timeout_seconds))
	reveal_pause_seconds = float(d.get("reveal_pause_seconds", reveal_pause_seconds))
	vote_window_seconds = float(d.get("vote_window_seconds", vote_window_seconds))
	verdict_cooldown_seconds = float(d.get("verdict_cooldown_seconds", verdict_cooldown_seconds))
	_powers_from_dict(d)

## Resets rule properties to their default values.
func reset_to_defaults() -> void:
	mode_name = "Base Mode"
	power_costs.clear()
	timeline_length = 10
	starting_tokens = 2
	max_tokens = 5
	skip_cost = 1
	challenge_cost = 1
	trade_cost = 3
	starting_anchor_cards = 1
	naming_reward_tokens = 1
	rank_income_most = 0
	rank_income_least = 0
	fuzzy_tolerance = 0.70
	listening_timeout_seconds = 30.0
	reveal_pause_seconds = 2.5
	vote_window_seconds = 30.0
	verdict_cooldown_seconds = 4.0


func _extract_year(item: Variant) -> int:
	if item is PlacedCard:
		return item.year
	if item is Card:
		return item.year
	if item is Dictionary:
		return int(item.get("year", 0))
	if item != null and "year" in item:
		return int(item.year)
	return 0

func is_placement_valid(timeline: Array, new_card_year: int, insert_index: int) -> bool:
	if insert_index < 0 or insert_index > timeline.size():
		return false

	# Same-year adjacency rule: left <= year && right >= year
	if insert_index > 0:
		var left_year: int = _extract_year(timeline[insert_index - 1])
		if left_year > new_card_year:
			return false

	if insert_index < timeline.size():
		var right_year: int = _extract_year(timeline[insert_index])
		if right_year < new_card_year:
			return false

	return true

## Finds the first valid chronological insertion index for a card in an existing timeline.
## Used when a card is stolen or traded to ensure chronological placement.
func find_correct_index(timeline: Array, new_card_year: int) -> int:
	for i in range(timeline.size() + 1):
		if is_placement_valid(timeline, new_card_year, i):
			return i
	return timeline.size()

func resolve_theft(arg1: Array, arg2: int, arg3: Array = []) -> Dictionary:
	var winning_bet: Dictionary = {}
	var min_seq: int = 9999999

	if not arg3.is_empty():
		# Called with (target_timeline, card_year, bets)
		var timeline: Array = arg1
		var card_year: int = arg2
		var bets: Array = arg3
		for bet in bets:
			var slot: int = bet.get("bet_index", -1)
			if is_placement_valid(timeline, card_year, slot):
				var seq: int = bet.get("seq", 0)
				if seq < min_seq:
					min_seq = seq
					winning_bet = bet
	else:
		# Legacy call with (bets, correct_index)
		var bets: Array = arg1
		var correct_index: int = arg2
		for bet in bets:
			if bet.get("bet_index", -1) == correct_index:
				var seq: int = bet.get("seq", 0)
				if seq < min_seq:
					min_seq = seq
					winning_bet = bet

	return winning_bet
