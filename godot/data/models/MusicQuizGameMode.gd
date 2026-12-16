class_name MusicQuizGameMode
extends BaseGameMode

## MusicQuiz scoring is stateless: the authority passes the chosen index explicitly.
## timeline_length remains the shared configuration key for the victory target.
##
## Scoring is Dixit's storyteller rule (docs/GAME_AUDIT.md §3.2), so the chooser wants a song
## that *some* will know rather than the most obscure one:
## - with two or more guessers, if everybody or nobody guesses right the chooser gets nothing
##   and every guesser who answered gets `points_all_or_none`; otherwise the chooser and every
##   right guesser get `points_storyteller_hit`, the wrong ones nothing;
## - with a single guesser (a table of two) the rule has no middle ground, so it turns
##   symmetric: a right guess pays the guesser `points_all_or_none`, a wrong one (or none) pays
##   the chooser the same;
## - a right answer handed in during the first half of the guessing time (measured by the
##   host) earns `speed_bonus_points` more (0 = off).
##
## Tokens (docs/GAME_DESIGN_PROPOSALS.md §2.1) follow the same split: `tokens_storyteller_hit`
## where the points are `points_storyteller_hit`, `tokens_all_or_none` where they are
## `points_all_or_none`. Every player starts with `starting_tokens` (cap `max_tokens`); when
## every player has chosen once (a round), each also gets the round income by their place
## (`round_income`: the last one most). They buy the powers, fired during the guessing phase.
## A disturbance costs one token more for every `disturbance_targets_per_token` guessers it
## hits beyond the first (`power_price`), so it does not grow stronger for free at a big table.

## The share of the guessing time a right answer must beat for the speed bonus.
const SPEED_BONUS_SHARE: float = 0.5

## How a turn ended, as `resolve_musicquiz_guesses` reports it in "outcome".
const OUTCOME_SOME: String = "some"
const OUTCOME_ALL: String = "all"
const OUTCOME_NONE: String = "none"
const OUTCOME_DUEL_RIGHT: String = "duel_right"
const OUTCOME_DUEL_WRONG: String = "duel_wrong"

@export var cards_per_turn: int = 5
@export var guess_timeout_seconds: float = 30.0
@export var points_storyteller_hit: int = 3
@export var points_all_or_none: int = 2
@export var speed_bonus_points: int = 1
@export var tokens_storyteller_hit: int = 2
@export var tokens_all_or_none: int = 1
## Extra guessers hit per extra token of a disturbance (2: 1-2 targets base price, 3-4 +1, ...);
## 0 keeps the price fixed.
@export var disturbance_targets_per_token: int = 2

func _init() -> void:
	reset_to_defaults()

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_MUSICQUIZ")
	min_players = 2
	starting_anchor_cards = 0
	starting_tokens = 4
	max_tokens = 8
	rank_income_most = 6
	rank_income_least = 2
	cards_per_turn = 5
	guess_timeout_seconds = 30.0
	points_storyteller_hit = 3
	points_all_or_none = 2
	speed_bonus_points = 1
	tokens_storyteller_hit = 2
	tokens_all_or_none = 1
	disturbance_targets_per_token = 2

func scene_path() -> String:
	return "res://scenes/app/MusicQuizScene.tscn"

## The five new disturbances and the five helps; the Musicabanda ones stay in Musicabanda.
func available_powers() -> Array[String]:
	var ids: Array[String] = []
	ids.append_array(PowerCatalog.NEW_DISTURBANCES)
	ids.append_array(PowerCatalog.HELPS)
	return ids

## *Cinquanta e Cinquanta* is once per match here: every guesser could use it every turn.
func power_spec(id: String) -> PowerSpec:
	var spec: PowerSpec = super.power_spec(id)
	if spec != null and id == PowerCatalog.FIFTY_FIFTY:
		spec = spec.copy()
		spec.limit = PowerSpec.Limit.ONCE_PER_MATCH
		spec.cooldown = 0.0
	return spec

