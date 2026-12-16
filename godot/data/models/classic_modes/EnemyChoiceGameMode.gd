class_name EnemyChoiceGameMode
extends ClassicGameMode

## *Scelta del Nemico* (docs/GAME_DESIGN_PROPOSALS.md §1.7): before each turn the host deals
## `candidates` cards to the player after the active one, who sees them face up (and the active
## player's timeline, on the board) and picks the one to play. The turn then goes as in Classic;
## the chooser cannot bet on it, and earns `chooser_reward_tokens` when the placement is wrong.
## A deliberate, documented anti-spoiler exception: the chooser knows the answer.

@export var candidates: int = 3
@export var choose_seconds: float = 45.0
@export var chooser_reward_tokens: int = 1

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_SCELTA_DEL_NEMICO")
	min_players = 2
	candidates = 3
	choose_seconds = 45.0
	chooser_reward_tokens = 1

func make_variant() -> ClassicVariant:
	return EnemyChoiceVariant.new()

func rule_fields() -> Array:
	return super.rule_fields() + [
		["turn", "choose_seconds", "RM_CHOOSE_SECONDS", 10, 120],
		["tokens", "chooser_reward_tokens", "RM_CHOOSER_REWARD", 0, 3],
	]

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules.merge({"choose_seconds": choose_seconds, "chooser_reward_tokens": chooser_reward_tokens})
	return rules

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	choose_seconds = clampf(float(rules.get("choose_seconds", choose_seconds)), 3.0, 120.0)
	chooser_reward_tokens = clampi(int(rules.get("chooser_reward_tokens", chooser_reward_tokens)), 0, 5)
