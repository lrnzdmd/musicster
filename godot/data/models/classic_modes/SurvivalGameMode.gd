class_name SurvivalGameMode
extends ClassicGameMode

## *Sopravvivenza* (docs/GAME_DESIGN_PROPOSALS.md §1.5): Classic with lives instead of a card
## target. A wrong placement (or no placement in time) costs the active player a life, even
## when an opponent steals the card; a player out of lives stops playing but can still bet.
## The last player standing wins; if the deck runs out, most lives then longest timeline.
## A stolen card gives the thief `steal_lives` back (never above `lives`), so a player out of
## lives still has a reason to bet: the right steal brings them back into the match.

@export var lives: int = 3
@export var steal_lives: int = 1

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_SOPRAVVIVENZA")
	lives = 3
	steal_lives = 1
	# No card target: the match ends on lives (or on the deck).
	timeline_length = 99

func make_variant() -> ClassicVariant:
	return SurvivalVariant.new()

func target_rule() -> Array:
	return []

func rule_fields() -> Array:
	return super.rule_fields() + [["victory", "lives", "RM_LIVES", 1, 9], ["victory", "steal_lives", "RM_STEAL_LIVES", 0, 3]]

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_SURVIVAL") % [int(rules.get("lives", 0)), int(rules.get("starting_tokens", 0))]

func podium_score_text(entry: Dictionary, _target: int) -> String:
	return tr("GOP_SURVIVAL") % [int(entry.get("lives", 0)), int(entry.get("cards", 0))]

func to_dict() -> Dictionary:
	var rules: Dictionary = super.to_dict()
	rules["lives"] = lives
	rules["steal_lives"] = steal_lives
	return rules

func from_dict(rules: Dictionary) -> void:
	super.from_dict(rules)
	lives = clampi(int(rules.get("lives", lives)), 1, 9)
	steal_lives = clampi(int(rules.get("steal_lives", steal_lives)), 0, 3)
	timeline_length = 99
