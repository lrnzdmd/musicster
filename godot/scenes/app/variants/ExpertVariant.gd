class_name ExpertVariant
extends ProVariant

## *Musicster EXPERT* on the Classic table (Hitster's EXPERT rules, docs/GAME_AUDIT.md §4.2): PRO,
## and the claim must also give the exact year. The naming dialog shows a year field.


func naming_asks_year() -> bool:
	return true


func named_enough(named: Dictionary) -> bool:
	return super.named_enough(named) and bool(named.get("year", false))


func unnamed_note_key() -> String:
	return "PB_UNNAMED_SUB_EXPERT"
