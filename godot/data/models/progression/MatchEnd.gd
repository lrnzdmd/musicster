@tool
class_name MatchEnd
extends EventMatches

## A finished match (the `matches_played` event) that passes the filters and whose match-scope
## numbers pass every check: "won with `tokens_spent` at most 0", "3 steals in one match".

@export var checks: Array[StatAtLeast] = []


func _init() -> void:
	stat = ProgressStats.MATCHES_PLAYED


func stat_keys() -> Array[StringName]:
	return [ProgressStats.MATCHES_PLAYED]


func is_met(stats: ProgressSnapshot, event: Dictionary) -> bool:
	if not super.is_met(stats, event):
		return false
	for check: StatAtLeast in checks:
		if not check.is_met(stats, event):
			return false
	return true
