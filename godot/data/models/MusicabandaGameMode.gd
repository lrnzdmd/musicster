class_name MusicabandaGameMode
extends BaseGameMode

## Timed recognition: each seat plays once per round, highest score wins.
## Opponents fire disturbances at the player whose turn it is; that player can fire helps on
## themselves. Every power and its default price is in `PowerCatalog`; prices are rules here
## (`<id>_cost`). Tokens are a budget per round: the first round everyone has `starting_tokens`,
## every later one refills each player by their place (`round_income`: the last one most).
@export var rounds_per_match: int = 3
@export var cards_per_question: int = 6
## Smallest factor the crazy pulse shrinks to (0.1 to 1.0, where 1.0 = no change).
@export var crazy_scale_factor: float = 0.65
## Seconds of the turn clock a skip costs on top of its tokens. The verdict that follows a skip
## does not run the clock, so without it skipping every unknown song was nearly free.
@export var skip_seconds: int = 3

var is_hardcore: bool = false

func _init() -> void:
	reset_to_defaults()

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_MUSICABANDA")
	is_hardcore = false
	starting_tokens = 10
	max_tokens = 10
	rank_income_most = 10
	rank_income_least = 2
	starting_anchor_cards = 0
	listening_timeout_seconds = 30.0
	rounds_per_match = 3
	cards_per_question = 6
	crazy_scale_factor = 0.65
	skip_seconds = 3

func scene_path() -> String:
	return "res://scenes/app/MusicabandaScene.tscn"

## Every disturbance and help; Hardcore hides the option cards, so it drops the powers that
## work on them.
func available_powers() -> Array[String]:
	var ids: Array[String] = PowerCatalog.all_ids()
	return _without_option_powers(ids) if is_hardcore else ids

func uses_classic_rules() -> bool:
	return false

func target_rule() -> Array:
	return []

func shows_fuzzy_rule() -> bool:
	return is_hardcore

func rule_fields() -> Array:
	var fields: Array = [
		["turn", "rounds_per_match", "RM_ROUNDS", 1, 10],
		["turn", "cards_per_question", "RM_CARDS_PER_QUESTION", 2, 10],
		["turn", "listening_timeout_seconds", "RM_LISTENING_SECONDS", 5, 120],
		["turn", "verdict_cooldown_seconds", "RM_VERDICT_COOLDOWN", 0, 10],
		["tokens", "starting_tokens", "RM_STARTING_TOKENS", 0, 30],
		["tokens", "max_tokens", "RM_MAX_TOKENS", 1, 30],
		["tokens", "skip_cost", "RM_SKIP_COST", 1, 10],
		["turn", "skip_seconds", "RM_SKIP_SECONDS", 0, 10],
	]
	fields.append_array(rank_income_rule_fields())
	fields.append_array(power_rule_fields())
	if not is_hardcore:
		fields.append(["powers", "crazy_scale_factor", "RM_CRAZY_FACTOR", 10, 100])
	return fields

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_BANDA") % [int(rules.get("rounds_per_match", 0)), int(rules.get("cards_per_question", 0))]

func podium_score_text(entry: Dictionary, _target: int) -> String:
	return tr("GOP_POINTS") % str(entry.get("score", 0))

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules.merge({"rounds_per_match": rounds_per_match, "cards_per_question": cards_per_question,
		"crazy_scale_factor": crazy_scale_factor, "skip_seconds": skip_seconds})
	return rules

func from_dict(rules: Dictionary) -> void:
	# Accept the old "mini" key so rooms saved before the rename still load.
	if rules.has("mini_cost") and not rules.has("crazy_cost"):
		rules = rules.duplicate()
		rules["crazy_cost"] = rules["mini_cost"]
	super.from_dict(rules)
	rounds_per_match = clampi(int(rules.get("rounds_per_match", rounds_per_match)), 1, 10)
	cards_per_question = clampi(int(rules.get("cards_per_question", cards_per_question)), 2, 10)
	skip_seconds = clampi(int(rules.get("skip_seconds", skip_seconds)), 0, 10)
	starting_anchor_cards = 0
	max_tokens = clampi(max_tokens, 1, 30)
	starting_tokens = clampi(starting_tokens, 0, max_tokens)
	listening_timeout_seconds = clampf(listening_timeout_seconds, 5.0, 120.0)
	skip_cost = clampi(skip_cost, 1, 10)
	crazy_scale_factor = clampf(float(rules.get("crazy_scale_factor", rules.get("mini_scale_factor", crazy_scale_factor))), 0.1, 1.0)
	fuzzy_tolerance = clampf(fuzzy_tolerance, 0.5, 1.0)