## What firing `id` at `targets` guessers costs right now: a disturbance costs
## `power_cost + floor((targets - 1) / disturbance_targets_per_token)`, a help its plain cost.
func power_price(id: String, targets: int) -> int:
	var spec: PowerSpec = power_spec(id)
	if spec == null:
		return -1
	var price: int = power_cost(id)
	if spec.is_help() or disturbance_targets_per_token <= 0:
		return price
	return price + maxi(targets - 1, 0) / disturbance_targets_per_token

## What a right answer is worth this turn, before the speed bonus: what *Raddoppio* takes from
## a wrong one.
func right_answer_points(guesser_count: int) -> int:
	return points_all_or_none if guesser_count == 1 else points_storyteller_hit

## True when an answer handed in with `shared_left` seconds of the guessing clock still to run
## earns the speed bonus. An unmeasured answer (no clock) never does.
func is_fast_answer(shared_left: float) -> bool:
	return is_finite(shared_left) and guess_timeout_seconds - shared_left <= guess_timeout_seconds * SPEED_BONUS_SHARE

func uses_classic_rules() -> bool:
	return false

func target_rule() -> Array:
	return ["RM_POINTS_TO_WIN", "", 1, 100]

func shows_fuzzy_rule() -> bool:
	return false

func rule_fields() -> Array:
	var fields: Array = [
		["turn", "cards_per_turn", "RM_CARDS_PER_TURN", 2, 5],
		["turn", "guess_timeout_seconds", "RM_GUESS_TIMEOUT", 5, 120],
		["turn", "verdict_cooldown_seconds", "RM_VERDICT_COOLDOWN", 0, 10],
		["points", "points_storyteller_hit", "RM_POINTS_STORYTELLER_HIT", 1, 10],
		["points", "points_all_or_none", "RM_POINTS_ALL_OR_NONE", 1, 10],
		["points", "speed_bonus_points", "RM_SPEED_BONUS", 0, 5],
		["tokens", "starting_tokens", "RM_STARTING_TOKENS", 0, 30],
		["tokens", "max_tokens", "RM_MAX_TOKENS", 1, 30],
		["tokens", "tokens_storyteller_hit", "RM_TOKENS_STORYTELLER_HIT", 0, 5],
		["tokens", "tokens_all_or_none", "RM_TOKENS_ALL_OR_NONE", 0, 5],
	]
	fields.append_array(rank_income_rule_fields())
	fields.append(["powers", "disturbance_targets_per_token", "RM_DISTURBANCE_TARGETS_PER_TOKEN", 0, 7])
	fields.append_array(power_rule_fields())
	return fields

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_QUIZ") % [int(rules.get("timeline_length", 0)), int(rules.get("cards_per_turn", 0))]

func podium_score_text(entry: Dictionary, target: int) -> String:
	return tr("GOP_SCORE_POINTS") % [str(entry.get("score", 0)), target]

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules.merge({
		"cards_per_turn": cards_per_turn,
		"guess_timeout_seconds": guess_timeout_seconds,
		"points_storyteller_hit": points_storyteller_hit,
		"points_all_or_none": points_all_or_none,
		"speed_bonus_points": speed_bonus_points,
		"tokens_storyteller_hit": tokens_storyteller_hit,
		"tokens_all_or_none": tokens_all_or_none,
		"disturbance_targets_per_token": disturbance_targets_per_token,
	})
	return rules

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	timeline_length = clampi(timeline_length, 1, 100)
	starting_anchor_cards = 0
	max_tokens = clampi(max_tokens, 1, 30)
	starting_tokens = clampi(starting_tokens, 0, max_tokens)
	cards_per_turn = clampi(int(rules.get("cards_per_turn", cards_per_turn)), 2, 5)
	guess_timeout_seconds = clampf(float(rules.get("guess_timeout_seconds", guess_timeout_seconds)), 5.0, 120.0)
	points_storyteller_hit = clampi(int(rules.get("points_storyteller_hit", points_storyteller_hit)), 1, 10)
	points_all_or_none = clampi(int(rules.get("points_all_or_none", points_all_or_none)), 1, 10)
	speed_bonus_points = clampi(int(rules.get("speed_bonus_points", speed_bonus_points)), 0, 5)
	tokens_storyteller_hit = clampi(int(rules.get("tokens_storyteller_hit", tokens_storyteller_hit)), 0, 5)
	tokens_all_or_none = clampi(int(rules.get("tokens_all_or_none", tokens_all_or_none)), 0, 5)
	disturbance_targets_per_token = clampi(int(rules.get("disturbance_targets_per_token", disturbance_targets_per_token)), 0, 7)

