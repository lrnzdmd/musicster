class_name ExpertGameMode
extends ProGameMode

## *Musicster EXPERT* (Hitster EXPERT, docs/GAME_AUDIT.md §4.2): PRO plus the exact year in the
## claim (`ExpertVariant`). 3 starting tokens, no naming income.

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_CLASSIC_EXPERT")
	starting_tokens = 3

func make_variant() -> ClassicVariant:
	return ExpertVariant.new()

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_EXPERT") % [int(rules.get("timeline_length", 0)), int(rules.get("starting_tokens", 0))]
