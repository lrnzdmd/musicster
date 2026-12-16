class_name ProGameMode
extends ClassicGameMode

## *Musicster PRO* (Hitster PRO, docs/GAME_AUDIT.md §4.2): Classic, but a right placement is kept
## only if the active player also names title and artist before revealing (`ProVariant`). Bets
## work as in Classic. 5 starting tokens and no naming income: the tokens are what one starts with.

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_CLASSIC_PRO")
	starting_tokens = 5
	naming_reward_tokens = 0

func make_variant() -> ClassicVariant:
	return ProVariant.new()

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_PRO") % [int(rules.get("timeline_length", 0)), int(rules.get("starting_tokens", 0))]
