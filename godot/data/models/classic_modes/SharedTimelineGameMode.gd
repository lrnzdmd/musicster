class_name SharedTimelineGameMode
extends ClassicGameMode

## *Timeline Condivisa* (docs/GAME_DESIGN_PROPOSALS.md §1.8): one timeline for everybody. Each
## player in turn adds a card to it: right is 1 point to them, wrong "breaks the chain" and gives
## 1 point to each other player (the card is discarded). No betting: everybody looks at the same
## board. It ends when the timeline reaches `timeline_length` cards or the deck runs out.

func reset_to_defaults() -> void:
	super.reset_to_defaults()
	mode_name = tr("MODE_TIMELINE_CONDIVISA")
	min_players = 2
	timeline_length = 15

func make_variant() -> ClassicVariant:
	return SharedTimelineVariant.new()

func target_rule() -> Array:
	return ["RM_SHARED_LENGTH", "", 5, 30]

func summary_text(rules: Dictionary) -> String:
	return tr("SP_RULES_SUMMARY_SHARED") % int(rules.get("timeline_length", 0))

func podium_score_text(entry: Dictionary, _target: int) -> String:
	return tr("GOP_POINTS") % str(entry.get("score", 0))