## eligible_peers is the authority's current roster, including the active player.
## Invalid choices produce no awards; missing answers count as wrong guesses and earn nothing.
## `fast_peers` are the guessers who answered inside the first half of the time (the host's
## measure, `is_fast_answer`); only the right ones among them get the speed bonus.
## Returns "correct_guessers", "points_awarded" (peer -> points, zeros left out),
## "tokens_awarded" (same), "active_peer_points", "fast" (the right guessers paid the bonus),
## "outcome" (OUTCOME_*) and "chosen_card_index".
func resolve_musicquiz_guesses(active_peer: int, chosen_index: int, proposed_count: int, guesses: Dictionary, eligible_peers: Array, fast_peers: Array = []) -> Dictionary:
	var correct_guessers: Array[int] = []
	var fast: Array[int] = []
	var points_awarded: Dictionary = {}
	var tokens_awarded: Dictionary = {}
	var result: Dictionary = {
		"correct_guessers": correct_guessers,
		"points_awarded": points_awarded,
		"tokens_awarded": tokens_awarded,
		"active_peer_points": 0,
		"fast": fast,
		"outcome": "",
		"chosen_card_index": chosen_index,
	}
	if chosen_index < 0 or chosen_index >= proposed_count or not eligible_peers.has(active_peer):
		return result
	var guessers: Array[int] = []
	var answered: Array[int] = []
	for peer: Variant in eligible_peers:
		if peer is int and peer != active_peer:
			guessers.append(peer)
	for peer: int in guessers:
		var guess: Variant = guesses.get(peer)
		if guess is int:
			answered.append(peer)
			if guess == chosen_index:
				correct_guessers.append(peer)
	if guessers.is_empty():
		return result
	correct_guessers.sort()
	var paid: Dictionary = {}
	if guessers.size() == 1:
		result["outcome"] = OUTCOME_DUEL_WRONG if correct_guessers.is_empty() else OUTCOME_DUEL_RIGHT
		paid[active_peer if correct_guessers.is_empty() else guessers[0]] = [points_all_or_none, tokens_all_or_none]
	elif correct_guessers.is_empty() or correct_guessers.size() == guessers.size():
		result["outcome"] = OUTCOME_NONE if correct_guessers.is_empty() else OUTCOME_ALL
		for peer: int in answered:
			paid[peer] = [points_all_or_none, tokens_all_or_none]
	else:
		result["outcome"] = OUTCOME_SOME
		paid[active_peer] = [points_storyteller_hit, tokens_storyteller_hit]
		for peer: int in correct_guessers:
			paid[peer] = [points_storyteller_hit, tokens_storyteller_hit]
	if speed_bonus_points > 0:
		for peer: int in correct_guessers:
			if fast_peers.has(peer):
				fast.append(peer)
				var award: Array = paid.get(peer, [0, 0])
				paid[peer] = [int(award[0]) + speed_bonus_points, award[1]]
	for peer: int in paid:
		var award: Array = paid[peer]
		if int(award[0]) > 0:
			points_awarded[peer] = int(award[0])
		if int(award[1]) > 0:
			tokens_awarded[peer] = int(award[1])
	result["active_peer_points"] = int(points_awarded.get(active_peer, 0))
	return result

## Tokens earned on a resolved turn, from the result of `resolve_musicquiz_guesses`.
func tokens_earned(_active_peer: int, result: Dictionary) -> Dictionary:
	return (result.get("tokens_awarded", {}) as Dictionary).duplicate()
