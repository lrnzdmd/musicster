@tool
class_name AnyOf
extends AllOf

## At least one inner condition holds.


func is_met(stats: ProgressSnapshot, event: Dictionary) -> bool:
	for condition: AchievementCondition in conditions:
		if condition.is_met(stats, event):
			return true
	return false
